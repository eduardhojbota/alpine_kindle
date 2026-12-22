#!/usr/bin/env bash

# DEPENDENCIES
# qemu-user-static is required to run arm software using the "qemu-arm-static" command (I suppose you use this script on a X86_64 computer)
# Please install it via your package manager (e.g. Ubuntu) or whatever way is appropriate for your distribution (Arch has it in AUR)

# BASIC CONFIGURATION
REPO="https://dl-cdn.alpinelinux.org/alpine"
ALPINE_VERSION="v3.25" # Alpine release used for bootstrapping and for the image's apk repositories
ARCH="armv7"
MNT="/mnt/alpine"
IMAGE="./alpine.ext3"
IMAGESIZE=2048 # Megabytes
ALPINESETUP="source /etc/profile
echo kindle > /etc/hostname
echo \"nameserver 8.8.8.8\" > /etc/resolv.conf
mkdir /run/dbus
apk update
apk upgrade
cat /etc/alpine-release
apk add xorg-server-xephyr xwininfo xdotool xinput dbus-x11 dconf sudo bash nano git fastfetch
apk add desktop-file-utils adwaita-icon-theme xfce4 xfce4-terminal thunar
apk add font-dejavu font-noto ttf-liberation
apk add onboard firefox-esr
adduser alpine -D
echo -e \"alpine\nalpine\" | passwd alpine
echo '%sudo ALL=(ALL) ALL' >> /etc/sudoers
addgroup sudo
addgroup alpine sudo
su alpine -c \"cd ~
git init
git remote add origin https://github.com/schuhumi/alpine_kindle_dotfiles
git pull origin master
git reset --hard origin/master
dconf load /org/onboard/ < ~/.config/org_onboard.dconf.dump\"

echo \"You're now dropped into an interactive shell in Alpine, feel free to explore and type exit to leave.\"
sh"
STARTGUI='#!/bin/sh
chmod a+w /dev/shm # Otherwise the alpine user cannot use this (needed for browsers)
SIZE=$(xwininfo -root -display :0 | egrep "geometry" | cut -d " "  -f4)
env DISPLAY=:0 Xephyr :1 -title "L:D_N:application_ID:xephyr" -ac -br -screen $SIZE -cc 4 -reset -terminate & sleep 3 && su alpine -c "env DISPLAY=:1 startxfce4"
killall Xephyr'

# ENSURE ROOT
if [ "$(whoami)" != "root" ]; then
    echo "This script needs to be run as root"
    exec sudo -- "$0" "$@"
fi

# GETTING APK-TOOLS-STATIC
echo "Determining version of apk-tools-static"
curl "$REPO/$ALPINE_VERSION/main/$ARCH/APKINDEX.tar.gz" --output /tmp/APKINDEX.tar.gz
tar -xzvf /tmp/APKINDEX.tar.gz -C /tmp
APKVER="$(cut -d':' -f2 <<<"$(grep -A 5 "P:apk-tools-static" /tmp/APKINDEX | grep "V:")")"
rm /tmp/APKINDEX /tmp/APKINDEX.tar.gz /tmp/DESCRIPTION
echo "Version of apk-tools-static is: $APKVER"
echo "Downloading apk-tools-static"
curl "$REPO/$ALPINE_VERSION/main/$ARCH/apk-tools-static-$APKVER.apk" --output "/tmp/apk-tools-static.apk"
tar -xzvf "/tmp/apk-tools-static.apk" -C /tmp

# CREATING IMAGE FILE
echo "Creating image file"
dd if=/dev/zero of="$IMAGE" bs=1M count=$IMAGESIZE
mkfs.ext3 "$IMAGE"
tune2fs -i 0 -c 0 "$IMAGE"

# MOUNTING IMAGE
echo "Mounting image"
mkdir -p "$MNT"
mount -o loop -t ext3 "$IMAGE" "$MNT"

# BOOTSTRAPPING ALPINE
echo "Bootstrapping Alpine"
qemu-arm-static /tmp/sbin/apk.static -X "$REPO/$ALPINE_VERSION/main" -U --allow-untrusted --root "$MNT" --initdb add alpine-base

# COMPLETE IMAGE MOUNTING FOR CHROOT
mkdir -p "$MNT/dev" "$MNT/proc" "$MNT/sys" "$MNT/etc" "$MNT/usr/bin"
mount /dev/ "$MNT/dev/" --bind
mount -t proc none "$MNT/proc"
mount -o bind /sys "$MNT/sys"

# CONFIGURE ALPINE
cp /etc/resolv.conf "$MNT/etc/resolv.conf"
mkdir -p "$MNT/etc/apk"
echo "$REPO/$ALPINE_VERSION/main
$REPO/$ALPINE_VERSION/community" > "$MNT/etc/apk/repositories"
echo "$STARTGUI" > "$MNT/startgui.sh"
chmod +x "$MNT/startgui.sh"

# CHROOT
cp $(which qemu-arm-static) "$MNT/usr/bin/"
chroot /mnt/alpine/ qemu-arm-static /bin/sh -c "$ALPINESETUP"
rm "$MNT/usr/bin/qemu-arm-static"

# UNMOUNT IMAGE & CLEANUP
sync
kill $(lsof +f -t "$MNT")
echo "Unmounting image"
umount "$MNT/sys"
umount "$MNT/proc"
umount -lf "$MNT/dev"
umount "$MNT"
while [[ $(mount | grep "$MNT") ]]; do
	echo "Alpine is still mounted, please wait.."
	sleep 3
	umount "$MNT"
done
echo "Alpine unmounted"
echo "Cleaning up"
rm /tmp/apk-tools-static.apk
rm -r /tmp/sbin
