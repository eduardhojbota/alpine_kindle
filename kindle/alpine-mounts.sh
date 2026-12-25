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
        echo "Kindle storage mounted at /home/alpine/kindle" &&
        { sandbox_checks "$root" || :; }
}

# Read-only, non-fatal diagnostics for WebKit's bubblewrap sandbox, one
# "sandbox-check:" line each, comparing the Kindle side with the chroot.
sandbox_checks() (
    root=$1
    probe=/usr/local/libexec/kindle/kindle-ns-probe
    if [ ! -x "$root$probe" ]; then
        echo 'sandbox-check: skipped; this image has no namespace probe.'
        return 0
    fi
    echo "sandbox-check: kernel $(uname -r 2>/dev/null || echo unknown);" \
        "max_user_namespaces=$(cat /proc/sys/user/max_user_namespaces 2>/dev/null || echo absent);" \
        "unprivileged_userns_clone=$(cat /proc/sys/kernel/unprivileged_userns_clone 2>/dev/null || echo absent)"
    options='USER_NS|PID_NS|NET_NS|IPC_NS|UTS_NS|NAMESPACES|SECCOMP|SECCOMP_FILTER'
    if [ -r /proc/config.gz ] &&
        config=$({ zcat /proc/config.gz 2>/dev/null || gzip -dc /proc/config.gz; } |
            grep -E "^(# )?CONFIG_($options)[= ]") && [ -n "$config" ]; then
        echo "sandbox-check: kernel config: $(printf '%s\n' "$config" |
            sed -e 's/^# CONFIG_\([A-Z_]*\) is not set$/\1=n/' -e 's/^CONFIG_//' | tr '\n' ' ')"
    else
        echo "sandbox-check: kernel config: /proc/config.gz unavailable;" \
            "/proc/self/ns has: $(for ns in /proc/self/ns/*; do printf '%s ' "${ns##*/}"; done)"
    fi
    ids=$(awk -F: '$1 == "alpine" { print $3, $4; exit }' "$root/etc/passwd" 2>/dev/null)
    [ -n "$ids" ] || ids='1000 1000'
    # The probe is static, so it also runs outside the chroot.
    echo "sandbox-check: Kindle side, root: $("$root$probe" 2>&1)"
    # shellcheck disable=SC2086 # UID and GID are separate arguments.
    echo "sandbox-check: Kindle side, alpine's uid: $("$root$probe" $ids 2>&1)"
    echo "sandbox-check: chroot, root: $(chroot "$root" "$probe" 2>&1)"
    # shellcheck disable=SC2086
    echo "sandbox-check: chroot, alpine's uid: $(chroot "$root" "$probe" $ids 2>&1)"
    flags=$(read_mounts | awk -v root="$root" '$2 == root { options = $4 } END { print options }')
    case ",$flags," in
        *,nosuid,*) echo "sandbox-check: Alpine image mounted with $flags; nosuid blocks setuid bubblewrap." ;;
        *) echo "sandbox-check: Alpine image mount options: ${flags:-unknown}" ;;
    esac
    echo "sandbox-check: $(chroot "$root" bwrap --version 2>&1 | head -n 1)"
    toggle=/usr/local/sbin/kindle-bwrap-setuid
    if [ -x "$root$toggle" ]; then
        # The Kindle's BusyBox may lack stat -c, so read the mode from ls.
        # shellcheck disable=SC2012
        echo "sandbox-check: setuid bubblewrap: $(chroot "$root" "$toggle" status 2>&1 | head -n 1)" \
            "($(ls -ln "$root/usr/bin/bwrap" 2>&1 | awk '{ print $1, "owner", $3, "group", $4 }'))"
    else
        echo 'sandbox-check: setuid bubblewrap: not in this image'
    fi
    if result=$(chroot "$root" su alpine -s /bin/sh -c 'exec /usr/bin/bwrap --ro-bind / / /bin/true' 2>&1); then
        echo 'sandbox-check: bubblewrap trivial command as alpine: ok'
    else
        echo "sandbox-check: bubblewrap trivial command as alpine: fails: $(printf '%s' "${result:-no output}" | tr '\n' ' ')"
    fi
    if result=$(chroot "$root" su alpine -s /bin/sh -c \
        'HOME=/home/alpine /usr/local/libexec/kindle/badwolf-sandbox --check' 2>&1); then
        echo "sandbox-check: WebKit-style bubblewrap sandbox as alpine: works ($result)"
    else
        echo "sandbox-check: WebKit-style bubblewrap sandbox as alpine: fails: $(printf '%s' "$result" | tr '\n' ' ')"
    fi
)

alpine_pids() {
    for process in /proc/[0-9]*; do
        if [ "$(readlink "$process/root" 2>/dev/null)" = "$1" ]; then
            echo "${process##*/}"
        fi
    done
}

signal_alpine() {
    for pid in $(alpine_pids "$2"); do
        kill "$1" "$pid" 2>/dev/null || :
    done
}

