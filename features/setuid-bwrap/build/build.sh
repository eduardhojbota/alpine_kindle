#!/bin/sh
set -eu
# 0.11.2 is the last bubblewrap release that can run setuid; Alpine's 0.12+
# refuses to. WebKit runs /usr/bin/bwrap, so kindle-bwrap-setuid swaps it in.
version=0.11.2
sha256=69abc30005d2186baf7737feacd8da35633b93cf5af38838ecff17c5f8e924f6
tarball=bubblewrap-$version.tar.xz
wget -q -O "$tarball" "https://github.com/containers/bubblewrap/releases/download/v$version/$tarball"
echo "$sha256  $tarball" | sha256sum -c -
tar -xJf "$tarball"
cd "bubblewrap-$version"
meson setup output -Dsupport_setuid=true -Dman=disabled -Dtests=false \
    -Dselinux=disabled -Dbash_completion=disabled -Dzsh_completion=disabled
meson compile -C output
./output/bwrap --version | grep -qx "bubblewrap $version"
install -D -m 0755 output/bwrap /out/setuid-bwrap/usr/local/libexec/kindle/bwrap-setuid
