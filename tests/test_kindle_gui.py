import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.akb.cli import ROOT


HARNESS = r"""
. "$1"
cd "$2"
status() {
    if [ "$MODE" = existing ] || [ -f started ]; then
        echo 'lab126_gui start/running'
    else
        echo 'lab126_gui stop/waiting'
    fi
}
start() {
    echo start >> transitions
    : > started
}
stop() {
    echo stop >> transitions
    rm started
}
sleep() { : > waited; }
lipc-get-prop() {
    test "$*" = '-s com.lab126.appmgrd activeApp' || return 2
    if [ "$MODE" = existing ]; then
        echo com.lab126.booklet.reader
    elif [ ! -f waited ]; then
        echo 'appmgrd not ready' >&2
        return 1
    elif [ -f went_home ]; then
        echo com.lab126.booklet.home
    else
        echo xephyr
    fi
}
lipc-set-prop() {
    test "$*" = '-s com.lab126.appmgrd start app://com.lab126.booklet.home' || return 2
    echo home >> transitions
    case "$MODE" in
        delayed) : > went_home ;;
        fallback) if grep -q '^stop$' transitions; then : > went_home; fi ;;
        fail) echo 'Home launch failed' >&2; return 1 ;;
    esac
}
restore_kindle_gui
"""


class KindleGuiTests(unittest.TestCase):
    def restore(self, mode):
        with tempfile.TemporaryDirectory() as temp:
            result = subprocess.run(
                ["sh", "-ec", HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                env={**os.environ, "MODE": mode}, capture_output=True, text=True, timeout=5,
            )
            path = Path(temp, "transitions")
            return result, path.read_text().splitlines() if path.exists() else []

    def test_waits_for_appmgrd_and_checks_home(self):
        result, calls = self.restore("delayed")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, ["start", "home"])
        self.assertIn("appmgrd not ready", result.stderr)
        self.assertIn("activeApp: com.lab126.booklet.home", result.stdout)

    def test_restarts_gui_once_if_home_request_does_not_take_foreground(self):
        result, calls = self.restore("fallback")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls.count("stop"), 1)
        self.assertEqual(calls[-3:], ["stop", "start", "home"])
        self.assertIn("last activeApp: xephyr", result.stderr)

    def test_logs_permanent_lipc_failure_and_leaves_framework_running(self):
        result, calls = self.restore("fail")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(calls.count("start"), 2)
        self.assertEqual(calls.count("stop"), 1)
        self.assertIn("Home launch failed", result.stderr)
        self.assertIn("hold the power button", result.stderr)

    def test_does_not_disrupt_an_already_running_reader(self):
        result, calls = self.restore("existing")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls, [])
        self.assertIn("activeApp: com.lab126.booklet.reader", result.stdout)
