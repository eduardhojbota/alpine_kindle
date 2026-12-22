import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from tools.akb.cli import ROOT
from tools.akb.profile import resolve
from tools.akb.release import package
from tools.akb.render import render


class BuildTests(unittest.TestCase):
    def test_dependency_order_and_cycle(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "alpine-kindle.toml").write_text(
                'alpine = "3.25"\nplatform = "linux/arm/v7"\n'
                'image_mib = 2048\ndefault_profile = "test"\n'
            )
            (root / "profiles").mkdir()
            (root / "profiles/test.toml").write_text('features = ["desktop", "base"]\n')
            for name, requires in (("base", "[]"), ("desktop", '["base"]')):
                feature = root / "features" / name
                feature.mkdir(parents=True)
                (feature / "feature.toml").write_text(f'description = "{name}"\nrequires = {requires}\n')
            self.assertEqual([f.name for f in resolve(root).features], ["base", "desktop"])
            (root / "features/base/feature.toml").write_text('requires = ["desktop"]\n')
            with self.assertRaisesRegex(ValueError, "desktop -> base -> desktop"):
                resolve(root)

    def test_render_stages_payload_before_setup_without_shipping_tests(self):
        with tempfile.TemporaryDirectory() as temp:
            context = Path(temp)
            render(resolve(ROOT), context)
            recipe = (context / "Containerfile").read_text()
            self.assertLess(recipe.index("COPY onboard-keyboard/rootfs"), recipe.index("COPY onboard-keyboard/setup.sh"))
            self.assertFalse((context / "onboard-keyboard/verify.sh").exists())
            self.assertIn("FROM alpine:3.25 AS image", recipe)

    def test_zip_places_kual_launchers_at_archive_root(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            image = folder / "custom.ext3"
            image.write_bytes(b"filesystem")
            output = folder / "alpine.zip"
            package(ROOT, image, output)
            with ZipFile(output) as archive:
                self.assertEqual(set(archive.namelist()), {
                    "alpine.conf", "alpine.sh", "alpine-mounts.sh", "alpine.ext3",
                })
                self.assertEqual(archive.read("alpine.ext3"), b"filesystem")
