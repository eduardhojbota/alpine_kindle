import io
import subprocess
import tarfile
import tempfile
import uuid
from pathlib import Path

from .render import render


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def verify(profile, engine, image):
    for feature in profile.features:
        script = feature.directory / "verify.sh"
        if script.is_file():
            print(f"Verifying {feature.name}", flush=True)
            with script.open("rb") as source:
                run(engine, "run", "--rm", "--platform", profile.platform, "-i",
                    image, "/bin/sh", "-s", stdin=source)


def export_rootfs(engine, container, output):
    # Runtimes inject their own resolver and host configuration. Export the
    # release defaults, never the build machine's network configuration.
    replacements = {
        "etc/resolv.conf": b"nameserver 8.8.8.8\n",
        "etc/hosts": b"127.0.0.1\tlocalhost localhost.localdomain\n::1\t\tlocalhost localhost.localdomain\n",
        "etc/hostname": b"kindle\n",
    }
    with tempfile.TemporaryFile() as raw:
        run(engine, "export", container, stdout=raw)
        raw.seek(0)
        with tarfile.open(fileobj=raw) as source, tarfile.open(output, "w") as target:
            for member in source:
                name = member.name.removeprefix("./")
                if name not in replacements and name not in {".dockerenv", "dev/console", "run/.containerenv"}:
                    target.addfile(member, source.extractfile(member) if member.isfile() else None)
            for name, content in replacements.items():
                member = tarfile.TarInfo(name)
                member.mode = 0o644
                member.size = len(content)
                target.addfile(member, io.BytesIO(content))


def build(profile, engine, tag, destination, network=None):
    destination = destination.resolve()
    with tempfile.TemporaryDirectory(prefix="akb-") as scratch:
        work = Path(scratch)
        context = work / "context"
        context.mkdir()
        render(profile, context)
        network_args = ["--network", network] if network else []
        run(engine, "build", *network_args, "--platform", profile.platform, "-t", tag,
            "-f", str(context / "Containerfile"), str(context))
        container = f"akb-{uuid.uuid4().hex}"
        run(engine, "create", "--platform", profile.platform, "--name", container, tag)
        try:
            tar = work / "rootfs.tar"
            export_rootfs(engine, container, tar)
            with tempfile.TemporaryDirectory(prefix=".akb-", dir=destination.parent) as staging:
                image = Path(staging) / destination.name
                run("mke2fs", "-q", "-t", "ext3", "-b", "4096", "-O",
                    "none,has_journal,ext_attr,resize_inode,dir_index,filetype,sparse_super,large_file",
                    "-E", "nodiscard", "-d", str(tar),
                    str(image), f"{profile.image_mib}M")
                run("tune2fs", "-i", "0", "-c", "0", str(image))
                image.replace(destination)
        finally:
            run(engine, "rm", container)
