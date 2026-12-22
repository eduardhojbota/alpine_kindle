#!/bin/sh
set -eu
LD_PRELOAD=/usr/local/lib/kindle-faccessat.so /usr/bin/python3 - <<'PY'
import ctypes

process = ctypes.CDLL(None)
shim = ctypes.CDLL("/usr/local/lib/kindle-faccessat.so")
assert ctypes.cast(process.faccessat, ctypes.c_void_p).value == ctypes.cast(shim.faccessat, ctypes.c_void_p).value
assert process.faccessat(-100, b"/etc/passwd", 0, 0x300) == 0
PY
