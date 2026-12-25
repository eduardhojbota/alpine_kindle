# Openbox experiment

`profiles/openbox.toml` builds an experimental image that replaces XFCE with a
lighter desktop for slow e-ink devices such as the Kindle Oasis 3. It keeps the
same Kindle integration: KUAL/Upstart launch, Xephyr, Kindle storage at
`~/kindle`, the battery reading, the GLib `faccessat` shim and the return to
Kindle Home.

It is not a kiosk: it has a terminal (xterm), a browser (Badwolf), a file
manager (PCManFM), an Apps menu, and `apk` for installing more software.

## What changes from the XFCE image

| XFCE image | Openbox image | Why |
|---|---|---|
| xfwm4, xfce4-panel, xfdesktop, xfsettingsd, xfce4-session, xfconfd | Openbox + tint2 | Far less startup work and resident memory |
| Thunar + tumbler (thumbnails) | PCManFM, list view, no thumbnails | Opening files no longer starts a thumbnailer |
| xfce4-terminal (VTE) | xterm | Smaller and quicker to start |
| Onboard, started at login | svkbd, started only when **Keys** is tapped | a few MiB instead of ~55 MiB; no cost while hidden |
| Noto and Liberation fonts | DejaVu | One font family |
| fixed 3 s wait for Xephyr | readiness check | Starts as soon as Xephyr accepts clients |

A desktop simulation on an x86 PC (six runs of each image) measured about 88%
less startup CPU work, 93% less CPU to open the file manager, 76% less idle
desktop memory (283 → 69 MiB) and 43% less memory with Badwolf and the file
manager open (505 → 289 MiB). The ARMv7 packages install in 418 MiB instead
of 581 MiB. These are simulation results, not Kindle measurements; the
on-device comparison below decides whether the experiment is faster.

## Using it

The panel along the top has large labeled buttons:

| Button | Action |
|---|---|
| **Web** | Badwolf. Shows **Web (unsafe)** when WebKit's sandbox is unavailable (see the README's Badwolf notes) |
| **Term** | xterm |
| **Files** | PCManFM in your home folder; **Kindle** in the side pane is the Kindle's storage |
| **Apps** | Every installed application, plus **Install apps (apk)** |
| task list | Tap a window's name to switch to it |
| **Keys** | Show or hide the on-screen keyboard |
| **Close** | Close the active window |
| **Kindle** | Leave Alpine and return to the Kindle (save your work first) |

Apps open maximized without title bars to save space and redraws. Tapping the
empty desktop also opens the Apps menu. New graphical apps installed with
`sudo apk add NAME` appear in **Apps** the next time it opens.

## Get the image

Builds come from the **Openbox experiment** workflow, which runs only for the
`optimized-kindle-desktop-experiment` branch. It uploads a workflow artifact;
it never creates a tag or a GitHub Release, so master's releases are unchanged.

1. Open the latest successful **Openbox experiment** run under the repository's
   **Actions** tab and download the `alpine-openbox-<commit>` artifact
   (signed-in GitHub account required).
2. Unzip the artifact. It holds `alpine-openbox-<commit>.zip`, its `.sha256`
   file and `footprint.txt`. Check the archive:

   ```sh
   sha256sum -c alpine-openbox-<commit>.zip.sha256
   ```

## Install on the Kindle

The archive has the usual `alpine.ext3`, `alpine.sh`, `alpine-mounts.sh` and
`alpine.conf`. The launch scripts are the same as on master, so an existing
`/etc/upstart/alpine.conf` does not need refreshing.

1. Exit Alpine with **Kindle**, then confirm nothing is still mounted from
   KTerm or SSH: `grep /tmp/alpine /proc/mounts` must print nothing.
   **Never enable USB mass storage while Alpine is mounted.**
2. Back up the current image. Either copy `/mnt/us/alpine.ext3` to a computer
   over USB, or, if there is room for a second 2 GB file, keep it on the
   Kindle: `mv /mnt/us/alpine.ext3 /mnt/us/alpine-xfce.ext3`.
3. Copy `alpine-openbox-<commit>.zip` to `/mnt/us` and unpack it there:
   `cd /mnt/us && unzip -o alpine-openbox-<commit>.zip`.
4. Start Alpine from KUAL as before.

## Roll back

1. Exit with **Kindle** and check `grep /tmp/alpine /proc/mounts` is empty.
   If Alpine cannot exit, reboot the Kindle and check the mounts again before
   touching any files.
