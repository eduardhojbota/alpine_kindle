#!/bin/sh
set -eu
test ! -e /home/alpine/.git
desktop-file-validate /home/alpine/.config/autostart/kindle-onboard.desktop \
    /home/alpine/.config/autostart/kindle-pointer.desktop
su alpine -c 'dbus-run-session -- sh -eu' <<'CHECK'
test "$(xfconf-query -c xsettings -p /Gdk/WindowScalingFactor)" = 2
test "$(xfconf-query -c xsettings -p /Net/ThemeName)" = HighContrast
test "$(xfconf-query -c xsettings -p /Net/IconThemeName)" = Adwaita
test "$(dconf read /org/onboard/window/docking-enabled)" = true
test "$(dconf read /org/onboard/window/docking-edge)" = "'bottom'"
test "$(dconf read /org/onboard/window/landscape/dock-expand)" = true
test "$(dconf read /org/onboard/window/portrait/dock-expand)" = true
test "$(dconf read /org/onboard/typing-assistance/word-suggestions/enabled)" = false
test "$(dconf read /org/onboard/show-status-icon)" = false
test "$(dconf read /org/onboard/system-theme-tracking-enabled)" = false
test "$(gsettings get org.onboard theme)" = "'/usr/share/onboard/themes/KindleInk.theme'"
test -r /usr/share/onboard/themes/KindleInk.theme
test -r /usr/share/onboard/themes/KindleInk.colors
CHECK
