#!/bin/sh
set -eu
home=/home/alpine
printf 'openbox\n' > /etc/kindle-desktop
chown -R alpine:alpine "$home/.config" "$home/.local"
chown alpine:alpine "$home"
