#!/bin/sh
set -eu
toggle=/usr/local/sbin/kindle-bwrap-setuid
hook=/etc/apk/commit_hooks.d/kindle-bwrap-setuid.hook
mode() { stat -c '%a %U %G' /usr/bin/bwrap; }

id -nG alpine | tr ' ' '\n' | grep -qx bwrap
test "$(mode)" = '4750 root bwrap'
test "$("$toggle" status)" = on
/usr/bin/bwrap --version | grep -qx 'bubblewrap 0.11.2'
apk_version=$(/usr/local/libexec/kindle/bwrap-apk --version)

"$toggle" off
test "$(mode)" = '755 root root'
test "$(/usr/bin/bwrap --version)" = "$apk_version"
test "$("$toggle" status)" = off
"$hook" post-commit
test "$(mode)" = '755 root root'

"$toggle" on
test "$(mode)" = '4750 root bwrap'
# An apk upgrade overwrites /usr/bin/bwrap with a plain binary.
install -m 0755 /usr/local/libexec/kindle/bwrap-apk /usr/bin/bwrap
"$hook" pre-commit
test "$(mode)" = '755 root root'
"$hook" post-commit
test "$(mode)" = '4750 root bwrap'
test "$(/usr/local/libexec/kindle/bwrap-apk --version)" = "$apk_version"
