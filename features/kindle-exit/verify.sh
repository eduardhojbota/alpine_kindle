#!/bin/sh
set -eu
test -x /usr/local/bin/kindle-exit
test -x /usr/local/libexec/kindle/xfce4-session
if env -u KINDLE_XFCE_PID /usr/local/bin/kindle-exit; then
    echo "Exit unexpectedly accepted an unmanaged session" >&2
    exit 1
fi
