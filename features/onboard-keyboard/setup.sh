#!/bin/sh
set -eu
tmp=$(mktemp -d)
trap 'rm -f "$tmp/onboard"; rmdir "$tmp"' EXIT
mkdir -p /home/alpine/.config/dconf
sed 's#^\[\([^]/][^]]*\)\]$#[org/onboard/\1]#; /^\[\/\]$/c\[org/onboard]\nshow-status-icon=false' \
    /home/alpine/.config/org_onboard.dconf.dump > "$tmp/onboard"
dconf compile /home/alpine/.config/dconf/user "$tmp"
chown -R alpine:alpine /home/alpine/.config
chown alpine:alpine /home/alpine
chmod 2755 /home/alpine
