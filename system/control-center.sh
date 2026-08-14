#!/usr/bin/env bash
# control-center.sh — the Util workspace (3), built on Rofi.
#
#   control-center.sh              open the menu
#   control-center.sh --list NAME  print one menu's lines and exit (for testing)
#
# Why Rofi rather than QML widgets: every control here is a list you pick from,
# which is exactly what Rofi is, and it is already arrow-key driven and themed
# for the TV. Building sliders and pickers in QML would be a lot of surface area
# for something the launcher already does — and the QML widget stubs
# (LiquidSlider, AudioOutputSelector) have sat at 5 lines each since T-016.
#
# Every menu's contents come from a menu_* function that only prints lines, so
# they can be exercised with --list without opening a window. That matters here:
# rofi cannot be driven from an agent session (no wtype/ydotool), so the data
# gathering is the part that gets tested.
#
# PATH/LD_LIBRARY_PATH: rofi is a user-local build in ~/.local/bin against libs
# in ~/.local/lib, and this is spawned with the compositor's environment, which
# has neither. Same reason app-launcher.sh does it.

export LD_LIBRARY_PATH="$HOME/.local/lib:${LD_LIBRARY_PATH}"
export PATH="$HOME/.local/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME="$SCRIPT_DIR/rofi-dune.rasi"
SINK="@DEFAULT_AUDIO_SINK@"

# ---------------------------------------------------------------- helpers ----

pick() {
    # pick <prompt>  — reads menu lines on stdin, prints the chosen line.
    rofi -dmenu -i -theme "$THEME" -p "$1" 2>/dev/null
}

ask_secret() {
    rofi -dmenu -password -theme "$THEME" -p "$1" 2>/dev/null
}

notify() {
    # No notification daemon is assumed. Rofi itself is the feedback channel:
    # a one-line message shown over the next menu.
    MESSAGE="$1"
}
MESSAGE=""

hypr_bool() {
    hyprctl getoption "$1" -j 2>/dev/null | python3 -c "
import json,sys
try: print('on' if json.load(sys.stdin).get('bool') else 'off')
except Exception: print('?')"
}

sink_label() {
    # Human-readable name for a sink id, e.g. "Built-in Audio Digital Stereo
    # (HDMI)" instead of "alsa_output.pci-0000_00_1f.3.hdmi-stereo".
    [ -z "$1" ] && { echo "none"; return; }
    pactl list sinks 2>/dev/null | awk -v want="$1" '
        /^\tName: /        { name=$2 }
        /^\tDescription: / { $1=""; desc=substr($0,2)
                             if (name==want) { print desc; exit } }'
}

vol_pct() {
    wpctl get-volume "$SINK" 2>/dev/null | awk '{printf "%d", $2*100}'
}

vol_muted() {
    wpctl get-volume "$SINK" 2>/dev/null | grep -q MUTED && echo yes || echo no
}

# ------------------------------------------------------------------ menus ----

