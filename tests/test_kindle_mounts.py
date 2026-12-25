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


CHECK_HARNESS = r"""
. "$1"
root=$2
read_mounts() { printf '/dev/loop/0 %s ext3 rw,%s 0 0\n' "$root" "$MOUNT_OPTIONS"; }
# Run chroot and su commands against the fake root; bwrap resolves to its /usr/bin.
chroot() {
    command=$2
    case "$command" in /*) command=$1$command ;; bwrap) command=$1/usr/bin/bwrap ;; esac
    shift 2
    "$command" "$@"
}
su() { sh -c "$(printf '%s' "$5" | sed "s|HOME=/home/alpine |HOME=$root/home |; s| /usr/| $root/usr/|")"; }
sandbox_checks "$root"
"""


class SandboxCheckTests(unittest.TestCase):
    def run_checks(self, root, mount_options="noatime", bwrap_ok=False):
        bwrap = root / "usr/bin/bwrap"
        bwrap.write_text("#!/bin/sh\n[ \"$1\" != --version ] || { echo 'bubblewrap 0.11.2'; exit 0; }\n"
                         + ("exit 0\n" if bwrap_ok else "echo 'bwrap: Creating new namespace failed'\nexit 1\n"))
        bwrap.chmod(0o755)
        script = root / "usr/local/libexec/kindle/badwolf-sandbox"
        script.write_text("#!/bin/sh\n" + ("echo 'unprivileged bubblewrap'\n" if bwrap_ok
                          else "echo 'bwrap: Creating new namespace failed'\nexit 1\n"))
        script.chmod(0o755)
        return subprocess.run(
            ["sh", "-c", CHECK_HARNESS, "test", str(ROOT / "kindle/alpine-mounts.sh"), str(root)],
            env={"PATH": "/usr/bin:/bin", "MOUNT_OPTIONS": mount_options},
            capture_output=True, text=True, timeout=10,
        )

    def make_root(self, temp, probe=True, setuid=True):
        root = Path(temp)
        for name in ("usr/local/libexec/kindle", "usr/bin", "etc"):
            (root / name).mkdir(parents=True)
        (root / "etc/passwd").write_text("root:x:0:0::/root:/bin/sh\nalpine:x:1234:1235::/home/alpine:/bin/bash\n")
        if probe:
            tool = root / "usr/local/libexec/kindle/kindle-ns-probe"
            tool.write_text('#!/bin/sh\necho "uid=${1:-0} gid=${2:-0} user=Operation not permitted"\n')
            tool.chmod(0o755)
        if setuid:
            (root / "usr/local/sbin").mkdir(parents=True)
            toggle = root / "usr/local/sbin/kindle-bwrap-setuid"
            toggle.write_text("#!/bin/sh\necho on\n")
            toggle.chmod(0o755)
        return root

    def test_logs_each_check_on_one_line(self):
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_checks(self.make_root(temp))
            self.assertEqual(result.returncode, 0, result.stderr)
            lines = result.stdout.splitlines()
            self.assertTrue(lines)
            for line in lines:
                self.assertTrue(line.startswith("sandbox-check: "), line)
            out = result.stdout
            self.assertIn("kernel config: ", out)
            self.assertIn("Kindle side, root: uid=0 gid=0", out)
            self.assertIn("Kindle side, alpine's uid: uid=1234 gid=1235", out)
            self.assertIn("chroot, alpine's uid: uid=1234 gid=1235", out)
            self.assertIn("mount options: rw,noatime\n", out)
            self.assertIn("sandbox-check: bubblewrap 0.11.2\n", out)
            self.assertRegex(out, r"setuid bubblewrap: on \(-rwx\S+ owner \d+ group \d+\)\n")
            self.assertIn("trivial command as alpine: fails: bwrap: Creating new namespace failed\n", out)
            self.assertIn("sandbox as alpine: fails: bwrap: Creating new namespace failed", out)

    def test_reports_nosuid_and_a_working_sandbox(self):
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_checks(self.make_root(temp), "nosuid,noatime", bwrap_ok=True)
            self.assertIn("nosuid blocks setuid bubblewrap", result.stdout)
            self.assertIn("sandbox as alpine: works (unprivileged bubblewrap)", result.stdout)
            self.assertIn("trivial command as alpine: ok\n", result.stdout)

    def test_images_without_setuid_bubblewrap_say_so(self):
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_checks(self.make_root(temp, setuid=False))
            self.assertIn("sandbox-check: setuid bubblewrap: not in this image\n", result.stdout)

    def test_images_without_the_probe_skip_quietly(self):
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_checks(self.make_root(temp, probe=False))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout, "sandbox-check: skipped; this image has no namespace probe.\n")
