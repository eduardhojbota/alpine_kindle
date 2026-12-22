#!/bin/sh
chmod a+w /dev/shm
size=$(xwininfo -root -display :0 | awk '/geometry/ {print $2; exit}')
DISPLAY=:0 Xephyr :1 -title L:D_N:application_ID:xephyr -ac -br -screen "$size" -cc 4 -reset -terminate &
xephyr=$!
trap 'kill "$xephyr" 2>/dev/null || :; wait "$xephyr" 2>/dev/null || :' EXIT
sleep 3
su alpine -c 'env DISPLAY=:1 startxfce4'