menu_main() {
    local vol muted vpn net
    vol="$(vol_pct)%"
    [ "$(vol_muted)" = yes ] && vol="muted"
    vpn="$(nordvpn status 2>/dev/null | awk -F': ' '/^Status/{print $2; exit}')"
    [ -z "$vpn" ] && vpn="unknown"
    net="$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null \
           | awk -F: '$2 ~ /wireless|ethernet/ {print $1; exit}')"
    [ -z "$net" ] && net="offline"

    echo "Volume  ·  $vol"
    echo "Audio Output  ·  $(sink_label "$(pactl get-default-sink 2>/dev/null)")"
    echo "Display  ·  $(hyprctl monitors -j 2>/dev/null | python3 -c "
import json,sys
try:
    m=json.load(sys.stdin)[0]
    print(f\"{m['width']}x{m['height']}@{round(m['refreshRate'])}\")
except Exception: print('?')")"
    echo "Network  ·  $net"
    echo "Bluetooth  ·  $(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')"
    echo "VPN  ·  $vpn"
    echo "Hyprland"
    echo "Power"
}

menu_volume() {
    local v; v="$(vol_pct)"
    echo "Current: ${v}%  ($([ "$(vol_muted)" = yes ] && echo muted || echo unmuted))"
    echo "Volume up   +5"
    echo "Volume down -5"
    echo "Toggle mute"
    echo "Set 25%"
    echo "Set 50%"
    echo "Set 75%"
    echo "Set 100%"
    echo "< Back"
}

menu_audio() {
    local default; default="$(pactl get-default-sink 2>/dev/null)"
    pactl list short sinks 2>/dev/null | while IFS=$'\t' read -r _ name _ _ _; do
        if [ "$name" = "$default" ]; then
            echo "● $(sink_label "$name")  [$name]"
        else
            echo "  $(sink_label "$name")  [$name]"
        fi
    done
    echo "< Back"
}

menu_display() {
    # DELIBERATELY NOT a dump of availableModes. The kernel synthesises extra
    # modes from the EDID's frequency-range descriptor and lists combinations
    # the link physically cannot carry — this display advertises 4096x2160@60
    # over a cable that could not do 3840x2160@60 for days. Offering those as
    # menu items on a TV means a black screen and no way back.
    #
    # So: a short whitelist of sane 16:9 modes, and only the ones this monitor
    # actually advertises. "Preferred" is always there as the way home.
    hyprctl monitors -j 2>/dev/null | python3 -c "
import json,sys
WHITELIST = ['3840x2160@60', '2560x1440@60', '1920x1080@60']
try: mons=json.load(sys.stdin)
except Exception: mons=[]
for m in mons:
    print(f\"Current: {m['name']}  {m['width']}x{m['height']}@{round(m['refreshRate'])}Hz  scale {m['scale']}\")
    avail = m.get('availableModes', [])
    def rate(mode):
        try: return float(mode.split('@')[1].rstrip('Hz'))
        except Exception: return 0.0
    for want in WHITELIST:
        w, hz = want.split('@')
        # Match the refresh with a tolerance: a nominal 60Hz mode is reported as
        # 59.95 or 59.94, so a string prefix test silently drops the very mode
        # the display is currently running.
        match = next((a for a in avail
                      if a.startswith(w + '@') and abs(rate(a) - float(hz)) < 1.0), None)
        if match:
            print(f\"Set {m['name']}  {match}\")
    print(f\"Set {m['name']}  preferred\")
"
    echo "< Back"
}

menu_network() {
    local wifi; wifi="$(nmcli radio wifi 2>/dev/null)"
    echo "Wi-Fi radio: ${wifi:-unknown}  (select to toggle)"
    # Dedupe by SSID: a dual-band router shows up once per band, and picking
    # the weaker entry of the same network is never what anyone means.
    nmcli -t -f ACTIVE,SSID,SIGNAL device wifi list 2>/dev/null \
        | awk -F: 'NF>=3 && $2 != "" {
              if (!($2 in best) || $3+0 > best[$2]) { best[$2]=$3+0 }
              if ($1=="yes") { active[$2]=1 }
          }
          END { for (s in best) printf "%s%s  (%d%%)\n", (s in active ? "● " : "  "), s, best[s] }' \
        | sort -t'(' -k2 -rn | head -12
    echo "< Back"
}

menu_bluetooth() {
    local powered; powered="$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')"
    echo "Power: ${powered:-unknown}  (select to toggle)"
    echo "Scan for devices (8s)"
    bluetoothctl devices 2>/dev/null | while read -r _ mac name; do
        if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
            echo "● $name  [$mac]"
        else
            echo "  $name  [$mac]"
        fi
    done
    echo "< Back"
}

menu_vpn() {
    nordvpn status 2>/dev/null | sed 's/^/  /' | head -8
    echo "Connect United_Kingdom"
    echo "Reconnect (new UK server)"
    echo "Disconnect"
    echo "Kill switch on"
    echo "Kill switch off"
    echo "< Back"
}

menu_hyprland() {
    echo "Animations: $(hypr_bool animations:enabled)  (select to toggle)"
    echo "Blur: $(hypr_bool decoration:blur:enabled)  (select to toggle)"
    echo "Gaps in: $(hyprctl getoption general:gaps_in -j 2>/dev/null | python3 -c "
import json,sys
# gaps_in is a CSS-gap type: it comes back as 'css' (\"0 0 0 0\"), not 'int'.
try:
    d=json.load(sys.stdin)
    print(d.get('css') if d.get('css') is not None else d.get('int', '?'))
except Exception: print('?')")"
    echo "Rounding: $(hyprctl getoption decoration:rounding -j 2>/dev/null | python3 -c "
import json,sys
try: print(json.load(sys.stdin).get('int'))
except Exception: print('?')")"
    echo "Reload Hyprland config"
    echo "Reload shell (restart quickshell)"
    echo "Show config errors"
    echo "< Back"
}

menu_power() {
    echo "Reboot"
    echo "Shut down"
    echo "Log out (exit Hyprland)"
    echo "< Back"
}

# ---------------------------------------------------------------- actions ----

do_volume() {
    case "$1" in
        "Volume up"*)    wpctl set-volume -l 1.5 "$SINK" 5%+ ;;
        "Volume down"*)  wpctl set-volume "$SINK" 5%- ;;
        "Toggle mute")   wpctl set-mute "$SINK" toggle ;;
        "Set "*)         wpctl set-volume "$SINK" "$(echo "$1" | tr -dc '0-9')%" ;;
    esac
}

