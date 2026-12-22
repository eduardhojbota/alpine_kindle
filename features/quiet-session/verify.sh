#!/bin/sh
set -eu
command -v xrdb
grep -qx 'Hidden=true' /etc/xdg/autostart/xfce4-power-manager.desktop
su alpine -c 'dbus-run-session -- sh -eu' <<'CHECK'
test "$(xfconf-query -c xfce4-session -p /startup/gpg-agent/enabled)" = false
test "$(xfconf-query -c xfce4-session -p /startup/ssh-agent/enabled)" = false
test "$(xfconf-query -c xfwm4 -p /general/use_compositing)" = false
CHECK
