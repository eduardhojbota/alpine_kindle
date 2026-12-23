import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from xml.etree import ElementTree

from tools.akb.cli import ROOT
from tools.akb.profile import resolve

MENU = ROOT / "features/openbox-desktop/rootfs/usr/local/libexec/kindle/openbox-apps-menu"


def entry(directory, name, body):
    path = Path(directory, "applications", f"{name}.desktop")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("[Desktop Entry]\nType=Application\n" + body)


class AppsMenuTests(unittest.TestCase):
    def menu(self, setup):
        with tempfile.TemporaryDirectory() as temp:
            home, local, system = (Path(temp, name) for name in ("home", "local", "system"))
            setup(home, local, system)
            result = subprocess.run(
                ["sh", str(MENU)], capture_output=True, text=True, timeout=10, check=True,
                env={"PATH": os.environ["PATH"], "HOME": temp, "XDG_DATA_HOME": str(home),
                     "XDG_DATA_DIRS": f"{local}:{system}"},
            )
        tree = ElementTree.fromstring(result.stdout)
        return [(item.get("label"), item.findtext("action/command")) for item in tree.iter("item")]

    def test_lists_launchable_apps_sorted_with_xml_safe_commands(self):
        def setup(home, local, system):
            entry(system, "zed", "Name=zed & co\nExec=zed --open %F <x>\n")
            entry(system, "alpha", 'Name=Alpha\nExec=alpha "quoted arg" %u 100%%\n')
            entry(system, "top", "Name=Top\nExec=top\nTerminal=true\n")
            entry(system, "hidden", "Name=Hidden\nExec=hidden\nNoDisplay=true\n")
            entry(system, "xfce-only", "Name=XFCE only\nExec=x\nOnlyShowIn=XFCE;\n")
            entry(system, "link", "Name=Link\nExec=x\nType=Link\n")
        items = self.menu(setup)
        self.assertEqual(items[:-1], [
            ("Alpha", 'alpha "quoted arg"  100%'),
            ("Top", "xterm -e top"),
            ("zed & co", "zed --open  <x>"),
        ])
        self.assertEqual(items[-1][0], "Install apps (apk)")

    def test_user_entries_override_and_hide_system_ones(self):
        def setup(home, local, system):
            entry(system, "tint2", "Name=Tint2\nExec=tint2\n")
            entry(home, "tint2", "Name=tint2\nHidden=true\n")
            entry(system, "badwolf", "Name=Badwolf\nExec=/usr/bin/badwolf\n")
            entry(local, "badwolf", "Name=Badwolf\nExec=/usr/local/bin/badwolf %U\n")
        items = self.menu(setup)
        self.assertEqual(items[:-1], [("Badwolf", "/usr/local/bin/badwolf")])


class OpenboxProfileTests(unittest.TestCase):
    def test_openbox_image_leaves_out_the_xfce_stack(self):
        profile = resolve(ROOT, "openbox")
        names = {feature.name for feature in profile.features}
        packages = {package for feature in profile.features for package in feature.packages}
        self.assertTrue({"openbox", "tint2", "xterm", "pcmanfm", "svkbd", "badwolf"} <= packages)
        self.assertFalse({"xfce4", "thunar", "onboard", "xfce4-genmon-plugin", "xfce4-terminal"} & packages)
        self.assertFalse({"xfce-desktop", "onboard-keyboard", "kindle-exit"} & names)
        self.assertIn("glib-faccessat-compat", names)


if __name__ == "__main__":
    unittest.main()
