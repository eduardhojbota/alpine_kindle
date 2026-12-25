#!/bin/sh
set -eu
addgroup -S bwrap
addgroup alpine bwrap
/usr/local/sbin/kindle-bwrap-setuid on
