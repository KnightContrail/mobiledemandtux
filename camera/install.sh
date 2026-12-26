#!/usr/bin/env bash
# Installs the T1550 cameras: drivers, on/off switch, Camera app and automatic rebuild.
#   sudo bash camera/install.sh
#   sudo bash camera/install.sh --remove
set -euo pipefail
here=$(dirname "$(realpath "$0")")
lib=/usr/local/lib/t1550-camera
[[ $EUID -eq 0 ]] || { echo "Run this with sudo." >&2; exit 1; }

if [[ ${1:-} == --remove ]]; then
    systemctl disable --now t1550-camera.service t1550-camera-rebuild.service 2>/dev/null || true
    bash "$here/build.sh" --remove
    rm -rf "$lib" /etc/t1550-camera.conf /etc/modprobe.d/t1550-camera.conf /etc/sudoers.d/t1550-camera \
        /etc/pacman.d/hooks/90-t1550-camera.hook /etc/systemd/system/t1550-camera{,-rebuild}.service \
        /usr/local/bin/t1550-camera{,-app} /usr/local/share/t1550/camera.qml \
        /usr/local/share/applications/t1550-camera-app.desktop
    systemctl daemon-reload
    echo "Camera support removed."
    exit
fi

kernels=()
for dir in /usr/lib/modules/*/; do
    [[ -e $dir/pkgbase ]] && kernels+=("$(<"$dir/pkgbase")-headers")
done
pacman -S --needed --noconfirm base-devel clang llvm lld python-numpy pyside6 qt6-multimedia \
    v4l-utils ffmpeg "${kernels[@]}"

install -Dm755 -t "$lib" "$here/build.sh" "$here/runtime/camd"
install -Dm644 -t "$lib/patches" "$here"/patches/*.patch
install -Dm755 -t /usr/local/bin "$here/runtime/t1550-camera" "$here/app/t1550-camera-app"
install -Dm644 -t /usr/local/share/t1550 "$here/app/camera.qml"
install -Dm644 -t /usr/local/share/applications "$here/app/t1550-camera-app.desktop"
install -Dm644 -t /etc/systemd/system "$here"/runtime/t1550-camera{,-rebuild}.service
install -Dm644 "$here/runtime/t1550-camera-modprobe.conf" /etc/modprobe.d/t1550-camera.conf
install -Dm644 -t /etc/pacman.d/hooks "$here/runtime/90-t1550-camera.hook"
[[ -e /etc/t1550-camera.conf ]] || install -m644 "$here/runtime/t1550-camera.conf" /etc/t1550-camera.conf

# Lets the desktop user switch the camera, and nothing else, without a password.
rule=$(mktemp)
printf '%%wheel ALL=(root) NOPASSWD: %s\n' "$(printf '/usr/local/bin/t1550-camera %s, ' on off front back restart 'colour-set [01] [01]' | sed 's/, $//')" >"$rule"
visudo -cqf "$rule"
install -m440 "$rule" /etc/sudoers.d/t1550-camera
rm "$rule"

systemctl daemon-reload
systemctl enable t1550-camera-rebuild.service
echo "Building the camera drivers. This takes about 5 to 10 minutes on the tablet."
/usr/local/bin/t1550-camera rebuild
echo "Cameras installed. They are off until you open the Camera app and turn them on."
