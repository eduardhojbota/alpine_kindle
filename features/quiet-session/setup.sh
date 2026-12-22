#!/bin/sh
set -eu
chown -R alpine:alpine /home/alpine/.config
chown alpine:alpine /home/alpine
chmod 2755 /home/alpine
