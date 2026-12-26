#!/usr/bin/env bash
# KDE Plasma tablet setup for the MobileDemand T1550 on CachyOS (Plasma 6.8 or later).
# Run as your normal user, not with sudo. It asks for your password when it needs it.
#
#   bash tablet-setup.sh               apply the tablet settings
#   bash tablet-setup.sh screen-test   test turning the screen off, then allow it
#   bash tablet-setup.sh check         show what is set and what was detected
#   bash tablet-setup.sh undo          put every setting back
set -euo pipefail

STATE=${XDG_STATE_HOME:-$HOME/.local/state}/t1550-tablet
SAVED=$STATE/previous-settings
KEYBOARD=/usr/share/applications/org.kde.plasma.keyboard.desktop
HWDB=/etc/udev/hwdb.d/61-sensor-t1550.hwdb
IIO=${IIO:-/sys/bus/iio/devices}
DRM=${DRM:-/sys/class/drm}
UNSET=__not_set__

say()  { printf '%s\n' "$*"; }
warn() { printf 'NOTE: %s\n' "$*" >&2; }
die()  { printf 'STOPPED: %s\n' "$*" >&2; exit 1; }

# --- Settings, with the old value saved the first time each one is touched ---

group_args() { # "A/B" -> --group A --group B
    local part parts
    IFS=/ read -ra parts <<<"$1"
    GROUPS_=()
    for part in "${parts[@]}"; do GROUPS_+=(--group "$part"); done
}
get() { group_args "$2"; kreadconfig6 --file "$1" "${GROUPS_[@]}" --key "$3" --default "$UNSET"; }
put() {
    group_args "$2"
    if [[ $4 == "$UNSET" ]]; then
        kwriteconfig6 --notify --file "$1" "${GROUPS_[@]}" --key "$3" --delete ''
    else
        kwriteconfig6 --notify --file "$1" "${GROUPS_[@]}" --key "$3" -- "$4"
    fi
}
set_() { # file group key value
    if ! grep -qsF -- "$1|$2|$3|" "$SAVED"; then
        printf '%s|%s|%s|%s\n' "$1" "$2" "$3" "$(get "$1" "$2" "$3")" >>"$SAVED"
    fi
    put "$@"
}

power_all() { # key value, for each power profile
    local p
    for p in AC Battery LowBattery; do set_ powerdevilrc "$p/$1" "$2" "$3"; done
}

# In touch mode Plasma can make the power button blank the screen, whatever System
# Settings says, because the button is held by one of two shortcuts. Pick one.
power_button() { # menu | screen
    local key=16777399 give take # Qt::Key_PowerOff
    if [[ $1 == menu ]]; then give=PowerOff take='Turn Off Screen'
    else give='Turn Off Screen' take=PowerOff; fi
    if ! { shortcut "$take" 0 && shortcut "$give" "$key"; }; then
        warn "Could not set the power button. Run this from inside the Plasma desktop."
    fi
}
shortcut() {
    busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel \
        setForeignShortcut asai 4 org_kde_powerdevil "$1" 'Power Management' "$1" 1 "$2" >/dev/null
}

reload() {
    busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure &>/dev/null || true
    local m
    for m in reparseConfiguration refreshStatus; do
        busctl --user call org.kde.Solid.PowerManagement /org/kde/Solid/PowerManagement \
            org.kde.Solid.PowerManagement "$m" &>/dev/null || true
    done
}

