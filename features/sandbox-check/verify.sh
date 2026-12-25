#!/bin/sh
set -eu
probe=/usr/local/libexec/kindle/kindle-ns-probe
test -x "$probe"
# Static: no ELF interpreter, so the Kindle side can run it directly.
if grep -q 'ld-musl' "$probe"; then exit 1; fi
"$probe" | grep -Eq '^uid=0 user=[^ ]+ mount=[^ ]+ pid=[^ ]+ net=[^ ]+ ipc=[^ ]+ uts=[^ ]+ seccomp=[^ ]+$'
uid=$(id -u alpine)
"$probe" "$uid" "$(id -g alpine)" | grep -q "^uid=$uid user="
