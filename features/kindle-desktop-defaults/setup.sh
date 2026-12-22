#!/bin/sh
set -eu
dconf update
chown -R alpine:alpine /home/alpine/.config/autostart
chown alpine:alpine /home/alpine/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml
