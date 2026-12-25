#!/bin/sh
set -eu
for program in /usr/bin/Xephyr /usr/bin/openbox /usr/bin/tint2 /usr/bin/xterm /usr/bin/pcmanfm \
    /usr/bin/xdotool /usr/bin/xrdb /usr/bin/dbus-run-session /startgui.sh /usr/local/bin/kindle-exit \
    /usr/local/libexec/kindle/openbox-session /usr/local/libexec/kindle/openbox-startup \
    /usr/local/libexec/kindle/openbox-apps-menu /usr/local/libexec/kindle/browser-label \
    /usr/local/libexec/kindle/apk-shell; do
    test -x "$program"
done
test -r /usr/share/themes/KindleInk/openbox-3/themerc
test -r /usr/local/lib/kindle-openbox-icons.so
grep -q 'kindle-openbox-icons.so' /usr/local/libexec/kindle/openbox-session
test "$(cat /etc/kindle-desktop)" = openbox
for config in openbox/rc.xml openbox/menu.xml tint2/tint2rc gtk-3.0/settings.ini libfm/libfm.conf \
    pcmanfm/default/pcmanfm.conf; do
    su alpine -c "test -w /home/alpine/.config/$config"
done
grep -q '<name>KindleInk</name>' /home/alpine/.config/openbox/rc.xml
grep -q 'execute="/usr/local/libexec/kindle/openbox-apps-menu"' /home/alpine/.config/openbox/menu.xml
grep -qx 'panel_items = EPPPTPPPE' /home/alpine/.config/tint2/tint2rc
# shellcheck disable=SC2016 # $HOME is matched literally in tint2rc.
for command in /usr/local/bin/badwolf xterm 'pcmanfm --no-desktop "$HOME"' 'xdotool key alt+F1' \
    /usr/local/bin/kindle-keyboard 'xdotool key alt+F4' /usr/local/bin/kindle-exit; do
    grep -Fqx -e "button_lclick_command = $command" -e "execp_lclick_command = $command" \
        /home/alpine/.config/tint2/tint2rc
done

menu=$(su alpine -c /usr/local/libexec/kindle/openbox-apps-menu)
for app in Badwolf XTerm 'PCMan File Manager'; do
    printf '%s\n' "$menu" | grep -q "label=\"$app\""
done
printf '%s\n' "$menu" | grep -q '<command>/usr/local/bin/badwolf</command>'
printf '%s\n' "$menu" | grep -q 'label="Install apps (apk)"'

if env -u KINDLE_OPENBOX_PID /usr/local/bin/kindle-exit 2>/dev/null; then
    echo 'Exit unexpectedly accepted an unmanaged session' >&2
    exit 1
fi
if KINDLE_OPENBOX_PID=$$ /usr/local/bin/kindle-exit 2>/dev/null; then
    echo 'Exit unexpectedly accepted a process that is not Openbox' >&2
    exit 1
fi

for package in xfce4-session xfwm4 xfdesktop thunar tumbler onboard xfce4-genmon-plugin; do
    if apk info -e "$package" >/dev/null; then
        echo "Unexpected XFCE-era package in the Openbox image: $package" >&2
        exit 1
    fi
done
apk --version >/dev/null
ls /etc/apk/keys/*.pub >/dev/null
grep -Eq '^https://dl-cdn\.alpinelinux\.org/alpine/v[0-9]+\.[0-9]+/main$' /etc/apk/repositories
grep -Eq '^https://dl-cdn\.alpinelinux\.org/alpine/v[0-9]+\.[0-9]+/community$' /etc/apk/repositories
test -x /usr/bin/sudo
for hidden in 'Desktop Preferences' Tint2 'Tint2 Settings' UXTerm; do
    if printf '%s\n' "$menu" | grep -q "label=\"$hidden\""; then
        echo "Apps menu shows hidden entry: $hidden" >&2
        exit 1
    fi
done