do_audio() {
    local name
    name="$(echo "$1" | sed 's/.*\[\(.*\)\]/\1/')"
    [ -z "$name" ] && return
    pactl set-default-sink "$name" 2>/dev/null || return
    # Move anything already playing, otherwise the change only applies to the
    # next stream to start and looks like it did nothing.
    pactl list short sink-inputs 2>/dev/null | awk '{print $1}' | while read -r id; do
        pactl move-sink-input "$id" "$name" 2>/dev/null || true
    done
    notify "Audio output: $name"
}

do_display() {
    # "Set DP-1  2560x1440@59.95Hz"
    local mon mode
    mon="$(echo "$1" | awk '{print $2}')"
    mode="$(echo "$1" | awk '{print $3}')"
    [ -z "$mon" ] || [ -z "$mode" ] && return
    hyprctl keyword monitor "$mon,$mode,auto,auto" >/dev/null 2>&1
    notify "Display: $mon $mode"
}

do_network() {
    case "$1" in
        "Wi-Fi radio:"*)
            if [ "$(nmcli radio wifi)" = "enabled" ]; then nmcli radio wifi off
            else nmcli radio wifi on; fi
            notify "Wi-Fi radio: $(nmcli radio wifi)"
            ;;
        *)
            local ssid pass
            ssid="$(echo "$1" | sed 's/^[● ]*//;s/  ([0-9]*%)$//')"
            [ -z "$ssid" ] && return
            if nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$ssid"; then
                nmcli connection up id "$ssid" >/dev/null 2>&1
            else
                pass="$(ask_secret "Password for $ssid")"
                [ -z "$pass" ] && return
                nmcli device wifi connect "$ssid" password "$pass" >/dev/null 2>&1
            fi
            notify "Network: $ssid — $(nmcli -t -f NAME connection show --active | head -1)"
            ;;
    esac
}

do_bluetooth() {
    case "$1" in
        "Power:"*)
            if [ "$(bluetoothctl show | awk '/Powered:/{print $2; exit}')" = "yes" ]; then
                bluetoothctl power off >/dev/null 2>&1
            else
                bluetoothctl power on >/dev/null 2>&1
            fi
            notify "Bluetooth power: $(bluetoothctl show | awk '/Powered:/{print $2; exit}')"
            ;;
        "Scan for devices"*)
            bluetoothctl --timeout 8 scan on >/dev/null 2>&1
            notify "Scan finished"
            ;;
        *"["*"]")
            local mac; mac="$(echo "$1" | sed 's/.*\[\(.*\)\]/\1/')"
            if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
                bluetoothctl disconnect "$mac" >/dev/null 2>&1
                notify "Disconnected $mac"
            else
                # pair is a no-op for an already-paired device, and trust makes
                # it reconnect on its own next time.
                bluetoothctl pair "$mac" >/dev/null 2>&1
                bluetoothctl trust "$mac" >/dev/null 2>&1
                bluetoothctl connect "$mac" >/dev/null 2>&1
                notify "Connected $mac"
            fi
            ;;
    esac
}

