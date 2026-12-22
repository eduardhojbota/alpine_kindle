#!/bin/sh
set -eu
out=/out/glib-faccessat-compat/usr/local/lib
mkdir -p "$out"
cc -Wall -Wextra -Werror -O2 -fPIC -shared -o "$out/kindle-faccessat.so" faccessat.c -ldl
cc -Wall -Wextra -Werror -O2 -o /tmp/faccessat-test test.c -ldl
cc -Wall -Wextra -Werror -O2 -fPIC -shared -o /tmp/old-faccessat.so old-kernel.c
LD_PRELOAD="$out/kindle-faccessat.so:/tmp/old-faccessat.so" /tmp/faccessat-test
