#!/bin/sh

alpine_root=/tmp/alpine
alpine_image=/mnt/base-us/alpine.ext3
alpine_userstore=/mnt/us

physical_directory() (
    CDPATH=
    cd -P "$1" && pwd -P
)

read_mounts() {
    cat /proc/mounts
}

mount_source() {
    target=$(physical_directory "$1" 2>/dev/null) || return 1
    mounts=$(read_mounts) || return 1
    printf '%s\n' "$mounts" |
        awk -v path="$target" '$2 == path { source = $1 } END { if (source != "") print source; else exit 1 }'
}

mount_step() {
    step=$1
    shift
    if "$@"; then
        return 0
    fi
    echo "Alpine mount setup: $step failed." >&2
    return 1
}

mount_alpine() {
    mount_step 'create mount directory' mkdir -p "$alpine_root" || return 1
    if ! root=$(physical_directory "$alpine_root"); then
        echo "Alpine mount setup: resolve $alpine_root failed." >&2
        return 1
    fi
    storage=$root/home/alpine/kindle
    mount_step 'mount ext3 image' mount -o loop,noatime -t ext3 "$alpine_image" "$root" &&
        mount_step 'bind /dev' mount -o bind /dev "$root/dev" &&
        mount_step 'bind /dev/pts' mount -o bind /dev/pts "$root/dev/pts" &&
        mount_step 'bind /proc' mount -o bind /proc "$root/proc" &&
        mount_step 'bind /sys' mount -o bind /sys "$root/sys" &&
        mount_step 'bind D-Bus' mount -o bind /var/run/dbus "$root/run/dbus" &&
        mount_step 'check Kindle storage directory' test -d "$alpine_userstore" &&
        mount_step 'create Kindle storage directory' mkdir -p "$storage" &&
        mount_step 'bind Kindle storage' mount -o bind "$alpine_userstore" "$storage" &&
        mount_step 'verify Kindle storage mount' mount_source "$storage" >/dev/null &&
        mount_step 'copy /etc/hosts' cp /etc/hosts "$root/etc/hosts" &&
        mount_step 'set /dev/shm permissions' chmod a+w /dev/shm &&
        echo "Kindle storage mounted at /home/alpine/kindle"
}

signal_alpine() {
    for process in /proc/[0-9]*; do
        if [ "$(readlink "$process/root" 2>/dev/null)" = "$2" ]; then
            kill "$1" "${process##*/}" 2>/dev/null || :
        fi
    done
}

alpine_mount_targets() {
    awk -v root="$1" '$2 == root || index($2, root "/") == 1 { print $2 }'
}

detach_alpine_loops() {
    if associations=$(losetup -a); then
        loops=$(printf '%s\n' "$associations" |
            awk -v image="$alpine_image" -v alias="$alpine_userstore/alpine.ext3" '
            /^\/dev\/loop(\/|[0-9])/ {
                device = substr($1, 1, length($1) - 1)
                if ($NF == image || $NF == "(" image ")" || $NF == alias || $NF == "(" alias ")")
                    print device
            }') || return 1
    else
        loops=$1
        if [ -z "$loops" ]; then
            echo 'Cannot check for an attached Alpine loop device.' >&2
            return 1
        fi
    fi
    status=0
    for device in $loops; do
        if printf '%s\n' "$2" | awk -v device="$device" '
            { source = $1; sub(/^\/dev\/loop\//, "/dev/loop", source) }
            BEGIN { sub(/^\/dev\/loop\//, "/dev/loop", device) }
            source == device { mounted = 1 }
            END { exit !mounted }'; then
            echo "Alpine loop device $device is still mounted; do not enable USB mass storage." >&2
            status=1
        elif ! losetup -d "$device"; then
            echo "Could not detach Alpine loop device $device." >&2
            status=1
        fi
    done
    return "$status"
}

unmount_alpine() {
    if ! root=$(physical_directory "$alpine_root" 2>/dev/null); then
        # A failed start may not have created the mount directory.
        root=$(physical_directory "${alpine_root%/*}") || return 1
        root=$root/${alpine_root##*/}
    fi
    loop=$(mount_source "$root") || loop=
    case "$loop" in
        /dev/loop/*|/dev/loop[0-9]*) ;;
        *) loop= ;;
    esac
    signal_alpine -TERM "$root"
    sync
    for attempt in 1 2 3 4; do
        mounts=$(read_mounts) || mounts=
        {
            # Reverse sort puts descendants before parents, including unlisted known mounts.
            printf '%s\n' "$mounts" | alpine_mount_targets "$root"
            printf '%s\n' "$root/home/alpine/kindle" "$root/run/dbus" "$root/sys" \
                "$root/proc" "$root/dev/pts" "$root/dev" "$root"
        } | LC_ALL=C sort -ru | while IFS= read -r entry; do
            # /proc/mounts escapes spaces, tabs, newlines and backslashes as octal.
            path=$(printf '%b.' "$(printf '%s' "$entry" | sed 's/\\/\\0/g')")
            path=${path%.}
            if [ "$(physical_directory "$path" 2>/dev/null)" = "$path" ]; then
                umount "$path" 2>/dev/null || :
            fi
        done
        if mounts=$(read_mounts) &&
            remaining=$(printf '%s\n' "$mounts" | alpine_mount_targets "$root") &&
            [ -z "$remaining" ]; then
            detach_alpine_loops "$loop" "$mounts"
            return $?
        fi
        if [ "$attempt" = 2 ]; then
            signal_alpine -KILL "$root"
        fi
        sleep 1
    done
    echo "Could not confirm all Alpine mounts under $root were removed; do not enable USB mass storage." >&2
    return 1
}
