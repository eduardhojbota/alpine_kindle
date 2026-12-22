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
# Desktop fixes applied as root after the dotfiles are pulled. Any failure leaves /image-setup-failed so the build fails.
# - The dotfiles' battery panel plugin can't read Kindle batteries and takes the panel down; replace it with a
#   Generic Monitor running the dotfiles' Kindle-aware getBat.sh, bounded by a timeout.
# - Add a panel button that shows/hides Onboard, or starts it again after it was closed.
# - Write Onboard's settings (bottom docking) straight into alpine's dconf database: "dconf load" needs a D-Bus
#   session, which doesn't exist while the image is built.
DESKTOPFIX=$(cat <<'EOF'
fail() { echo "ERROR: $*"; touch /image-setup-failed; }
mkdir -p /usr/local/bin
cat > /usr/local/bin/kindle-battery <<'SCRIPT'
#!/bin/sh
LEVEL="$(timeout 5 /home/alpine/.local/bin/getBat.sh 2>/dev/null | head -n 1)"
echo "${LEVEL:-N/A}"
SCRIPT
cat > /usr/local/bin/onboard-toggle <<'SCRIPT'
#!/bin/sh
# Toggle a running Onboard over D-Bus; otherwise start it (Onboard itself refuses to run twice).
if dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus \
	org.freedesktop.DBus.NameHasOwner string:org.onboard.Onboard 2>/dev/null | grep -q 'boolean true'; then
	exec dbus-send --session --type=method_call --dest=org.onboard.Onboard \
		/org/onboard/Onboard/Keyboard org.onboard.Onboard.Keyboard.ToggleVisible
fi
exec onboard
SCRIPT
chmod 755 /usr/local/bin/kindle-battery /usr/local/bin/onboard-toggle

PANEL_XML=/home/alpine/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
if grep -q 'type="string" value="battery"/>' "$PANEL_XML"; then
	sed -i 's#<property name="\(plugin-[0-9]*\)" type="string" value="battery"/>#<property name="\1" type="string" value="genmon"><property name="command" type="string" value="/usr/local/bin/kindle-battery"/><property name="use-label" type="bool" value="false"/><property name="update-period" type="int" value="60000"/><property name="enable-single-row" type="bool" value="true"/></property>#' "$PANEL_XML"
	rm -f /home/alpine/.config/xfce4/panel/battery-*.rc
else
	echo "WARNING: no battery plugin found in $PANEL_XML, battery widget left unchanged"
fi
if grep -q '<value type="int" value="3"/>' "$PANEL_XML" && ! grep -q 'name="plugin-13"' "$PANEL_XML"; then
	mkdir -p /home/alpine/.config/xfce4/panel/launcher-13
	cat > /home/alpine/.config/xfce4/panel/launcher-13/onboard-toggle.desktop <<'DESKTOP'
[Desktop Entry]
Version=1.0
Type=Application
Name=Keyboard
Comment=Show or hide the on-screen keyboard
Exec=/usr/local/bin/onboard-toggle
Icon=onboard
Terminal=false
StartupNotify=false
DESKTOP
	sed -i -e 's#<value type="int" value="3"/>#&<value type="int" value="13"/>#' \
		-e 's#<property name="plugin-3" type="string" value="launcher">#<property name="plugin-13" type="string" value="launcher"><property name="items" type="array"><value type="string" value="onboard-toggle.desktop"/></property><property name="disable-tooltips" type="bool" value="true"/><property name="show-label" type="bool" value="false"/></property>&#' "$PANEL_XML"
	grep -q 'name="plugin-13"' "$PANEL_XML" || fail "could not add the keyboard button to $PANEL_XML"
else
	fail "unexpected panel layout in $PANEL_XML, keyboard button not added"
fi

mkdir -p /tmp/onboard-dconf /home/alpine/.config/dconf
sed 's#^\[\([^]/][^]]*\)\]$#[org/onboard/\1]#; s#^\[/\]$#[org/onboard]#' \
	/home/alpine/.config/org_onboard.dconf.dump > /tmp/onboard-dconf/onboard
dconf compile /home/alpine/.config/dconf/user /tmp/onboard-dconf || fail "dconf compile failed"
rm -rf /tmp/onboard-dconf
chown -R alpine:alpine /home/alpine/.config
# Read back as alpine would on the Kindle. The build host's environment leaks through sudo, chroot and su (GitHub's
# runners set XDG_CONFIG_HOME globally), which would point dconf away from /home/alpine/.config.
DOCKING="$(su alpine -c 'env -u XDG_CONFIG_HOME -u DCONF_PROFILE XDG_RUNTIME_DIR=/tmp/onboard-dconf-check sh -c "dconf read /org/onboard/window/docking-enabled; dconf read /org/onboard/window/docking-edge"')"
rm -rf /tmp/onboard-dconf-check
[ "$(echo $DOCKING)" = "true 'bottom'" ] || fail "Onboard docking settings missing from alpine's dconf database (got: $DOCKING)"
EOF
)
ALPINESETUP="source /etc/profile
echo kindle > /etc/hostname
echo \"nameserver 8.8.8.8\" > /etc/resolv.conf
mkdir /run/dbus
apk update
apk upgrade
cat /etc/alpine-release
apk add xorg-server-xephyr xwininfo xdotool xinput dbus-x11 dconf sudo bash nano git fastfetch
apk add desktop-file-utils adwaita-icon-theme xfce4 xfce4-terminal thunar xfce4-genmon-plugin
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
git reset --hard origin/master\"
$DESKTOPFIX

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
rm -f "$MNT/image-setup-failed"
chroot /mnt/alpine/ qemu-arm-static /bin/sh -c "$ALPINESETUP"
rm "$MNT/usr/bin/qemu-arm-static"
SETUPFAILED="no"
if [ -e "$MNT/image-setup-failed" ]; then
	SETUPFAILED="yes"
	rm "$MNT/image-setup-failed"
fi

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

if [ "$SETUPFAILED" = "yes" ]; then
	echo "ERROR: Alpine setup reported errors (see above), the image is incomplete"
	exit 1
fi
