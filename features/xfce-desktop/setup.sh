#!/bin/sh
set -eu
home=/home/alpine
mkdir -p "$home/Desktop"
rm -f "$home/.config/xfce4/panel/battery-8.rc" \
    "$home/.config/xfce4/panel/launcher-3/15657327521.desktop" \
    "$home/.config/xfce4/panel/launcher-4/15657330572.desktop"
chown -R alpine:alpine "$home/Desktop" "$home/.config"
