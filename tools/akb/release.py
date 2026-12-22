from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

LAUNCHERS = ("alpine.conf", "alpine.sh", "alpine-mounts.sh")


def package(root, image, output):
    with TemporaryDirectory(prefix=".akb-package-", dir=output.parent) as staging:
        archive = Path(staging) / output.name
        with ZipFile(archive, "w", compression=ZIP_DEFLATED) as release:
            release.write(image, "alpine.ext3")
            for launcher in LAUNCHERS:
                release.write(root / "kindle" / launcher, launcher)
        archive.replace(output)
