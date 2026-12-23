#!/bin/sh
set -eu
chmod a+w /dev/shm
install -d -m 1777 -o root -g root /tmp/.ICE-unix
if [ -x /usr/local/bin/kindle-perf-log ]; then
    /usr/local/bin/kindle-perf-log --auto startgui || :
fi
size=$(xwininfo -root -display :0 | awk '/geometry/ {print $2; exit}')
[ -n "$size" ] || { echo 'Cannot determine Kindle display size.' >&2; exit 1; }
# -wr: nothing paints the root window, so keep it white for e-ink.
DISPLAY=:0 Xephyr :1 -title L:D_N:application_ID:xephyr -ac -wr -screen "$size" -cc 4 -noreset &
xephyr=$!
trap 'kill "$xephyr" 2>/dev/null || :; wait "$xephyr" 2>/dev/null || :' EXIT
trap 'exit 1' HUP INT TERM
# Start the session as soon as Xephyr accepts clients instead of a fixed delay.
tries=0
until xwininfo -root -display :1 >/dev/null 2>&1; do
    if ! kill -0 "$xephyr" 2>/dev/null; then
        echo 'Xephyr exited before accepting clients.' >&2
        exit 1
    fi
    tries=$((tries + 1))
    if [ "$tries" -gt 150 ]; then
        echo 'Xephyr did not accept clients within 15 seconds.' >&2
        exit 1
    fi
    sleep 0.1
done
status=0
su alpine -c "env DISPLAY=:1 dbus-run-session -- /usr/local/libexec/kindle/openbox-session" || status=$?
case "$status" in
    0|143) exit 0 ;;
    *) exit "$status" ;;
esac