internal_screen() {
    local d
    for d in "$DRM"/card*-{DSI,eDP}-*; do
        [[ $(cat "$d/status" 2>/dev/null) == connected ]] && { d=${d##*/}; say "${d#*-}"; return; }
    done
}

panel_script() {
    busctl --user --json=short call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell \
        evaluateScript s "$1" 2>/dev/null
}

# --- Commands ---

setup() {
    say "1/5 Installing the on-screen keyboard and rotation sensor service"
    sudo pacman -S --needed --noconfirm plasma-keyboard iio-sensor-proxy ||
        die "Install failed. Run 'sudo pacman -Syu', restart, then run this again."
    [[ -f $KEYBOARD ]] || die "The keyboard was installed but $KEYBOARD is missing."

    say "2/5 Touch mode, keyboard and gestures"
    set_ kwinrc Input TabletMode on
    set_ kwinrc Wayland InputMethod "$KEYBOARD"
    set_ kwinrc Wayland VirtualKeyboardMode 1          # pops up for touch, not for a mouse
    set_ kwinrc Effect-overview TouchBorderActivate 6  # swipe in from the left edge
    set_ kwinrc TouchEdges Right ApplicationLauncher   # swipe in from the right edge
    set_ kdeglobals KDE SingleClick true

    local screen
    screen=$(cat "$DRM"/card*-{DSI,eDP}-*/status 2>/dev/null | grep -c '^connected' || true)
    if [[ $screen -gt 0 ]]; then
        kscreen-doctor "output.$(internal_screen).autoRotatePolicy.always" >/dev/null 2>&1 ||
            warn "Auto-rotate was not turned on. Use the button in the swipe-down menu."
    fi

    say "3/5 Lighter graphics for the Atom processor"
    set_ kwinrc Plugins blurEnabled false

    say "4/5 Power: no automatic sleep or screen-off until they are tested"
    power_all SuspendAndShutdown AutoSuspendAction 0
    power_all SuspendAndShutdown PowerButtonAction 16  # power menu
    power_all Display TurnOffDisplayWhenIdle false
    set_ powerdevilrc BatteryManagement BatteryCriticalAction 8  # shut down, not sleep
    power_button menu
    set_ kscreenlockerrc Daemon Timeout 15             # minutes until it locks

    say "5/5 Larger taskbar"
    if [[ ! -f $STATE/panel-heights ]]; then
        panel_script 'panels().forEach(p => print(p.id + ":" + p.height + " "))' |
            grep -oE '[0-9]+:[0-9]+' >"$STATE/panel-heights" || rm -f "$STATE/panel-heights"
    fi
    panel_script 'panels().forEach(p => { if (p.height < 52) p.height = 52 })' >/dev/null ||
        warn "The taskbar was not changed because the Plasma desktop is not running."

    reload
    say ""
    say "Done. Restart the tablet, then run:  bash $0 screen-test"
}

screen_test() {
    say "The screen will go black for 8 seconds, then come back by itself."
    say "Save your work first. If it stays black, tap the screen or press the power button once."
    read -rp "Press Enter to start. " _
    kscreen-doctor --dpms off
    sleep 8
    kscreen-doctor --dpms on
    local ok=
    read -t 60 -rp "Did the screen come back by itself? Type y or n: " ok || true
    if [[ $ok != [yY]* ]]; then
        say ""
        say "Nothing changed. The power button still opens the menu and the screen stays on."
        return
    fi
    power_all Display TurnOffDisplayWhenIdle true
    set_ powerdevilrc AC/Display TurnOffDisplayIdleTimeoutSec 600
    power_button screen
    reload
    say "The power button now turns the screen off and on, and it turns off when idle."
    say "Hold the button for the power menu."
}

accel_dir() {
    local d
    for d in "$IIO"/iio:device*; do
        [[ -e $d/in_accel_x_raw && -e $d/in_accel_y_raw ]] && { realpath "$d"; return; }
    done
    return 1
}
reading() { # average raw x and y
    local x=0 y=0 _
    for _ in 1 2 3 4 5; do
        x=$((x + $(<"$1/in_accel_x_raw"))); y=$((y + $(<"$1/in_accel_y_raw"))); sleep 0.1
    done
    say "$((x / 5)) $((y / 5))"
}
check() {
    say "Plasma: $(plasmashell --version 2>/dev/null || say unknown)"
    pacman -Q plasma-keyboard iio-sensor-proxy 2>&1 || true
    say "Login screen: $(basename "$(readlink -f /etc/systemd/system/display-manager.service)")"
    say "Session: ${XDG_SESSION_TYPE:-unknown}"
    say "Touch mode: $(get kwinrc Input TabletMode)"
    say "Keyboard: $(get kwinrc Wayland InputMethod)"
    local f dev
    for f in "$DRM"/card*-*/modes; do [[ -s $f ]] && say "Screen: $(basename "$(dirname "$f")") $(head -n1 "$f")"; done
    if dev=$(accel_dir); then
        say "Rotation sensor: $(cat "$dev/name") $(cat "$(dirname "$dev")/modalias")"
        say "  reading: $(reading "$dev" 2>/dev/null || say busy)"
        cat "$dev"/{in_,in_accel_,}mount_matrix 2>/dev/null | sed 's/^/  built-in position: /' || true
    else
        say "Rotation sensor: none found"
    fi
    if [[ -f $HWDB ]]; then cat "$HWDB"; fi
    say "Input devices:"
    grep -E '^N:' /proc/bus/input/devices | sed 's/^N: Name=/  /' || true
    if [[ -r /sys/power/mem_sleep ]]; then say "Sleep modes: $(</sys/power/mem_sleep)"; fi
}

undo() {
    [[ -f $SAVED ]] || die "There is nothing to undo."
    local file group key value
    while IFS='|' read -r file group key value; do put "$file" "$group" "$key" "$value"; done <"$SAVED"
    if [[ -f $STATE/panel-heights ]]; then
        while IFS=: read -r key value; do
            panel_script "const p = panelById($key); if (p) p.height = $value" >/dev/null || true
        done <"$STATE/panel-heights"
    fi
    reload
    rm -r "$STATE"
    say "Settings are back to how they were. The power button keeps its current action."
    say "The on-screen keyboard is still installed. Restart the tablet to finish."
}

[[ $EUID -ne 0 ]] || die "Run this as your normal user, without sudo."
command -v kwriteconfig6 >/dev/null || die "KDE Plasma 6 was not found."
mkdir -p "$STATE"
case ${1:-setup} in
    setup) setup ;;
    screen-test) screen_test ;;
    check) check ;;
    undo) undo ;;
    *) die "Unknown command '$1'. Use setup, screen-test, check or undo." ;;
esac
