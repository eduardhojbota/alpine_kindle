#!/bin/sh
set -eu
panel=/home/alpine/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
grep -q '<value type="int" value="3"/>' "$panel"
if grep -q 'name="plugin-13"' "$panel"; then
    echo "Unexpected existing keyboard launcher in $panel" >&2
    exit 1
fi
sed -i -e 's#<value type="int" value="3"/>#&<value type="int" value="13"/>#' \
    -e 's#<property name="plugin-3" type="string" value="launcher">#<property name="plugin-13" type="string" value="launcher"><property name="items" type="array"><value type="string" value="onboard-toggle.desktop"/></property><property name="disable-tooltips" type="bool" value="true"/><property name="show-label" type="bool" value="false"/></property>&#' "$panel"
grep -q 'name="plugin-13"' "$panel"

tmp=$(mktemp -d)
trap 'rm -f "$tmp/onboard"; rmdir "$tmp"' EXIT
mkdir -p /home/alpine/.config/dconf
sed 's#^\[\([^]/][^]]*\)\]$#[org/onboard/\1]#; s#^\[/\]$#[org/onboard]#' \
    /home/alpine/.config/org_onboard.dconf.dump > "$tmp/onboard"
dconf compile /home/alpine/.config/dconf/user "$tmp"
chown -R alpine:alpine /home/alpine/.config
chown alpine:alpine /home/alpine
chmod 2755 /home/alpine
