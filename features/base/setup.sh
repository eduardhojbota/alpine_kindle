#!/bin/sh
set -eu
echo kindle > /etc/hostname
printf '%s\n' "https://dl-cdn.alpinelinux.org/alpine/v${ALPINE_SERIES}/main" \
    "https://dl-cdn.alpinelinux.org/alpine/v${ALPINE_SERIES}/community" > /etc/apk/repositories
apk del --no-network alpine-baselayout alpine-keys alpine-release apk-tools busybox musl-utils
mkdir -p /run/dbus /dev /proc /sys
