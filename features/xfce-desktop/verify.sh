#!/bin/sh
set -eu
test -x /startgui.sh
test -x /usr/bin/Xephyr
test -x /usr/bin/startxfce4
test -r /usr/share/xfce4/helpers/badwolf.desktop
grep -qx 'WebBrowser=badwolf' /home/alpine/.config/xfce4/helpers.rc
su alpine -c 'test -w /home/alpine/Desktop'
su alpine -c 'test -w /home/alpine'
python3 - <<'PY'
from pathlib import Path
from xml.etree import ElementTree

config = Path("/home/alpine/.config/xfce4")
panel = ElementTree.parse(config / "xfconf/xfce-perchannel-xml/xfce4-panel.xml")
active = panel.findall(".//property[@name='plugin-ids']/value")
plugins = {p.attrib["name"]: p for p in panel.findall("./property[@name='plugins']/property")}
launchers = []
menus = []
for entry in active:
    number = entry.attrib["value"]
    plugin = plugins[f"plugin-{number}"]
    if plugin.attrib["value"] == "launcher":
        item = plugin.find("./property[@name='items']/value").attrib["value"]
        assert (config / f"panel/launcher-{number}" / item).is_file(), item
        launchers.append(item)
    elif plugin.attrib["value"] == "applicationsmenu":
        menus.append(plugin.find("./property[@name='button-title']").attrib["value"])
assert menus == ["Apps"], menus
assert launchers.count("onboard-toggle.desktop") == 1, launchers
assert launchers.count("kindle-exit.desktop") == 1, launchers
PY
