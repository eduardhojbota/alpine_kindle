# Alpine Linux on Kindle
Here you find a set of utilities to get [Alpine Linux](https://alpinelinux.org/) running on Kindles. So far this has been tested on Paperwhite 3 only, but it should work on any Kindle (not Kindle Fire though) that has a touchscreen and enough Flash/RAM (At least enough space beside your books/documents to save a >=2GB file and at least 512MiB RAM). This is a fork of the original project that aims to implement xfce4 and a modern-ish version of alpine with working apk. 

YouTube Video:

[![Youtube Video demo](https://img.youtube.com/vi/rcZiVo1z4Eg/0.jpg)](https://www.youtube.com/watch?v=rcZiVo1z4Eg)

Screenshots:
![alt text](https://github.com/schuhumi/alpine_kindle/raw/master/images/collage1.png)

![alt text](https://github.com/schuhumi/alpine_kindle/raw/master/images/collage2.png)

![alt text](https://github.com/schuhumi/alpine_kindle/raw/master/images/collage3.png)

[(More pictures (not up to date though))](https://imgur.com/gallery/uX1DENC)

## Overview
Kindles run a Linux operating system with X11 and everything on board already. To make better use of that one can utilize a full blown Linux distro including a proper desktop environment through chroot. Your Kindle stays fully functional to buy & read books.

## Get started easily
 - Install KUAL Launcher from here: https://github.com/schuhumi/alpine_kindle_kual/releases
 - Use the KUAL Launcher to deploy Alpine Linux on your Kindle
 - Start Alpine from the Launcher

*********************
#### !!WARNING!!
WHILE ALPINE IS RUNNING / THE IMAGE IS MOUNTED, DO NOT CONNECT YOUR KINDLE TO THE COMPUTER WITHOUT USBNETWORK ENABLED! The image resides in /mnt/us, and that is your usb mass storage location. When Alpine and the computer write on the userstore partition (partition 4) at the same time, it will be destroyed, and you need to fix that partition to get your Kindle working again. It might even be possible to brick the Kindle!!! Kual has an option to show the USBNetwork status, so check that beforehand if you plan on doing SSH while Alpine runs.
*********************
The default password of the user "alpine" is "alpine".


## Manual install
### 1. Jailbreak your Kindle
How that exactly works depends on your model of Kindle as well as the firmware version. You can find more information in the [mobileread forums](https://www.mobileread.com/forums/forumdisplay.php?f=150) and [mobileread wiki](https://wiki.mobileread.com/wiki/Kindle_Touch_Hacking). You'll also need [KUAL](https://www.mobileread.com/forums/showthread.php?t=203326) as application launcher, [Kterm](https://www.fabiszewski.net/kindle-terminal/) to start Alpine on the go without a computer, and [USBNetworking](https://wiki.mobileread.com/wiki/Kindle_Touch_Hacking#USB_Networking) for SSH access during installation.

### 2. Get an Alpine image
Download `alpine.zip` from the [releases page](https://github.com/eduardhojbota/alpine_kindle/releases/), or build it on Linux with Python 3.11+, Docker (or Podman), ARMv7 binfmt/QEMU, and e2fsprogs with tarball support in `mke2fs -d`:

```sh
python3 -m tools.akb build
python3 -m tools.akb verify
python3 -m tools.akb package
```

Set `AKB_ENGINE=podman` to use Podman. See the [build architecture](docs/architecture.md) and [feature guide](docs/adding-a-feature.md) for customization.

### 3. Put it on your Kindle
First make sure you have enough space on your Kindle (The default size for alpine.ext3 is 2.0GB), you can check through SSH or using Kterm like so:
```
[root@kindle root]# df -h /mnt/us
Filesystem                Size      Used Available Use% Mounted on
fsp                       3.0G    530.8M      2.5G  17% /mnt/us
```
If you delete files to make room "df -h" may not update accordingly (bug in release 0.1), reboot your Kindle then (you can use the "reboot" command).

You need to copy the Alpine zip on to the kindle. You can copy it on there like you do with other documents (USB mass storage, just put them in to root folder), or via scp in the following fashion (You need to have USBNetwork enabled obviously):
```
scp -C alpine.zip root@192.168.15.244:/mnt/us/
```
After that you need to extract the zip in the kindle shell like so:
```
cd /mnt/us
unzip alpine.zip
```
Keep `alpine.sh`, `alpine.ext3`, `alpine.conf`, and `alpine-mounts.sh` together in `/mnt/us`. The desktop launcher writes `alpine.log` there. KUAL's delete action may leave `alpine-mounts.sh` behind; it can be removed after Alpine has stopped.

To save on RAM the Kindle GUI can be stopped before Alpine gets started. That must be done through upstart though, because when you stop the Kindle GUI, so does Kterm and Alpine itself when you start it from there. "alpine.conf" is a script to allow for that, it must be copied to the appropriate place though (using SSH or Kterm), e.g. assuming you have put it into /mnt/us:
```
mntroot rw
cp /mnt/us/alpine.conf /etc/upstart/
mntroot r
```
### 4. Run it
*********************
#### !!WARNING!!
WHILE ALPINE IS RUNNING / THE IMAGE IS MOUNTED, DO NOT CONNECT YOUR KINDLE TO THE COMPUTER WITHOUT USBNETWORK ENABLED! The image resides in /mnt/us, and that is your usb mass storage location. When Alpine and the computer write on the userstore partition (partition 4) at the same time, it will be destroyed, and you need to fix that partition to get your Kindle working again. It might even be possible to brick the Kindle!!! Kual has an option to show the USBNetwork status, so check that beforehand if you plan on doing SSH while Alpine runs.
*********************
For running Alpine you have two options:
1. **good for debugging** In Kterm, first run "sh alpine.sh" in the "/mnt/us" folder. That drops you into an Alpine shell, where you can do text based stuff, or run "sh startgui.sh" to start the desktop
2. **recommended** You can use upstart to save on ram, for that run "start alpine" from Kterm. It will bring you to the desktop immediately.

You can do both options over SSH as well.

The default password of the user "alpine" is "alpine".

In Thunar, open **Home → kindle** to find the Kindle's USB storage, including `documents`. In Alpine's terminal, run `grep ' /home/alpine/kindle ' /proc/mounts` to confirm the bind mount; the folder can exist even when it isn't mounted. The launcher records a successful mount in `/mnt/us/alpine.log`.

**Upgrading an existing KUAL install:** KUAL leaves an existing Upstart job in place. If that job already loads `/mnt/us/alpine-mounts.sh`, replacing the mount helper does not require refreshing the job or replacing the image. For an older job, stop Alpine and refresh `/etc/upstart/alpine.conf` using the `mntroot` and `cp` commands above. If a failed launch left Alpine mounted, reboot before transferring files over USB mass storage.

The panel has an **Apps** menu, one **Keyboard** toggle for bottom-docked Onboard, and a **Kindle** button that closes Alpine and returns to the reader (or the parent shell when started manually). Save your work before pressing **Kindle**. The battery widget reads the Kindle's Linux power-supply files.

**Badwolf** replaces Firefox ESR as the default web browser and is available from the **Apps** menu. WebKitGTK sandboxes web content with bubblewrap, which needs kernel user namespaces that older Kindle kernels may lack. The `badwolf` launcher tries the sandbox first; only if bubblewrap cannot create its namespaces does it start Badwolf with `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`, log that in `~/.cache/badwolf-sandbox.log`, and rename the menu entry to **Badwolf (no sandbox)**. A session-start check applies the same label. The Openbox experiment ships a setuid bubblewrap so the sandbox can work without user namespaces, and `alpine.log` records which mode Badwolf runs in and why (see [docs/openbox-experiment.md](docs/openbox-experiment.md#browser-sandbox-checks)). Without the sandbox, a compromised web page can reach everything the `alpine` user can, including the Kindle storage under **Home → kindle**, so prefer sites you trust.

**Openbox experiment:** `profiles/openbox.toml` builds a lighter desktop (Openbox, tint2, xterm, PCManFM, Badwolf and an on-demand svkbd keyboard) with large touch buttons and `apk` for adding software. It is built only by the branch-only **Openbox experiment** workflow as a downloadable artifact, not a release. See [docs/openbox-experiment.md](docs/openbox-experiment.md) for installing, measuring and rolling back.

After **Kindle**, `alpine-mounts.sh` restarts the stock GUI and asks the Kindle app manager for Home, logging each step in `/mnt/us/alpine.log`. If Home is not confirmed, it restarts the stock GUI once more; if that also fails, it reboots the Kindle so the reader comes back. Before Alpine stops the stock GUI, `alpine-mounts.sh` records which Kindle services are running; after Home returns it restarts any that did not come back, so USB storage works again without a reboot. On exit it stops every process still running inside Alpine (force-killing any that ignore the request) before unmounting, and the log records each teardown step and any process still using Kindle storage. To get this on a device whose `/etc/upstart/alpine.conf` already loads `/mnt/us/alpine-mounts.sh`, replace only `/mnt/us/alpine-mounts.sh`.

The desktop starts at 2× scaling with the GTK 3 HighContrast theme and Adwaita icons. Onboard starts hidden, uses the Kindle Ink key theme, and opens from the panel without word suggestions or a second tray button.
