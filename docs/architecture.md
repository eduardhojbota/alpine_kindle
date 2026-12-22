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

`kindle-desktop-defaults` provides the e-ink appearance, pointer mapping, and
Onboard preferences directly from the repository. The build compiles a dconf
system defaults database from its keyfile; users can override the defaults.
The profile starts Onboard once through XFCE autostart. Alpine's Onboard package
doesn't install a system autostart entry, and its AT-SPI autostart is scoped to
GNOME and Unity; neither needs an XFCE override.
APK packages follow the selected stable Alpine series; mirrors can update
package versions between builds.
