#!/bin/sh
set -eu
tmp=$(mktemp -d)
trap 'rm -f "$tmp/class/power_supply/BAT0/type" "$tmp/class/power_supply/BAT0/capacity"; rmdir "$tmp/class/power_supply/BAT0" "$tmp/class/power_supply" "$tmp/class" "$tmp"' EXIT
mkdir -p "$tmp/class/power_supply/BAT0"
test "$(/usr/local/bin/kindle-battery "$tmp")" = N/A
printf 'Battery\n' > "$tmp/class/power_supply/BAT0/type"
printf '74\n' > "$tmp/class/power_supply/BAT0/capacity"
test "$(/usr/local/bin/kindle-battery "$tmp")" = 74%
