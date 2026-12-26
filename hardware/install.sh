#!/usr/bin/env bash
# Hardware setup for the T1550: built-in Wi-Fi and Bluetooth, freeze guard, rotation,
# barcode scanner access and GPS.  Run with sudo. Safe to run again.
#   sudo bash hardware/install.sh [wifi|bluetooth|freeze|rotation|scanner|gps]...   default: all
set -euo pipefail
here=$(dirname "$(realpath "$0")")
[[ $EUID -eq 0 ]] || { echo "Run this with sudo." >&2; exit 1; }
FW=${FW:-/usr/lib/firmware}
WIFI_SHA=b87e0dc904dbc660a1c467bf0e3ca1cf8babe7e9ec0559041758808646e4f3e3
WIFI_URL=https://gitlab.com/kernel-firmware/linux-firmware/-/raw/6569e83cfaab540272bc7ae4a28957a00e9f8d1a/brcm/brcmfmac43455-sdio.acepc-t8.txt
BT_SHA=977763e0e9efe9555fa009c2a2027ba46ad9fec749de01f0c677d2e2157eb90f
BT_URL=https://raw.githubusercontent.com/LibreELEC/brcmfmac_sdio-firmware/cd0502653db3739843b0a41a560b66dcf245567b/BCM4345C0.hcd
notes=()

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
matches() { [[ $(sha256sum <"$1" | cut -d' ' -f1) == "$2" ]]; }

wifi() {
    # Board settings for the Broadcom 43455, from a device with the same processor. They come
    # with CachyOS's own firmware package, so this usually works with no internet.
    local shipped=$FW/brcm/brcmfmac43455-sdio.acepc-t8.txt found=
    if [[ -e $shipped.zst ]]; then zstd -dqc "$shipped.zst" >"$tmp/wifi.txt"
    elif [[ -e $shipped.xz ]]; then xz -dc "$shipped.xz" >"$tmp/wifi.txt"
    elif [[ -e $shipped ]]; then cp "$shipped" "$tmp/wifi.txt"; fi
    [[ -s $tmp/wifi.txt ]] && matches "$tmp/wifi.txt" $WIFI_SHA && found=1
    if [[ -z $found ]]; then
        curl -fsSL --retry 3 -o "$tmp/wifi.txt" $WIFI_URL && matches "$tmp/wifi.txt" $WIFI_SHA ||
            { notes+=("Built-in Wi-Fi: could not get the settings file. Connect a network cable or USB Wi-Fi and run this again."); return; }
    fi
    install -Dm644 "$tmp/wifi.txt" "$FW/updates/brcm/brcmfmac43455-sdio.txt"
    # Without this the adapter picks a new random hardware address at every start. "stable" gives
    # each tablet its own fixed address per network; nothing is copied from another tablet.
    install -Dm644 /dev/stdin /etc/NetworkManager/conf.d/90-t1550-wifi.conf <<'EOF'
[connection-t1550-wifi]
match-device=driver:brcmfmac
wifi.cloned-mac-address=stable
wifi.powersave=2

[device-t1550-wifi]
match-device=driver:brcmfmac
wifi.scan-rand-mac-address=no
EOF
    echo "Built-in Wi-Fi: ready after a restart"
}

bluetooth() {
    if curl -fsSL --retry 3 -o "$tmp/bt.hcd" $BT_URL && matches "$tmp/bt.hcd" $BT_SHA; then
        install -Dm644 "$tmp/bt.hcd" "$FW/updates/brcm/BCM4345C0.hcd"
        systemctl enable bluetooth.service 2>/dev/null || true
        echo "Bluetooth: ready after a restart"
    else
        notes+=("Bluetooth: the download failed. Run this again once the tablet is online.")
    fi
}

freeze() {
    local file=${LIMINE:-/etc/default/limine}
    if [[ ! -f $file ]]; then
        notes+=("Freeze guard: this is not a Limine install, so add intel_idle.max_cstate=1 to your boot options by hand.")
    elif ! grep -q 'intel_idle.max_cstate=1' "$file"; then
        cp "$file" "$file.before-t1550"
        sed -i '/^KERNEL_CMDLINE\[default\]/ s/"[[:space:]]*$/ intel_idle.max_cstate=1"/' "$file"
        if grep -q '^KERNEL_CMDLINE\[default\].*intel_idle.max_cstate=1"' "$file"; then
            ${LIMINE_UPDATE:-limine-mkinitcpio}
        else
            cp "$file.before-t1550" "$file"
            notes+=("Freeze guard: $file has an unexpected layout. Add intel_idle.max_cstate=1 to KERNEL_CMDLINE by hand, then run limine-mkinitcpio.")
        fi
    fi
    echo 'kernel.sysrq = 1' >/etc/sysctl.d/99-t1550-sysrq.conf
    # Keep logs across restarts, so a freeze leaves evidence.
    install -Dm644 /dev/stdin /etc/systemd/journald.conf.d/90-t1550.conf <<'EOF'
[Journal]
Storage=persistent
SystemMaxUse=200M
EOF
    echo "Freeze guard: on after a restart"
}

rotation() {
    local dev modalias label rules=${HWDB:-/etc/udev/hwdb.d/61-sensor-t1550.hwdb}
    for dev in "${IIO:-/sys/bus/iio/devices}"/iio:device*; do
        [[ -e $dev/in_accel_x_raw ]] || continue
        dev=$(realpath "$dev")
        modalias=$(<"$(dirname "$dev")/modalias")
        label=$(cat "$dev/label" 2>/dev/null || true)
        # Flips landscape and leaves portrait alone. Confirmed on the first tablet.
        printf 'sensor:%smodalias:%s:dmi:*\n ACCEL_MOUNT_MATRIX=-1, 0, 0; 0, 1, 0; 0, 0, 1\n' \
            "${label:+$label:}" "$modalias" >"$rules"
        systemd-hwdb update
        udevadm trigger --settle "$dev" || true
        systemctl try-restart iio-sensor-proxy.service 2>/dev/null || true
        echo "Rotation: corrected"
        return
    done
    notes+=("Rotation: no motion sensor was found.")
}

scanner() {
    install -Dm644 "$here/71-t1550.rules" /etc/udev/rules.d/71-t1550.rules
    install -Dm755 "$here/t1550-scan" /usr/local/bin/t1550-scan
    echo uinput >/etc/modules-load.d/t1550-uinput.conf
    modprobe uinput || true
    udevadm control --reload && udevadm trigger --settle --subsystem-match=tty --subsystem-match=misc || true
    echo "Barcode scanner: ready"
}

gps() {
    pacman -S --needed --noconfirm geoclue socat
    install -Dm644 "$here/71-t1550.rules" /etc/udev/rules.d/71-t1550.rules
    install -Dm644 "$here/t1550-gps.service" /etc/systemd/system/t1550-gps.service
    install -Dm644 "$here/90-t1550-geoclue.conf" /etc/geoclue/conf.d/90-t1550.conf
    udevadm control --reload && udevadm trigger --settle --subsystem-match=tty || true
    systemctl daemon-reload
    systemctl enable --now t1550-gps.service || notes+=("GPS: the receiver service did not start. Check: systemctl status t1550-gps")
    systemctl try-restart geoclue.service || true
    echo "GPS: ready"
}

for part in "${@:-all}"; do
    case $part in
        all) wifi; bluetooth; freeze; rotation; scanner; gps ;;
        wifi|bluetooth|freeze|rotation|scanner|gps) "$part" ;;
        *) echo "Unknown part: $part" >&2; exit 1 ;;
    esac
done
for n in "${notes[@]}"; do echo "NOTE: $n"; done
