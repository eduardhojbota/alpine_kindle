#!/bin/sh
set -eu
test -x /startgui.sh
test -x /usr/bin/Xephyr
test -x /usr/bin/startxfce4
test -x /usr/bin/badwolf
test -r /usr/share/applications/badwolf.desktop
test -r /usr/share/xfce4/helpers/badwolf.desktop
test -x /usr/local/bin/badwolf
test -x /usr/local/libexec/kindle/badwolf-sandbox
desktop-file-validate /usr/local/share/applications/badwolf.desktop
grep -qx 'Exec=/usr/local/bin/badwolf %U' /usr/local/share/applications/badwolf.desktop
grep -qx 'Exec=/usr/local/libexec/kindle/badwolf-sandbox' /etc/xdg/autostart/kindle-badwolf-sandbox.desktop
probe=$(mktemp -d)
mkdir "$probe/ok" "$probe/fail"
printf '#!/bin/sh\nexit 0\n' > "$probe/ok/bwrap"
printf '#!/bin/sh\nexit 1\n' > "$probe/fail/bwrap"
chmod -R a+rX "$probe"
chmod a+x "$probe/ok/bwrap" "$probe/fail/bwrap"
install -d -o alpine -g alpine "$probe/home"
if su alpine -c "env HOME=$probe/home PATH=$probe/fail:\$PATH /usr/local/libexec/kindle/badwolf-sandbox" 2>/dev/null; then
    echo 'Sandbox probe accepted a failing bubblewrap' >&2
    exit 1
fi
grep -qx 'Name=Badwolf (no sandbox)' "$probe/home/.local/share/applications/badwolf.desktop"
grep -q 'WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1' "$probe/home/.cache/badwolf-sandbox.log"
su alpine -c "env HOME=$probe/home PATH=$probe/ok:\$PATH /usr/local/libexec/kindle/badwolf-sandbox"
test ! -e "$probe/home/.local/share/applications/badwolf.desktop"
rm -rf "$probe"
grep -qx 'WebBrowser=badwolf' /home/alpine/.config/xfce4/helpers.rc
for type in text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https; do
    su -l alpine -c "LC_ALL=C gio mime '$type'" |
        grep -Eq '^Default application for .*: badwolf\.desktop$'
done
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
