#!/usr/bin/env bash
# Desktop setup for the T1550. Run as your normal user, inside the Plasma desktop.
#   bash desktop/install.sh
set -euo pipefail
here=$(dirname "$(realpath "$0")")
[[ $EUID -ne 0 ]] || { echo "Run this without sudo." >&2; exit 1; }

bash "$here/tablet-setup.sh"
sudo pacman -S --needed --noconfirm pyside6 layer-shell-qt wl-clipboard libnotify libpulse \
    pipewire-audio wireplumber bluez-utils spectacle gwenview

echo "Swipe-down menu, speaker and dock beeps"
sudo install -Dm755 -t /usr/local/bin "$here"/t1550-{speaker,dock-beep,panel}
sudo install -Dm644 -t /usr/local/share/t1550 "$here/panel.qml"
sudo install -Dm644 -t /etc/systemd/user "$here"/t1550-*.service
systemctl --user daemon-reload
for unit in t1550-speaker t1550-dock-beep t1550-panel; do
    systemctl --user enable "$unit.service"
    systemctl --user restart "$unit.service" || echo "NOTE: $unit did not start. See: systemctl --user status $unit" >&2
done

echo "KDE's own charger and USB sounds off, so only the dock beeps play"
quiet() { kwriteconfig6 --file "$1.notifyrc" --group "Event/$2" --key Action "$3"; }
quiet powerdevil pluggedin ''
quiet powerdevil unplugged ''
quiet plasma_workspace deviceAdded Popup
quiet plasma_workspace deviceRemoved Popup

echo "Hiding technical apps from the start menu"
menu=${XDG_DATA_HOME:-$HOME/.local/share}/applications
mkdir -p "$menu"
while read -r app; do
    [[ -z $app || $app == \#* || -e $menu/$app.desktop ]] && continue
    [[ -e /usr/share/applications/$app.desktop ]] || continue
    { sed '/^NoDisplay=/d; /^\[Desktop Entry\]/a NoDisplay=true' "/usr/share/applications/$app.desktop"; } >"$menu/$app.desktop"
done <"$here/hidden-apps.txt"
kbuildsycoca6 >/dev/null 2>&1 || true

bash "$here/theme.sh"
