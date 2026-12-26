#!/usr/bin/env bash
# Apps from the first tablet: Organic Maps, Brave and ODINv2. Run as your normal user.
#   bash desktop/apps.sh [maps] [brave] [odin]      default: all three
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo "Run this without sudo." >&2; exit 1; }

maps() {
    sudo pacman -S --needed --noconfirm flatpak
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    flatpak install --user -y flathub app.organicmaps.desktop
}
brave() {
    sudo pacman -S --needed --noconfirm brave-bin
    xdg-settings set default-web-browser brave-browser.desktop
}
odin() {
    local app=$HOME/Applications/ODINv2.AppImage menu=${XDG_DATA_HOME:-$HOME/.local/share}/applications
    sudo pacman -S --needed --noconfirm fuse2
    mkdir -p "$HOME/Applications" "$menu"
    [[ -s $app ]] || { curl -fL --retry 3 -o "$app.part" https://github.com/syncpoint/ODINv2/releases/download/v3.3.0/ODINv2-3.3.0.AppImage; mv "$app.part" "$app"; }
    chmod +x "$app"
    cat >"$menu/odinv2.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=ODINv2
Comment=Tactical map planning
Exec="$app"
Icon=applications-geography
Categories=Education;Geography;
EOF
}
for part in "${@:-all}"; do
    case $part in
        all) maps; brave; odin ;;
        maps|brave|odin) "$part" ;;
        *) echo "Unknown app: $part" >&2; exit 1 ;;
    esac
done
