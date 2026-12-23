#!/bin/sh
set -eu
log=$(mktemp)
rm -f "$log"
KINDLE_PERF_LOG=$log /usr/local/bin/kindle-perf-log --auto startgui
test ! -e "$log"
KINDLE_PERF_LOG=$log /usr/local/bin/kindle-perf-log manual
grep -q '^== manual ' "$log"
grep -Eq '^MemTotal [0-9]+ kB$' "$log"
grep -Eq '^MemAvailable(Estimate)? [0-9]+ kB' "$log"
grep -Eq '^proc .* rss_kB=[0-9]+ pss_kB=' "$log"
rm -f "$log"
