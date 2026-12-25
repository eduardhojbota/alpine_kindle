import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.akb.cli import ROOT


STUBS = {
    "start": 'echo "start $*" >> transitions; : > started; rm -f home_ready',
    "lipc-get-prop": r'''
case "$*" in
    '-i com.lab126.kaf frameworkStarted') echo 1; exit 0 ;;
    '-s com.lab126.appmgrd activeApp') ;;
    *) exit 2 ;;
esac
if [ "$MODE" = existing ]; then echo com.lab126.booklet.reader; exit 0; fi
reads=$(($(cat reads 2>/dev/null || echo 0) + 1)); echo "$reads" > reads
if [ "$reads" -le 2 ]; then echo 'appmgrd not ready' >&2; exit 1; fi
if [ -f home_ready ]; then echo com.lab126.booklet.home; else echo xephyr; fi
''',
    "lipc-set-prop": r'''
[ "$*" = '-s com.lab126.appmgrd start app://com.lab126.booklet.home' ] || exit 2
echo home >> transitions
case "$MODE" in
    ok) : > home_ready ;;
    retry) if grep -q '^stop$' transitions; then : > home_ready; fi ;;
    rejected) echo 'Home launch failed' >&2; exit 1 ;;
esac
''',
}

HARNESS = r"""
. "$1"
cd "$2"
kindle_home_timeout=8
kindle_jobs_file=$PWD/jobs
status() {
    case "$1" in
        lab126_gui)
            if [ "$MODE" = existing ] || [ -f started ]; then
                echo 'lab126_gui start/running'
            else
                echo 'lab126_gui stop/waiting'
            fi ;;
        *) echo "Unknown job: $1" >&2; return 1 ;;
    esac
}
stop() { echo stop >> transitions; rm -f started; }
sleep() { :; }
sync() { :; }
reboot() { echo reboot >> transitions; }
eval "$ENTRY"
"""


class KindleGuiTests(unittest.TestCase):
    def restore(self, mode, entry="start lab126_gui", lipc=True):
        with tempfile.TemporaryDirectory() as temp:
            stubs = Path(temp, "bin")
            stubs.mkdir()
            for name, body in STUBS.items():
                if lipc or not name.startswith("lipc"):
                    path = stubs / name
                    path.write_text("#!/bin/sh\n" + body)
                    path.chmod(0o755)
            result = subprocess.run(
                ["sh", "-c", HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                env={"PATH": f"{stubs}:{os.environ['PATH']}", "MODE": mode, "ENTRY": entry},
                capture_output=True, text=True, timeout=10,
            )
            transitions = Path(temp, "transitions")
            steps = transitions.read_text().splitlines() if transitions.exists() else []
            return result, steps

    def test_installed_job_start_requests_home_once_appmgrd_answers(self):
        result, steps = self.restore("ok")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(steps, ["start lab126_gui", "home"])
        self.assertIn("activeApp unavailable: appmgrd not ready", result.stdout)
        self.assertIn("activeApp: com.lab126.booklet.home", result.stdout)

    def test_new_entry_point_and_other_jobs_still_start(self):
        result, steps = self.restore("ok", "restore_kindle_gui && start other")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(steps, ["start lab126_gui", "home", "start other"])

    def test_leaves_an_already_running_reader_alone(self):
        result, steps = self.restore("existing")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(steps, [])

    def test_restarts_gui_once_when_home_does_not_take_foreground(self):
        result, steps = self.restore("retry")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("stop", steps)
        self.assertEqual(steps[steps.index("stop") + 1], "start lab126_gui")
        self.assertNotIn("reboot", steps)

    def test_reboots_when_home_is_never_confirmed(self):
        for mode in ("stuck", "rejected"):
            with self.subTest(mode=mode):
                result, steps = self.restore(mode)
                self.assertEqual(steps.count("stop"), 1)
                self.assertEqual(steps[-1], "reboot")
                self.assertIn("Kindle Home not confirmed", result.stdout)
                if mode == "rejected":
                    self.assertIn("Home launch failed", result.stdout)

    def test_missing_lipc_is_not_treated_as_recovered(self):
        result, steps = self.restore("ok", lipc=False)
        self.assertIn("LIPC tools are unavailable", result.stdout)
        self.assertEqual(steps, ["start lab126_gui", "reboot"])


JOBS_HARNESS = r"""
. "$1"
cd "$2"
kindle_jobs_file=$PWD/jobs
initctl() { [ "$1" = list ] && cat initctl.out; }
printf '%s\n' 'alpine stop/waiting' 'lab126_gui start/running, process 10' \
    'volumd start/running, process 11' 'usbms start/running, process 12' \
    'tmpfs stop/waiting' 'webreader (one) start/running, process 13' > initctl.out
stop lab126_gui
# Stopping the GUI took USB storage down with it; only volumd came back.
printf '%s\n' 'lab126_gui start/running, process 20' 'volumd start/running, process 11' \
    'usbms stop/waiting' > initctl.out
# Recovery may restart the GUI again; that must not replace the record.
stop lab126_gui
restart_kindle_jobs
test ! -e jobs
"""


class KindleJobTests(unittest.TestCase):
    def test_jobs_stopped_with_the_gui_are_started_again(self):
        with tempfile.TemporaryDirectory() as temp:
            stubs = Path(temp, "bin")
            stubs.mkdir()
            for name in ("start", "stop"):
                path = stubs / name
                path.write_text(f'#!/bin/sh\necho "{name} $*" >> transitions\n')
                path.chmod(0o755)
            result = subprocess.run(
                ["sh", "-ec", JOBS_HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                env={"PATH": f"{stubs}:{os.environ['PATH']}"},
                capture_output=True, text=True, timeout=10, cwd=temp,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            steps = Path(temp, "transitions").read_text().splitlines()
            self.assertEqual(steps, ["stop lab126_gui", "stop lab126_gui", "start usbms"])
            self.assertIn("Recorded 2 running Kindle jobs", result.stdout)
