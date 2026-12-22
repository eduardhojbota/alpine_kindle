#!/bin/sh
set -eu
test -x /startgui.sh
test -x /usr/bin/Xephyr
test -x /usr/bin/startxfce4
su alpine -c 'test -w /home/alpine'
test -s /home/alpine/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
