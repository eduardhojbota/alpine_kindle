#!/bin/sh
set -eu
home=/home/alpine
mkdir -p "$home/Desktop"
chown -R alpine:alpine "$home/Desktop" "$home/.config"
chown alpine:alpine "$home"
chmod 2755 "$home"
