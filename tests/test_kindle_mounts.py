import subprocess
import tempfile
import unittest
from pathlib import Path

from tools.akb.cli import ROOT


HARNESS = r"""
. "$1"
cd "$2"
alpine_root=$PWD/tmp/alpine
alpine_userstore=$PWD/us
alpine_image=$PWD/base-us/alpine.ext3
physical_root=$(physical_directory "$alpine_root")

read_mounts() {
    if [ -f hide-root ]; then
        awk -v root="$physical_root" '$2 != root' mounts
    else
        cat mounts
    fi
}

mount() {
    case "$2" in
        loop,noatime)
            source=/dev/loop/0
            target=$6
            printf '/dev/loop/0: [0000]:123 (%s)\n' "$alpine_image" > loops ;;
        bind) source=$3; target=$4 ;;
        *) return 2 ;;
    esac
    printf '%s %s ext3 rw 0 0\n' "$source" "$target" >> mounts
}

umount() {
    printf '%s\n' "$1" >> unmounts
    if [ "$MODE" = 'busy' ] && [ "$1" = "$physical_root/home/alpine/kindle" ]; then
        return 1
    fi
    escaped=$(printf '%s' "$1" | sed 's/ /\\040/g')
    # Pass the escaped path literally: awk -v would decode the octal escape.
    TARGET=$escaped awk '
        BEGIN { target = ENVIRON["TARGET"] }
        $2 == target { found=1; next }
        index($2, target "/") == 1 { exit 1 }
        { print }
        END { if (!found) exit 1 }
    ' mounts > updated && mv updated mounts
}

losetup() {
    case "$1" in
        -a) cat loops ;;
        -d) printf '%s\n' "$2" >> detached; : > loops ;;
        *) return 2 ;;
    esac
}

cp() { [ "$MODE" != 'fail' ]; }
chmod() { :; }
sync() { :; }
sleep() { :; }
signal_alpine() { [ "$2" = "$physical_root" ]; }

if [ "$MODE" = 'fail' ]; then
    if mount_alpine; then exit 3; fi
    printf 'extra %s/dev/extra\\040mount tmpfs rw 0 0\n' "$physical_root" >> mounts
    : > hide-root
else
    mount_alpine
    test "$(mount_source "$alpine_root")" = /dev/loop/0
    test "$(mount_source "$alpine_root/home/alpine/kindle")" = "$alpine_userstore"
fi
unmount_alpine
"""


class KindleMountTests(unittest.TestCase):
    def run_mounts(self, symlink, mode):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            if symlink:
                parent = directory / "var/tmp"
                parent.mkdir(parents=True)
                (directory / "tmp").symlink_to(parent, target_is_directory=True)
            else:
                parent = directory / "tmp"
            root = parent / "alpine"
            for name in ("dev/pts", "dev/extra mount", "proc", "sys", "run/dbus"):
                (root / name).mkdir(parents=True)
            (directory / "us").mkdir()
            neighbor = f"other {root}-other tmpfs rw 0 0\n"
            (directory / "mounts").write_text(neighbor)
            result = subprocess.run(
                ["sh", "-ec", HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                env={"PATH": "/usr/bin:/bin", "MODE": mode},
                capture_output=True, text=True, timeout=10,
            )
            targets = (directory / "unmounts").read_text().splitlines()
            if mode == "busy":
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("do not enable USB mass storage", result.stderr)
                self.assertFalse((directory / "detached").exists())
                self.assertGreater(targets.count(f"{root}/home/alpine/kindle"), 1)
                return
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual((directory / "mounts").read_text(), neighbor)
            self.assertEqual((directory / "detached").read_text(), "/dev/loop/0\n")
            self.assertEqual(targets[-1], str(root))
            self.assertLess(targets.index(f"{root}/dev/pts"), targets.index(f"{root}/dev"))
            if mode == "fail":
                self.assertIn("copy /etc/hosts failed", result.stderr)
                self.assertLess(targets.index(f"{root}/dev/extra mount"), targets.index(f"{root}/dev"))
            else:
                self.assertIn("Kindle storage mounted", result.stdout)

    def test_mount_and_unmount_with_either_tmp_layout(self):
        for symlink in (False, True):
            with self.subTest(symlink=symlink):
                self.run_mounts(symlink, "success")

    def test_unmount_after_failure_with_missing_root_lookup(self):
        self.run_mounts(True, "fail")

    def test_busy_storage_is_retried_without_detaching_loop(self):
        self.run_mounts(True, "busy")


class StorageHolderTests(unittest.TestCase):
    def test_reports_processes_using_kindle_storage_except_the_launcher_log(self):
        with tempfile.TemporaryDirectory() as temp:
            us = Path(temp, "us")
            (us / "documents").mkdir(parents=True)
            Path(temp, "base-us").mkdir()
            holder = subprocess.Popen(["sleep", "30"], cwd=us / "documents")
            with open(us / "alpine.log", "a") as log:
                logger = subprocess.Popen(["sleep", "30"], stdout=log, cwd=temp)
            try:
                result = subprocess.run(
                    ["sh", "-ec", '. "$1"; alpine_userstore=$2/us; '
                     'alpine_image=$2/base-us/alpine.ext3; report_userstore_holders',
                     "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                    capture_output=True, text=True, timeout=20,
                )
            finally:
                holder.kill()
                logger.kill()
                holder.wait()
                logger.wait()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(f"PID {holder.pid} (sleep): {us}/documents", result.stdout)
            self.assertNotIn(f"PID {logger.pid} ", result.stdout)


STOP_HARNESS = r"""
. "$1"
cd "$2"
sleep() { :; }
# PID 41 exits on TERM; PID 42 ignores TERM and only exits on KILL.
printf '41\n42\n' > alive
alpine_pids() { [ "$1" = /root-under-test ] && cat alive; }
kill() {
    echo "kill $1 $2" >> signals
    case "$1:$2" in
        -TERM:41|-KILL:*) grep -vx "$2" alive > next || :; mv next alive ;;
    esac
}
stop_alpine_processes /root-under-test
test ! -s alive
"""


class StopProcessTests(unittest.TestCase):
    def test_processes_ignoring_term_are_killed_even_without_mounts(self):
        with tempfile.TemporaryDirectory() as temp:
            result = subprocess.run(
                ["sh", "-ec", STOP_HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), temp],
                env={"PATH": "/usr/bin:/bin"}, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            signals = Path(temp, "signals").read_text().splitlines()
            self.assertEqual(signals, ["kill -TERM 41", "kill -TERM 42", "kill -KILL 42"])
            self.assertIn("killing PID 42", result.stdout)
            self.assertIn("no Alpine processes remain", result.stdout)
