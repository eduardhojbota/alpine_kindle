#!/bin/sh
set -eu
out=/out/sandbox-check/usr/local/libexec/kindle
mkdir -p "$out"
# Static, so the Kindle side can run it from the image without Alpine's libraries.
cc -Wall -Wextra -Werror -O2 -static -o "$out/kindle-ns-probe" ns-probe.c
"$out/kindle-ns-probe" >/dev/null