2. Restore the backup: `mv /mnt/us/alpine-xfce.ext3 /mnt/us/alpine.ext3` (or
   copy it back from the computer).
3. Start Alpine from KUAL.

Nothing outside `/mnt/us` changes, so firmware and stock partitions are untouched.

## Compare the two images

The experiment passes only if, on the same Kindle, it is **at least 20% faster
from tapping Alpine in KUAL to a responsive panel** (cold start after a reboot)
and **at least 15% faster at opening the file manager while Badwolf is open**,
without making page display, app switching or the keyboard slower. Lower memory
use alone does not count as faster.

- Keep Wi-Fi, frontlight, orientation and the test page the same, and run each
  scenario at least five times per image.
- Time visible events with a phone camera (KUAL tap → first panel tap works;
  **Files** tap → folder drawn). Report medians.
- Optional logging in the Openbox image: run
  `mkdir -p ~/.config/kindle && touch ~/.config/kindle/perf-log` once. Each
  start then appends snapshots (`startgui`, `panel-visible`, `idle`) to
  `~/kindle/alpine-perf.log`, also visible as `alpine-perf.log` on the Kindle's
  USB storage. Record more at any time with `kindle-perf-log LABEL` (for
  example with Badwolf and Files open). Snapshots hold memory and CPU counters
  and process names only. Remove the file to stop logging.
- For the XFCE baseline, record the same fields from KTerm or SSH while XFCE is
  in the matching state:

  ```sh
  cat /proc/uptime; head -n 8 /proc/meminfo; cat /proc/loadavg; head -n 1 /proc/stat
  ```

The image has no swap or zram. Try those only if the logs show memory
pressure, and never put swap on the Kindle's vfat storage.

## Browser sandbox checks

Each start appends `sandbox-check:` lines to `/mnt/us/alpine.log`. They only
read state and never stop Alpine from starting:

- the kernel version, `max_user_namespaces`, and the namespace and seccomp
  options from `/proc/config.gz` (or the entries in `/proc/self/ns` when the
  kernel doesn't expose its config);
- which namespaces (`user`, `mount`, `pid`, `net`, `ipc`, `uts`) and whether a
  seccomp filter can be created, as root and as the `alpine` user's ID, first on
  the Kindle side and then inside the chroot. `ok` means it worked; otherwise
  the error name (for example `EPERM`) is shown;
- the Alpine image's mount options (`nosuid` would block setuid bubblewrap),
  the bubblewrap version, whether setuid bubblewrap is on with the file's mode
  and owner, whether bubblewrap can run a trivial command for `alpine`, and
  whether a sandbox shaped like WebKit's (new UTS, PID, network and IPC
  namespaces, a new session and a seccomp filter) works for `alpine`, each with
  bubblewrap's error if not.

When Badwolf starts it adds one more line, saying whether it runs with the
WebKit sandbox (setuid or unprivileged bubblewrap) or without it, and why. The
panel shows **Web** when sandboxed and **Web (unsafe)** otherwise.

`user=ok` on the Kindle side but `user=EPERM` in the chroot means the kernel
allows user namespaces but the chroot blocks them. `user=EPERM` or missing
options on the Kindle side mean the kernel itself lacks them.

### Setuid bubblewrap

WebKit normally needs unprivileged user namespaces, which the chroot or this
kernel may refuse. A setuid-root bubblewrap creates the namespaces as root and
then drops privileges, so it doesn't need them. Alpine's bubblewrap (0.12 and
later) can no longer run setuid, so the image builds **bubblewrap 0.11.2**, the
last release that can, and installs it as `/usr/bin/bwrap`, the path WebKit
runs. It is mode `4750 root:bwrap`, so only the `alpine` user (the only member
of the `bwrap` group) can run it. An apk hook puts it back if an upgrade of
Alpine's `bubblewrap` package replaces it.

Known risk: 0.11.2 has a high-severity sandbox escape, CVE-2026-87766
(GHSA-pxhw-h44j-8pfx), fixed only in 0.12, which dropped setuid support. In
setuid mode a malicious page that breaks out of WebKit's web process could use
it to write files as root. On this image `alpine` can already become root with
`sudo` and the default password, and the alternative is no browser sandbox at
all, so the setuid build is still the safer choice here; change the `alpine`
password if that matters to you. To go back to Alpine's bubblewrap (and the
**Web (unsafe)** mode if it can't sandbox), run `sudo kindle-bwrap-setuid off`;
`sudo kindle-bwrap-setuid on` switches back.
