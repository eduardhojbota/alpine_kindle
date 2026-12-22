#!/bin/sh

alpine_root=/tmp/alpine
alpine_storage=$alpine_root/home/alpine/kindle

mount_source() {
    awk -v path="$1" '$2 == path { source = $1 } END { if (source != "") print source; else exit 1 }' /proc/mounts
}

mount_alpine() {
    mkdir -p "$alpine_root" &&
        mount -o loop,noatime -t ext3 /mnt/base-us/alpine.ext3 "$alpine_root" &&
        mount -o bind /dev "$alpine_root/dev" &&
        mount -o bind /dev/pts "$alpine_root/dev/pts" &&
        mount -o bind /proc "$alpine_root/proc" &&
        mount -o bind /sys "$alpine_root/sys" &&
        mount -o bind /var/run/dbus "$alpine_root/run/dbus" &&
        [ -d /mnt/us ] &&
        mkdir -p "$alpine_storage" &&
        mount -o bind /mnt/us "$alpine_storage" &&
        mount_source "$alpine_storage" >/dev/null &&
        cp /etc/hosts "$alpine_root/etc/hosts" &&
        chmod a+w /dev/shm &&
        echo "Kindle storage mounted at /home/alpine/kindle"
}

signal_alpine() {
    for process in /proc/[0-9]*; do
        if [ "$(readlink "$process/root" 2>/dev/null)" = "$alpine_root" ]; then
            kill "$1" "${process##*/}" 2>/dev/null || :
        fi
    done
}

unmount_alpine() {
    loop=$(mount_source "$alpine_root") || return 0
    signal_alpine -TERM
    sync
    for attempt in 1 2 3 4; do
        for path in "$alpine_storage" "$alpine_root/run/dbus" "$alpine_root/sys" \
            "$alpine_root/proc" "$alpine_root/dev/pts" "$alpine_root/dev" "$alpine_root"; do
            if mount_source "$path" >/dev/null; then
                umount "$path" || :
            fi
        done
        if ! mount_source "$alpine_root" >/dev/null; then
            case "$loop" in
                /dev/loop/*|/dev/loop[0-9]*) losetup -d "$loop" ;;
            esac
            return 0
        fi
        if [ "$attempt" = 2 ]; then
            signal_alpine -KILL
        fi
        sleep 1
    done
    echo "Alpine rootfs is still mounted at $alpine_root; do not enable USB mass storage." >&2
    return 1
}
