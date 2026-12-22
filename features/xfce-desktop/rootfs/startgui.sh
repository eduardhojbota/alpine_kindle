#!/bin/sh
set -eu
chmod a+w /dev/shm
install -d -m 1777 -o root -g root /tmp/.ICE-unix
size=$(xwininfo -root -display :0 | awk '/geometry/ {print $2; exit}')
[ -n "$size" ] || { echo 'Cannot determine Kindle display size.' >&2; exit 1; }
DISPLAY=:0 Xephyr :1 -title L:D_N:application_ID:xephyr -ac -br -screen "$size" -cc 4 -noreset &
xephyr=$!
trap 'kill "$xephyr" 2>/dev/null || :; wait "$xephyr" 2>/dev/null || :' EXIT
trap 'exit 1' HUP INT TERM
sleep 3
status=0
su alpine -c "env DISPLAY=:1 PATH=/usr/local/libexec/kindle:\$PATH dbus-run-session -- startxfce4" || status=$?
case "$status" in
    0|143) exit 0 ;;
    *) exit "$status" ;;
esac
