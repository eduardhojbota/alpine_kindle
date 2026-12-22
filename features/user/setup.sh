#!/bin/sh
set -eu
adduser -D -s /bin/bash alpine
printf 'alpine:alpine\n' | chpasswd
addgroup sudo
addgroup alpine sudo
echo '%sudo ALL=(ALL) ALL' >> /etc/sudoers
