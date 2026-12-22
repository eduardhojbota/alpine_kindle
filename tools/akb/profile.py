import re
import tomllib
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Feature:
    name: str
    directory: Path
    description: str
    packages: tuple[str, ...]
    requires: tuple[str, ...]
    build_packages: tuple[str, ...]


@dataclass(frozen=True)
class Profile:
    alpine: str
    platform: str
    image_mib: int
    features: tuple[Feature, ...]


def read(path):
    with path.open("rb") as source:
        return tomllib.load(source)


def checked(value, pattern, label):
    if not isinstance(value, str) or not re.fullmatch(pattern, value):
        raise ValueError(f"invalid {label}: {value!r}")
    return value


def name(value):
    return checked(value, r"[a-z][a-z0-9-]*", "name")


def names(data, key, validate=name):
    values = data.get(key, [])
    if not isinstance(values, list):
        raise ValueError(f"{key} must be an array")
    return tuple(map(validate, values))


def package(value):
    return checked(value, r"[a-zA-Z0-9][a-zA-Z0-9+_.-]*", "package")


def resolve(root, selected=None):
    project = read(root / "alpine-kindle.toml")
    selected = name(selected or project["default_profile"])
    config = read(root / "profiles" / f"{selected}.toml")
    found = {}
    visiting = []

    def visit(feature_name):
        if feature_name in visiting:
            raise ValueError(f"feature cycle: {' -> '.join([*visiting, feature_name])}")
        if feature_name in found:
            return
        directory = root / "features" / feature_name
        spec = read(directory / "feature.toml")
        visiting.append(feature_name)
        dependencies = names(spec, "requires")
        for dependency in dependencies:
            visit(dependency)
        visiting.pop()
        found[feature_name] = Feature(
            feature_name, directory, spec["description"], names(spec, "packages", package),
            dependencies, names(spec, "build_packages", package),
        )

    for feature_name in names(config, "features"):
        visit(feature_name)
    image_mib = project["image_mib"]
    if type(image_mib) is not int or image_mib <= 0:
        raise ValueError("image_mib must be a positive integer")
    return Profile(
        checked(project["alpine"], r"\d+\.\d+(?:\.\d+)?", "Alpine version"),
        checked(project["platform"], r"linux/arm/v7", "platform"),
        image_mib, tuple(found.values()),
    )
