#!/bin/sh
set -eu
out=/out/openbox-desktop/usr/local/lib
mkdir -p "$out"
cc -Wall -Wextra -Werror -O2 -fPIC -shared -o "$out/kindle-openbox-icons.so" openbox-icons.c -ldl -lX11
