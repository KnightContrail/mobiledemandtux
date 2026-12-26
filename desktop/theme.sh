#!/usr/bin/env bash
# The look: ChromeOS theme and Tela icons, made near-black and solid, with a square taskbar.
# Run as your normal user inside the Plasma desktop. Safe to run again if a theme change
# in System Settings undoes it.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
[[ $EUID -ne 0 ]] || { echo "Run this without sudo." >&2; exit 1; }
CHROMEOS=f3c111ad412ecd81aecb3592cee2f9c1bf67cc86
TELA=a1fffc5bfab716bd022dd228ee96fe3965cdb33d
share=${XDG_DATA_HOME:-$HOME/.local/share}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

get() { # repo commit
    mkdir -p "$tmp/$1"
    curl -fsSL --retry 3 "https://codeload.github.com/vinceliuice/$1/tar.gz/$2" | tar -xz -C "$tmp/$1" --strip-components=1
}

theme=$share/plasma/desktoptheme/T1550
if [[ ! -d $theme ]]; then
    echo "Downloading the ChromeOS theme..."
    get ChromeOS-kde $CHROMEOS
    src=$tmp/ChromeOS-kde
    mkdir -p "$share"/{plasma/desktoptheme,aurorae/themes,color-schemes,wallpapers}
    python3 "$here/darken.py" "$src/color-schemes/ChromeOSDark.colors" "$share/color-schemes/T1550Dark.colors"

    cp -r "$src/plasma/desktoptheme/ChromeOS" "$theme.new"
    # The solid versions of the backgrounds, so nothing shows through menus or the taskbar.
    rm -rf "$theme.new/translucent"
    cp -r "$theme.new/solid/." "$theme.new/"
    cp "$share/color-schemes/T1550Dark.colors" "$theme.new/colors"
    rm -f "$theme.new/metadata.desktop"
    sed -i -e 's/"Id": "ChromeOS"/"Id": "T1550"/' -e 's/"Name": "ChromeOS"/"Name": "T1550"/' "$theme.new/metadata.json"
    sed -i '/AdaptiveTransparency/,/enabled/s/enabled=true/enabled=false/' "$theme.new/plasmarc"
    python3 "$here/darken.py" --theme "$theme.new"
    mv "$theme.new" "$theme"

    deco=$share/aurorae/themes/T1550
    rm -rf "$deco"; cp -r "$src/aurorae/ChromeOS-dark" "$deco"
    mv "$deco/ChromeOS-darkrc" "$deco/T1550rc"
    # Finger-sized window buttons.
    sed -i -e 's/^ButtonWidth=.*/ButtonWidth=36/' -e 's/^ButtonHeight=.*/ButtonHeight=36/' -e 's/^TitleHeight=.*/TitleHeight=28/' "$deco/T1550rc"
    rm -f "$deco/metadata.desktop"
    sed -i 's/ChromeOS-dark/T1550/g' "$deco/metadata.json"
    python3 "$here/darken.py" --theme "$deco"

    python3 "$here/darken.py" --picture "$src/wallpaper/ChromeOS-dark/contents/images/1920x1080.jpg" "$share/wallpapers/T1550.jpg"
fi
if [[ ! -d $share/icons/Tela-dark ]]; then
    echo "Downloading the Tela icons..."
    get Tela-icon-theme $TELA
    bash "$tmp/Tela-icon-theme/install.sh" -d "$share/icons" standard >/dev/null || true
    [[ -d $share/icons/Tela-dark ]] || { echo "The icons did not install." >&2; exit 1; }
fi

echo "Applying..."
plasma-apply-colorscheme T1550Dark >/dev/null
plasma-apply-desktoptheme T1550 >/dev/null
plasma-apply-wallpaperimage "$share/wallpapers/T1550.jpg" >/dev/null
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "file://$share/wallpapers/T1550.jpg"
kwriteconfig6 --notify --file kdeglobals --group KDE --key AutomaticLookAndFeel false
kwriteconfig6 --notify --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
kwriteconfig6 --notify --file kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__T1550
for tool in /usr/lib/plasma-changeicons /usr/lib/*/libexec/plasma-changeicons /usr/libexec/plasma-changeicons; do
    [[ -x $tool ]] && { "$tool" Tela-dark >/dev/null 2>&1 || true; break; }
done
kwriteconfig6 --notify --file kdeglobals --group Icons --key Theme Tela-dark
busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1 || true

echo "Start menu and taskbar..."
if kpackagetool6 -t Plasma/Applet -s org.t1550.launcher >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Applet -u "$here/launcher" >/dev/null
else
    kpackagetool6 -t Plasma/Applet -i "$here/launcher" >/dev/null
fi
pins='"preferred://filemanager", "preferred://browser"'
for app in app.organicmaps.desktop t1550-camera-app; do
    for dir in "$share" "$share/flatpak/exports/share" /var/lib/flatpak/exports/share /usr/local/share /usr/share; do
        [[ -e $dir/applications/$app.desktop ]] && { pins+=", \"applications:$app.desktop\""; break; }
    done
done
panel=$(<"$here/panel.js")
busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "${panel/LAUNCHERS)/[$pins])}" >/dev/null ||
    echo "NOTE: The taskbar was not changed because the Plasma desktop is not running. Log in and run this again." >&2
echo "Done. Log out and back in to finish."
