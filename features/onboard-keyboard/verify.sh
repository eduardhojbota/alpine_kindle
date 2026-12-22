#!/bin/sh
set -eu
test -x /usr/local/bin/onboard-toggle
test -s /home/alpine/.config/xfce4/panel/launcher-13/onboard-toggle.desktop
su alpine -c "test \"\$(dconf read /org/onboard/window/docking-enabled)\" = true &&
    test \"\$(dconf read /org/onboard/window/docking-edge)\" = \"'bottom'\" &&
    test \"\$(dconf read /org/onboard/show-status-icon)\" = false"
