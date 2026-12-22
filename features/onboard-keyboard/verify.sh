#!/bin/sh
set -eu
test -x /usr/local/bin/onboard-toggle
test -s /home/alpine/.config/xfce4/panel/launcher-13/onboard-toggle.desktop
command -v onboard