do_vpn() {
    case "$1" in
        "Connect United_Kingdom")
            # United_Kingdom, NOT "uk" — the CLI accepts "uk" without erroring
            # and then does not target the UK at all.
            nordvpn connect United_Kingdom >/dev/null 2>&1 ;;
        "Reconnect"*)
            nordvpn disconnect >/dev/null 2>&1
            nordvpn connect United_Kingdom >/dev/null 2>&1 ;;
        "Disconnect")     nordvpn disconnect >/dev/null 2>&1 ;;
        "Kill switch on")  nordvpn set killswitch on >/dev/null 2>&1 ;;
        "Kill switch off") nordvpn set killswitch off >/dev/null 2>&1 ;;
        *) return ;;
    esac
    notify "VPN: $(nordvpn status 2>/dev/null | awk -F': ' '/^Status/{print $2; exit}')"
}

do_hyprland() {
    case "$1" in
        "Animations:"*)
            [ "$(hypr_bool animations:enabled)" = on ] \
                && hyprctl keyword animations:enabled false >/dev/null \
                || hyprctl keyword animations:enabled true >/dev/null
            notify "Animations: $(hypr_bool animations:enabled)" ;;
        "Blur:"*)
            [ "$(hypr_bool decoration:blur:enabled)" = on ] \
                && hyprctl keyword decoration:blur:enabled false >/dev/null \
                || hyprctl keyword decoration:blur:enabled true >/dev/null
            notify "Blur: $(hypr_bool decoration:blur:enabled)" ;;
        "Gaps in:"*)
            local g; g="$(printf '%s\n' 0 4 8 12 20 | pick 'Gaps in')"
            [ -n "$g" ] && hyprctl keyword general:gaps_in "$g" >/dev/null
            notify "Gaps in: $g" ;;
        "Rounding:"*)
            local r; r="$(printf '%s\n' 0 4 8 12 20 30 | pick 'Rounding')"
            [ -n "$r" ] && hyprctl keyword decoration:rounding "$r" >/dev/null
            notify "Rounding: $r" ;;
        "Reload Hyprland config")
            hyprctl reload >/dev/null; notify "Hyprland config reloaded" ;;
        "Reload shell"*)
            # The shell hot-reloads from the repo, so touching the entry point is
            # enough and avoids killing the surfaces. pkill is the last resort,
            # not the routine action.
            touch "$SCRIPT_DIR/../quickshell/shell.qml"; notify "Shell reloaded" ;;
        "Show config errors")
            local e; e="$(hyprctl configerrors 2>&1)"
            [ -z "$e" ] && e="(none)"
            printf '%s\n' "$e" | pick 'Config errors' >/dev/null ;;
    esac
}

do_power() {
    case "$1" in
        "Reboot")   printf 'Cancel\nYes, reboot\n'   | pick 'Confirm' | grep -q Yes && systemctl reboot ;;
        "Shut down") printf 'Cancel\nYes, shut down\n' | pick 'Confirm' | grep -q Yes && systemctl poweroff ;;
        "Log out"*) printf 'Cancel\nYes, log out\n'  | pick 'Confirm' | grep -q Yes && hyprctl dispatch "hl.dsp.exit()" ;;
    esac
}

# ------------------------------------------------------------------- main ----

if [ "${1:-}" = "--list" ]; then
    case "${2:-main}" in
        main)      menu_main ;;
        volume)    menu_volume ;;
        audio)     menu_audio ;;
        display)   menu_display ;;
        network)   menu_network ;;
        bluetooth) menu_bluetooth ;;
        vpn)       menu_vpn ;;
        hyprland)  menu_hyprland ;;
        power)     menu_power ;;
        *) echo "unknown section: $2" >&2; exit 1 ;;
    esac
    exit 0
fi

# Submenus loop so repeated adjustments (volume especially) do not mean
# reopening the menu each time. Escape backs out one level; Escape at the top
# level exits.
submenu() {
    local name="$1" choice
    while true; do
        choice="$("menu_$name" | pick "${MESSAGE:-$name}")"
        MESSAGE=""
        [ -z "$choice" ] && return
        case "$choice" in "< Back") return ;; esac
        "do_$name" "$choice"
    done
}

while true; do
    CHOICE="$(menu_main | pick "${MESSAGE:-Settings}")"
    MESSAGE=""
    [ -z "$CHOICE" ] && exit 0
    case "$CHOICE" in
        Volume*)       submenu volume ;;
        "Audio Output"*) submenu audio ;;
        Display*)      submenu display ;;
        Network*)      submenu network ;;
        Bluetooth*)    submenu bluetooth ;;
        VPN*)          submenu vpn ;;
        Hyprland*)     submenu hyprland ;;
        Power*)        submenu power ;;
    esac
done
