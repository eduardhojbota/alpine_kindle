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

kindle_home_app=com.lab126.booklet.home
kindle_home_timeout=60

kindle_log() {
    echo "$(date '+%H:%M:%S') $*"
}

kindle_job_status() {
    status "$1" 2>&1 || :
}

# Waits until appmgrd reports a stock foreground app after a Home request.
kindle_home() (
    previous='<unread>'
    requested=no
    next_request=0
    tick=0
    while [ "$tick" -le "$kindle_home_timeout" ]; do
        if output=$(lipc-get-prop -s com.lab126.appmgrd activeApp 2>&1); then
            active=$output
            state="activeApp: ${active:-<none>}"
        else
            active=
            state="activeApp unavailable: ${output:-exit status $?}"
        fi
        if [ "$state" != "$previous" ]; then
            kindle_log "Kindle $state"
            previous=$state
        fi
        case "$requested:$active" in
            yes:|yes:xephyr|yes:app://xephyr|no:*) ;;
            *)
                kindle_log 'Kindle foreground app restored.'
                return 0 ;;
        esac
        # Firmware with a KPP Home job only accepts Home once that job runs.
        kpp=$(status kppmainapp 2>/dev/null) || kpp=
        if [ -n "$output" ] && [ "$tick" -ge "$next_request" ]; then
            case "$kpp" in
                ''|*start/running*)
                    next_request=$((tick + 5))
                    kindle_log "Requesting app://$kindle_home_app."
                    if result=$(lipc-set-prop -s com.lab126.appmgrd start "app://$kindle_home_app" 2>&1); then
                        requested=yes
                    else
                        kindle_log "Home request failed (exit status $?): $result"
                    fi ;;
            esac
        fi
        tick=$((tick + 1))
        sleep 1
    done
    kindle_log "Kindle Home not confirmed after ${kindle_home_timeout}s ($previous)."
    return 1
)

kindle_reboot() {
    kindle_log 'Rebooting the Kindle as the last recovery step; Alpine is no longer running.'
    sync
    reboot
    kindle_log "Reboot request failed (exit status $?). Hold the power button to restart the Kindle."
    return 1
}

restore_kindle_gui() (
    gui_status=$(kindle_job_status lab126_gui)
    kindle_log "Kindle GUI before restore: ${gui_status:-<unavailable>}"
    case "$gui_status" in
        *start/running*)
            # Failed Alpine pre-start reaches post-stop without stopping the Kindle UI.
            active=$(lipc-get-prop -s com.lab126.appmgrd activeApp 2>&1) || active=
            kindle_log "Kindle GUI already running; activeApp: ${active:-<unavailable>}"
            case "$active" in
                xephyr|app://xephyr) ;;
                *) return 0 ;;
            esac ;;
        *)
            command start lab126_gui || kindle_log "start lab126_gui failed (exit status $?)." ;;
    esac

    for attempt in 1 2; do
        if [ "$attempt" = 2 ]; then
            kindle_log 'Restarting the Kindle GUI once to recover Home.'
            stop lab126_gui || kindle_log "stop lab126_gui failed (exit status $?)."
            command start lab126_gui || kindle_log "start lab126_gui failed (exit status $?)."
        fi
        kindle_log "Kindle GUI: $(kindle_job_status lab126_gui)"
        kpp=$(status kppmainapp 2>/dev/null) || kpp=
        [ -z "$kpp" ] || kindle_log "Kindle KPP Home: $kpp"
        if ! command -v lipc-get-prop >/dev/null || ! command -v lipc-set-prop >/dev/null; then
            kindle_log 'Kindle LIPC tools are unavailable; cannot confirm Home.'
            break
        fi
        ready=$(lipc-get-prop -i com.lab126.kaf frameworkStarted 2>&1) || :
        kindle_log "Kindle frameworkStarted: ${ready:-<none>}"
        kindle_home && return 0
    done
    kindle_reboot
)

# The installed Upstart job ends post-stop with `start lab126_gui`; recover Home there too.
start() {
    if [ "$#" = 1 ] && [ "$1" = lab126_gui ]; then
        restore_kindle_gui
    else
        command start "$@"
    fi
}
