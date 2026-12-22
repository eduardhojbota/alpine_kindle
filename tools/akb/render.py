import shutil


def render(profile, context):
    """Stage only build inputs; feature checks stay outside the exported rootfs."""
    builder = []
    image = []
    packages = sorted({pkg for feature in profile.features for pkg in feature.packages})
    build_packages = sorted({pkg for feature in profile.features for pkg in feature.build_packages})
    base = f"alpine:{profile.alpine}"
    if build_packages:
        builder = [
            f"FROM {base} AS builder",
            f"RUN apk add --no-cache {' '.join(build_packages)}",
        ]
    image.extend([
        f"FROM {base} AS image",
        f"ARG ALPINE_SERIES={'.'.join(profile.alpine.split('.')[:2])}",
        "RUN apk update && apk upgrade" + (f" && apk add {' '.join(packages)}" if packages else ""),
    ])
    for feature in profile.features:
        source = feature.directory
        target = context / feature.name
        target.mkdir()
        prefix = feature.name
        if (source / "build").is_dir():
            if not build_packages or not (source / "build" / "build.sh").is_file():
                raise ValueError(f"{prefix}: build/ requires build packages and build.sh")
            shutil.copytree(source / "build", target / "build")
            builder.extend([
                f"COPY {prefix}/build/ /build/{prefix}/",
                f"RUN cd /build/{prefix} && sh build.sh",
            ])
            image.append(f"COPY --from=builder /out/{prefix}/ /")
        if (source / "rootfs").is_dir():
            shutil.copytree(source / "rootfs", target / "rootfs", symlinks=True)
            image.append(f"COPY {prefix}/rootfs/ /")
        if (source / "setup.sh").is_file():
            shutil.copy2(source / "setup.sh", target / "setup.sh")
            image.extend([
                f"COPY {prefix}/setup.sh /tmp/akb-setup",
                "RUN sh /tmp/akb-setup && rm /tmp/akb-setup",
            ])
    (context / "Containerfile").write_text("\n".join(builder + image) + "\n")
