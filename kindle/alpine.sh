#!/bin/sh

. /mnt/us/alpine-mounts.sh
if mount_source "$alpine_root" >/dev/null; then
    echo "Alpine is already mounted. Exit this shell before stopping the owning session."
    exec chroot "$alpine_root" /bin/sh
fi
if ! mount_alpine; then
    echo "Alpine mount setup failed." >&2
    unmount_alpine || :
    exit 1
fi
echo "Entering Alpine's shell. Type exit to return to the Kindle shell."
status=0
chroot "$alpine_root" /bin/sh || status=$?
unmount_alpine || exit 1
exit "$status"
