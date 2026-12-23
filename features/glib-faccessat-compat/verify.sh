#!/bin/sh
set -eu
test -r /usr/local/lib/kindle-faccessat.so
# The builder already runs the old-kernel regression test; when Python is
# present, also confirm the shipped shim interposes faccessat in this image.
command -v python3 >/dev/null || exit 0
LD_PRELOAD=/usr/local/lib/kindle-faccessat.so /usr/bin/python3 - <<'PY'
import ctypes

process = ctypes.CDLL(None)
shim = ctypes.CDLL("/usr/local/lib/kindle-faccessat.so")
assert ctypes.cast(process.faccessat, ctypes.c_void_p).value == ctypes.cast(shim.faccessat, ctypes.c_void_p).value
assert process.faccessat(-100, b"/etc/passwd", 0, 0x300) == 0
PY