# Sends TERM to every process inside the chroot, waits for them to exit, then
# KILLs any that remain, whatever the mount state, and logs what was left.
stop_alpine_processes() {
    echo "Alpine teardown: stopping processes in $1."
    signal_alpine -TERM "$1"
    tick=0
    while [ -n "$(alpine_pids "$1")" ] && [ "$tick" -lt "${alpine_term_wait:-5}" ]; do
        sleep 1
        tick=$((tick + 1))
    done
    left=$(alpine_pids "$1")
    [ -n "$left" ] || { echo 'Alpine teardown: no Alpine processes remain.'; return 0; }
    for pid in $left; do
        echo "Alpine teardown: killing PID $pid ($(cat "/proc/$pid/comm" 2>/dev/null || echo '?'))."
    done
    signal_alpine -KILL "$1"
    sleep 1
    left=$(alpine_pids "$1")
    if [ -n "$left" ]; then
        echo "Alpine teardown: processes still running after KILL: $(printf '%s ' "$left" | tr '\n' ' ')" >&2
        return 1
    fi
    echo 'Alpine teardown: no Alpine processes remain.'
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
    [ -n "$loops" ] || echo 'Alpine teardown: no Alpine loop device remains.'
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
        else
            echo "Alpine teardown: loop device $device detached."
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
    stop_alpine_processes "$root" || :
    swapoff_alpine "$root"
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
                umount "$path" 2>/dev/null || echo "Alpine teardown: unmount $path failed (attempt $attempt)."
            fi
        done
        if mounts=$(read_mounts) &&
            remaining=$(printf '%s\n' "$mounts" | alpine_mount_targets "$root") &&
            [ -z "$remaining" ]; then
            echo 'Alpine teardown: all Alpine mounts removed.'
            detach_alpine_loops "$loop" "$mounts" || { report_userstore_holders; return 1; }
            report_userstore_holders
            return 0
        fi
        if [ "$attempt" = 2 ]; then
            stop_alpine_processes "$root" || :
        fi
        sleep 1
    done
    echo "Could not confirm all Alpine mounts under $root were removed; do not enable USB mass storage." >&2
    report_userstore_holders
    return 1
}

# Swap inside the image would keep the loop device busy.
swapoff_alpine() {
    [ -r /proc/swaps ] || return 0
    awk 'NR > 1 { print $1 }' /proc/swaps | while IFS= read -r swap; do
        case "$swap" in
            "$1"/*)
                if swapoff "$swap"; then
                    echo "Alpine teardown: swap $swap turned off."
                else
                    echo "Alpine teardown: swapoff $swap failed." >&2
                fi ;;
        esac
    done
}

# Lists processes whose working directory or open files are on Kindle storage;
# any of them can stop the Kindle from exporting it over USB.
report_userstore_holders() {
    base=${alpine_image%/*}
    {
        ls -ld /proc/[0-9]*/cwd
        ls -l /proc/[0-9]*/fd
    } 2>/dev/null | awk -v us="$alpine_userstore" -v base="$base" -v self="$$" '
        /^\/proc\/[0-9]+\/fd:$/ { split($0, part, "/"); pid = part[3]; next }
        / -> / {
            target = $0; sub(/.* -> /, "", target)
            owner = pid
            if ($0 ~ /\/proc\/[0-9]+\/cwd -> /) {
                owner = $0; sub(/.*\/proc\//, "", owner); sub(/\/.*/, "", owner)
            }
            if (owner == self || target == us "/alpine.log" || target == base "/alpine.log") next
            if (target == us || index(target, us "/") == 1 || target == base || index(target, base "/") == 1)
                if (!(owner in seen)) { seen[owner] = 1; print owner, target }
        }' | {
        found=0
        while read -r pid target; do
            comm=$(cat "/proc/$pid/comm" 2>/dev/null) || comm='?'
            echo "Kindle storage still in use by PID $pid ($comm): $target"
            found=1
        done
        [ "$found" = 1 ] || echo 'Alpine teardown: no process holds Kindle storage.'
    }
}

kindle_home_app=com.lab126.booklet.home
kindle_home_timeout=60
kindle_jobs_file=/tmp/alpine-kindle-jobs

running_kindle_jobs() {
    initctl list 2>/dev/null |
        awk '$2 ~ /^start\/running/ && $1 != "alpine" && $1 != "lab126_gui" { print $1 }'
}

# Stock services that stop with the Kindle GUI but don't come back with it
# (for example USB storage export) are restarted after Home is restored.
restart_kindle_jobs() {
    [ -s "$kindle_jobs_file" ] || { rm -f "$kindle_jobs_file"; return 0; }
    now=$(running_kindle_jobs) || now=
    missing=0
    while IFS= read -r job; do
        [ -n "$job" ] || continue
        if ! printf '%s\n' "$now" | grep -Fqx "$job"; then
            missing=1
            kindle_log "Kindle job $job was running before Alpine; starting it."
            command start "$job" || kindle_log "start $job failed (exit status $?)."
        fi
    done < "$kindle_jobs_file"
    [ "$missing" = 1 ] || kindle_log 'All Kindle jobs that ran before Alpine are running.'
    rm -f "$kindle_jobs_file"
}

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
        restored=0
        restore_kindle_gui || restored=$?
        restart_kindle_jobs
        return "$restored"
    else
        command start "$@"
    fi
}

# The installed Upstart job runs `stop lab126_gui` before Alpine starts; record
# which stock jobs were running so they can be restored afterwards. Keep an
# existing record: the GUI restart during recovery must not replace it.
stop() {
    if [ "$#" = 1 ] && [ "$1" = lab126_gui ] && [ ! -e "$kindle_jobs_file" ]; then
        if running_kindle_jobs > "$kindle_jobs_file"; then
            kindle_log "Recorded $(wc -l < "$kindle_jobs_file") running Kindle jobs before stopping the Kindle GUI."
        fi
    fi
    command stop "$@"
}
