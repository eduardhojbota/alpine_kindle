#!/bin/sh
set -eu
panel=/home/alpine/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
grep -q 'type="string" value="battery"/>' "$panel"
sed -i 's#<property name="\(plugin-[0-9]*\)" type="string" value="battery"/>#<property name="\1" type="string" value="genmon"><property name="command" type="string" value="/usr/local/bin/kindle-battery"/><property name="use-label" type="bool" value="false"/><property name="update-period" type="int" value="60000"/><property name="enable-single-row" type="bool" value="true"/></property>#' "$panel"
rm -f /home/alpine/.config/xfce4/panel/battery-*.rc
