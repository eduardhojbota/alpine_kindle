# Build architecture

`alpine-kindle.toml` selects the Alpine series, ARM platform and ext3 size.
`profiles/xfce.toml` selects features. `tools.akb` resolves feature dependencies,
renders a container context, and installs the union of runtime packages. A
separate builder stage produces compiled helpers when requested.

The builder exports the stopped container to a tarball and uses `mke2fs -d`
to populate an ext3 file without host mounts, loop devices or chroot. Runtime
checks use disposable ARM containers; verification scripts aren't shipped.
`package` writes the KUAL ZIP, including the standalone Kindle launch scripts.
The launch scripts share mount and teardown code but do not need Python or a
container engine on the Kindle.

The dotfiles feature fetches a pinned upstream commit at build time rather than
vendoring it. APK packages follow the selected stable Alpine series; mirrors can
update package versions between builds.
