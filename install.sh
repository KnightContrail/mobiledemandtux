#!/usr/bin/env bash
# Sets up a fresh CachyOS KDE install on a MobileDemand xTablet T1550.
# Run as your normal user in Konsole on the tablet, not over SSH and not with sudo.
#
#   bash install.sh wifi       built-in Wi-Fi only. Works with no internet. Then restart.
#   bash install.sh            hardware, desktop and apps. Then restart.
#   bash install.sh cameras    front and back cameras (experimental). Run it last.
#   bash install.sh remote     optional: SSH and Remote Desktop
#   bash install.sh check      show what is working
set -euo pipefail
here=$(dirname "$(realpath "$0")")
[[ $EUID -ne 0 ]] || { echo "Run this without sudo. It asks for your password when it needs it." >&2; exit 1; }

is_t1550() { # the Wi-Fi chip, scanner and GPS together identify this model
    grep -qs 'SDIO_ID=02D0:A9BF' /sys/bus/sdio/devices/*/uevent || return 1
    grep -qsx 0e4a /sys/bus/usb/devices/*/idProduct || grep -qsx 01a7 /sys/bus/usb/devices/*/idProduct
}
guard() {
    is_t1550 && return
    echo "This does not look like a T1550: its Wi-Fi chip or its scanner and GPS were not found."
    read -rp "Type yes to carry on anyway: " answer
    [[ $answer == yes ]]
}
online() { curl -fsI -m 10 https://github.com >/dev/null || { echo "The tablet is offline. Connect to the internet, then run this again." >&2; exit 1; }; }

check() {
    line() { printf '%-18s %s\n' "$1" "$2"; }
    line "Freeze guard" "$(grep -q intel_idle.max_cstate=1 /proc/cmdline && echo on || echo OFF)"
    line "Built-in Wi-Fi" "$(for i in /sys/class/net/*; do [[ $(readlink "$i/device/driver" 2>/dev/null) == */brcmfmac ]] && nmcli -g GENERAL.STATE device show "${i##*/}"; done | head -n1 | grep . || echo 'not found')"
    line "Bluetooth" "$(bluetoothctl show 2>/dev/null | grep -q Controller && echo found || echo 'not found')"
    line "GPS" "$(systemctl is-active t1550-gps.service || true)"
    line "Scanner" "$([[ -w /dev/t1550-scanner ]] && echo ready || echo 'not ready')"
    line "Firewall" "$(systemctl is-active ufw.service || true)"
    line "Cameras" "$(t1550-camera status 2>/dev/null || echo 'not installed')"
    for unit in panel speaker dock-beep; do line "$unit" "$(systemctl --user is-active "t1550-$unit.service" || true)"; done
    line "Camera parts" "$(for d in /sys/bus/acpi/devices/{OVTI,INT33BE,GCTI,XXOV,SONY}*; do [[ $(cat "$d/status" 2>/dev/null) == 15 ]] && printf '%s ' "${d##*/}"; done | grep . || echo 'none listed')"
}

case ${1:-all} in
    wifi) guard; sudo bash "$here/hardware/install.sh" wifi; echo "Restart now, join your Wi-Fi, then run: bash install.sh" ;;
    all)
        guard; online
        sudo pacman -Syu --noconfirm
        sudo bash "$here/hardware/install.sh"
        bash "$here/desktop/apps.sh" || echo "NOTE: An app did not install. Try again later with: bash desktop/apps.sh" >&2
        bash "$here/desktop/install.sh"
        sudo systemctl enable --now ufw.service
        sudo ufw default deny incoming
        sudo ufw --force enable
        echo; echo "Finished. Restart the tablet, then follow the checks in README.md." ;;
    cameras) guard; online; sudo bash "$here/camera/install.sh"; bash "$here/desktop/theme.sh" ;;
    remote)
        online
        sudo pacman -S --needed --noconfirm openssh krdp
        sudo systemctl enable --now sshd.service
        sudo ufw limit 22/tcp
        sudo ufw allow 3389/tcp
        echo "SSH is on. For Remote Desktop, open System Settings, search for Remote Desktop and turn it on."
        echo "Use a strong tablet password: it now opens SSH too." ;;
    check) check ;;
    *) sed -n '2,10s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
