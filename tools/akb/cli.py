import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from . import image, release
from .profile import resolve

ROOT = Path(__file__).resolve().parents[2]


def lint():
    for profile in sorted((ROOT / "profiles").glob("*.toml")):
        resolve(ROOT, profile.stem)
    scripts = [*sorted((ROOT / "features").rglob("*.sh")), *sorted((ROOT / "kindle").glob("*.sh"))]
    scripts.extend(path for path in (ROOT / "features").rglob("rootfs/**/*")
                   if path.is_file() and path.suffix != ".sh"
                   and path.read_bytes().startswith(b"#!/bin/sh\n"))
    for script in scripts:
        image.run("sh", "-n", str(script))
    job = (ROOT / "kindle" / "alpine.conf").read_text().splitlines()
    with tempfile.TemporaryDirectory() as directory:
        sections = []
        for line in job:
            if line.endswith("script") and not line.startswith((" ", "end ")):
                section = ["#!/bin/sh"]
            elif line == "end script":
                path = Path(directory) / f"job-{len(sections)}.sh"
                path.write_text("\n".join(section) + "\n")
                image.run("sh", "-n", str(path))
                sections.append(path)
            elif line.startswith(" "):
                section.append(line)
        image.run("shellcheck", "-e", "SC1091,SC2154", *map(str, scripts + sections))


def main():
    parser = argparse.ArgumentParser(prog="akb")
    commands = parser.add_subparsers(dest="command", required=True)
    for command in ("build", "verify", "list-features"):
        sub = commands.add_parser(command)
        sub.add_argument("profile", nargs="?")
        if command != "list-features":
            sub.add_argument("--engine", choices=("docker", "podman"), default=os.getenv("AKB_ENGINE", "docker"))
            sub.add_argument("--tag")
        if command == "build":
            sub.add_argument("--image", type=Path, default=Path("alpine.ext3"))
            sub.add_argument("--network", help="container build network (engine default if omitted)")
    pack = commands.add_parser("package")
    pack.add_argument("--image", type=Path, default=Path("alpine.ext3"))
    pack.add_argument("--output", type=Path, default=Path("alpine.zip"))
    commands.add_parser("lint")
    args = parser.parse_args()
    try:
        if args.command == "lint":
            lint()
        elif args.command == "package":
            release.package(ROOT, args.image, args.output)
        else:
            profile = resolve(ROOT, args.profile)
            if args.command == "list-features":
                for feature in profile.features:
                    print(f"{feature.name}: {feature.description}")
            else:
                tag = args.tag or f"alpine-kindle:{args.profile or 'xfce'}"
                if args.command == "build":
                    image.build(profile, args.engine, tag, args.image, args.network)
                else:
                    image.verify(profile, args.engine, tag)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"akb: {error}", file=sys.stderr)
        return 1
    return 0
