#!/usr/bin/env bash
# settings.sh — headless system-settings backend for the Util workspace (3).
#
#   settings.sh get <section>              print that section's state as JSON
#   settings.sh do  <section> <action> [v] perform an action, print the new state
#
# Sections: audio, network, bluetooth, vpn, display, system, power
#
# NO UI IN HERE. The Util page is a QML settings menu (workspaces/UtilWorkspace.qml)
# and this only does the system integration, so the two can be worked on and
# tested separately. Every section's `get` is exercisable from a terminal without
# touching the screen, which is the only way any of this gets verified — the TV
# cannot be driven from an agent session.
#
# Volume is deliberately ABSENT: Quickshell has a native Pipewire service
# (Quickshell.Services.Pipewire) that gives the QML a live, writable
# `defaultAudioSink.audio.volume`, which is better than shelling out and polling.
# Audio *output selection* is here because switching the default sink also has to
# move already-playing streams, which is not something the service does.
#
# JSON is emitted through python rather than hand-built, so a device name with a
# quote or a backslash in it cannot produce output QML fails to parse.

set -uo pipefail

SECTION="${2:-}"
ACTION="${3:-}"
VALUE="${4:-}"

json() { python3 -c 'import json,sys; print(json.dumps(json.loads(sys.stdin.read())))' 2>/dev/null; }

# ------------------------------------------------------------------- audio ---

get_audio() {
    local default; default="$(pactl get-default-sink 2>/dev/null)"
    pactl list sinks 2>/dev/null | python3 -c "
import json, sys, re
default = sys.argv[1]
sinks, cur = [], {}
for line in sys.stdin:
    line = line.rstrip()
    m = re.match(r'^\tName: (.+)$', line)
    if m:
        if cur: sinks.append(cur)
        cur = {'name': m.group(1), 'label': m.group(1)}
        continue
    m = re.match(r'^\tDescription: (.+)$', line)
    if m and cur: cur['label'] = m.group(1)
if cur: sinks.append(cur)
for s in sinks:
    s['active'] = (s['name'] == default)
print(json.dumps({'sinks': sinks}))
" "$default"
}

do_audio() {
    case "$ACTION" in
        set)
            [ -z "$VALUE" ] && return
            pactl set-default-sink "$VALUE" 2>/dev/null
            # Move what is already playing too, otherwise the change only
            # applies to the next stream to start and looks like it did nothing.
            pactl list short sink-inputs 2>/dev/null | awk '{print $1}' | while read -r id; do
                pactl move-sink-input "$id" "$VALUE" 2>/dev/null || true
            done
            ;;
    esac
    get_audio
}

# ----------------------------------------------------------------- network ---

get_network() {
    local radio; radio="$(nmcli radio wifi 2>/dev/null)"
    nmcli -t -f ACTIVE,SSID,SIGNAL,SECURITY device wifi list 2>/dev/null | python3 -c "
import json, sys
radio = sys.argv[1]
best = {}
for line in sys.stdin:
    # nmcli -t escapes colons inside fields as '\:', so split on unescaped ones.
    parts, cur, esc = [], '', False
    for ch in line.rstrip('\n'):
        if esc: cur += ch; esc = False
        elif ch == '\\\\': esc = True
        elif ch == ':': parts.append(cur); cur = ''
        else: cur += ch
    parts.append(cur)
    if len(parts) < 4 or not parts[1]: continue
    active, ssid, signal, sec = parts[0] == 'yes', parts[1], int(parts[2] or 0), parts[3]
    # One entry per SSID: a dual-band router appears once per band and the
    # weaker of the two is never what anyone means to pick.
    if ssid not in best or signal > best[ssid]['signal']:
        best[ssid] = {'ssid': ssid, 'signal': signal, 'secure': sec not in ('', '--')}
    if active: best[ssid]['active'] = True
nets = sorted(best.values(), key=lambda n: (not n.get('active'), -n['signal']))
for n in nets: n.setdefault('active', False)
print(json.dumps({'wifiEnabled': radio == 'enabled', 'networks': nets[:12]}))
" "$radio"
}

do_network() {
    case "$ACTION" in
        toggle)
            if [ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ]; then
                nmcli radio wifi off >/dev/null 2>&1
            else
                nmcli radio wifi on >/dev/null 2>&1
            fi
            ;;
        connect)
            [ -z "$VALUE" ] && return
            # Reuse a saved connection if there is one — that path needs no
            # password and works for hidden/enterprise networks we could not
            # re-enter credentials for anyway.
            if nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$VALUE"; then
                nmcli connection up id "$VALUE" >/dev/null 2>&1
            else
                nmcli device wifi connect "$VALUE" >/dev/null 2>&1
            fi
            ;;
        connect-with-password)
            [ -z "$VALUE" ] && return
            nmcli device wifi connect "$VALUE" password "${5:-}" >/dev/null 2>&1
            ;;
        disconnect)
            [ -z "$VALUE" ] && return
            nmcli connection down id "$VALUE" >/dev/null 2>&1
            ;;
    esac
    get_network
}

# --------------------------------------------------------------- bluetooth ---

get_bluetooth() {
    local powered; powered="$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')"
    {
        bluetoothctl devices 2>/dev/null | while read -r _ mac name; do
            if bluetoothctl info "$mac" 2>/dev/null | grep -q "Connected: yes"; then
                printf '%s\t%s\tyes\n' "$mac" "$name"
            else
                printf '%s\t%s\tno\n' "$mac" "$name"
            fi
        done
    } | python3 -c "
import json, sys
powered = sys.argv[1] == 'yes'
devs = []
for line in sys.stdin:
    parts = line.rstrip('\n').split('\t')
    if len(parts) < 3: continue
    devs.append({'mac': parts[0], 'name': parts[1] or parts[0], 'connected': parts[2] == 'yes'})
devs.sort(key=lambda d: (not d['connected'], d['name'].lower()))
print(json.dumps({'powered': powered, 'devices': devs}))
" "${powered:-no}"
}

do_bluetooth() {
    case "$ACTION" in
        toggle)
            if [ "$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')" = "yes" ]; then
                bluetoothctl power off >/dev/null 2>&1
            else
                bluetoothctl power on >/dev/null 2>&1
            fi
            ;;
        scan)
            # Bounded, and blocking on purpose: the caller shows a "scanning"
            # state until this returns, which is honest about what is happening.
            bluetoothctl --timeout 8 scan on >/dev/null 2>&1
            ;;
        connect)
            [ -z "$VALUE" ] && return
            # pair is a no-op for an already-paired device; trust makes it
            # reconnect on its own next time.
            bluetoothctl pair "$VALUE" >/dev/null 2>&1
            bluetoothctl trust "$VALUE" >/dev/null 2>&1
            bluetoothctl connect "$VALUE" >/dev/null 2>&1
            ;;
        disconnect)
            [ -z "$VALUE" ] && return
            bluetoothctl disconnect "$VALUE" >/dev/null 2>&1
            ;;
    esac
    get_bluetooth
}

# --------------------------------------------------------------------- vpn ---

get_vpn() {
    nordvpn status 2>/dev/null | python3 -c "
import json, sys
d = {}
for line in sys.stdin:
    if ':' in line:
        k, v = line.split(':', 1)
        d[k.strip().lower()] = v.strip()
print(json.dumps({
    'status':    d.get('status', 'Unknown'),
    'connected': d.get('status', '').lower() == 'connected',
    'server':    d.get('server', ''),
    'country':   d.get('country', ''),
    'city':      d.get('city', ''),
    'protocol':  d.get('current technology', d.get('current protocol', '')),
    'ip':        d.get('ip', ''),
}))
"
}

do_vpn() {
    case "$ACTION" in
        # United_Kingdom, NOT "uk" — the CLI accepts "uk" without erroring and
        # then does not target the UK at all.
        connect)   nordvpn connect United_Kingdom >/dev/null 2>&1 ;;
        reconnect) nordvpn disconnect >/dev/null 2>&1; nordvpn connect United_Kingdom >/dev/null 2>&1 ;;
        disconnect) nordvpn disconnect >/dev/null 2>&1 ;;
        killswitch-on)  nordvpn set killswitch on  >/dev/null 2>&1 ;;
        killswitch-off) nordvpn set killswitch off >/dev/null 2>&1 ;;
    esac
    get_vpn
}

# ----------------------------------------------------------------- display ---

get_display() {
    # DELIBERATELY NOT a dump of availableModes. The kernel synthesises modes
    # from the EDID's frequency-range descriptor and lists combinations the link
    # physically cannot carry — this panel advertises 4096x2160@60 over a cable
    # that could not manage 3840x2160@60 for days. On a TV, offering those means
    # a black screen and no way back. Whitelist ∩ advertised, plus "preferred".
    hyprctl monitors -j 2>/dev/null | python3 -c "
import json, sys
WHITELIST = ['3840x2160@60', '2560x1440@60', '1920x1080@60']
def rate(mode):
    try: return float(mode.split('@')[1].rstrip('Hz'))
    except Exception: return 0.0
try: mons = json.load(sys.stdin)
except Exception: mons = []
if not mons:
    print(json.dumps({'monitor': '', 'current': '', 'modes': []})); raise SystemExit
m = mons[0]
avail = m.get('availableModes', [])
modes = []
for want in WHITELIST:
    w, hz = want.split('@')
    # Tolerance, not a prefix match: a nominal 60Hz mode is reported as 59.95
    # and a string comparison drops the very mode currently in use.
    match = next((a for a in avail if a.startswith(w + '@') and abs(rate(a) - float(hz)) < 1.0), None)
    if match: modes.append({'mode': match, 'label': w + ' @ ' + str(round(rate(match))) + 'Hz'})
modes.append({'mode': 'preferred', 'label': 'Preferred (auto)'})
cur = f\"{m['width']}x{m['height']}@{m['refreshRate']:.2f}Hz\"
for mo in modes: mo['active'] = (mo['mode'] == cur)
print(json.dumps({
    'monitor': m['name'],
    'current': f\"{m['width']}x{m['height']} @ {round(m['refreshRate'])}Hz\",
    'scale': m.get('scale', 1),
    'modes': modes,
}))
"
}

do_display() {
    case "$ACTION" in
        set)
            [ -z "$VALUE" ] && return
            local mon; mon="$(hyprctl monitors -j 2>/dev/null | python3 -c "
import json,sys
try: print(json.load(sys.stdin)[0]['name'])
except Exception: print('')")"
            [ -n "$mon" ] && hyprctl keyword monitor "$mon,$VALUE,auto,auto" >/dev/null 2>&1
            ;;
    esac
    get_display
}

# ------------------------------------------------------------------ system ---

hypr_bool() {
    hyprctl getoption "$1" -j 2>/dev/null | python3 -c "
import json,sys
try: print('true' if json.load(sys.stdin).get('bool') else 'false')
except Exception: print('false')"
}

get_system() {
    python3 -c "
import json, sys
anim, blur, rounding, gaps = sys.argv[1:5]
print(json.dumps({
    'animations': anim == 'true',
    'blur': blur == 'true',
    'rounding': rounding,
    'gaps': gaps,
}))
" "$(hypr_bool animations:enabled)" \
  "$(hypr_bool decoration:blur:enabled)" \
  "$(hyprctl getoption decoration:rounding -j 2>/dev/null | python3 -c "
import json,sys
try: print(json.load(sys.stdin).get('int', 0))
except Exception: print(0)")" \
  "$(hyprctl getoption general:gaps_in -j 2>/dev/null | python3 -c "
import json,sys
# gaps_in is a CSS-gap type: it comes back as 'css' (\"0 0 0 0\"), never 'int'.
try:
    d = json.load(sys.stdin)
    print(d.get('css') if d.get('css') is not None else d.get('int', 0))
except Exception: print(0)")"
}

do_system() {
    case "$ACTION" in
        toggle-animations)
            [ "$(hypr_bool animations:enabled)" = true ] \
                && hyprctl keyword animations:enabled false >/dev/null 2>&1 \
                || hyprctl keyword animations:enabled true >/dev/null 2>&1 ;;
        toggle-blur)
            [ "$(hypr_bool decoration:blur:enabled)" = true ] \
                && hyprctl keyword decoration:blur:enabled false >/dev/null 2>&1 \
                || hyprctl keyword decoration:blur:enabled true >/dev/null 2>&1 ;;
        set-rounding) hyprctl keyword decoration:rounding "${VALUE:-0}" >/dev/null 2>&1 ;;
        set-gaps)     hyprctl keyword general:gaps_in "${VALUE:-0}" >/dev/null 2>&1 ;;
        reload)       hyprctl reload >/dev/null 2>&1 ;;
        reload-shell)
            # The shell hot-reloads from the repo, so touching the entry point is
            # enough. pkill is the last resort, not the routine action.
            touch "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../quickshell/shell.qml" ;;
    esac
    get_system
}

# ---------------------------------------------------------------- wallpaper ---

CONFIG_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../quickshell/config.json"

get_wallpaper() {
    python3 -c "
import json, sys
cfg_path = sys.argv[1]
try:
    with open(cfg_path, 'r') as f:
        data = json.load(f)
except Exception:
    data = {}
bg = data.get('background', {})
print(json.dumps({
    'type': bg.get('type', 'animated'),
    'variant': bg.get('variant', 'Moiré'),
    'ink': bg.get('ink', 'Duotone'),
    'pitch': bg.get('pitch', 2.0),
    'speed': bg.get('speed', 1.0),
    'grain': bg.get('grain', 0.5),
    'brightness': bg.get('brightness', 0.9),
    'warp': bg.get('warp', 0.16),
    'wallpaper': data.get('wallpaper', ''),
    'variants': ['Drape', 'Moiré', 'Photocopy', 'Hexfield', 'Warp', 'Vortex', 'Weave'],
    'inks': ['Mono', 'Duotone', 'Sand', 'Riso CMY', 'Heatmap']
}))
" "$CONFIG_FILE"
}

do_wallpaper() {
    python3 -c "
import json, sys
cfg_path = sys.argv[1]
action = sys.argv[2]
val = sys.argv[3] if len(sys.argv) > 3 else ''

VARIANTS = ['Drape', 'Moiré', 'Photocopy', 'Hexfield', 'Warp', 'Vortex', 'Weave']
INKS = ['Mono', 'Duotone', 'Sand', 'Riso CMY', 'Heatmap']
PITCHES = [0.5, 1.0, 1.5, 2.0, 2.5]
SPEEDS = [0.25, 0.5, 1.0, 1.5, 2.0]
GRAINS = [0.0, 0.25, 0.5, 0.75, 1.0]
BRIGHTNESSES = [0.5, 0.7, 0.9, 1.1, 1.3]

try:
    with open(cfg_path, 'r') as f:
        data = json.load(f)
except Exception:
    data = {}

bg = data.setdefault('background', {})

if action == 'toggle-type':
    bg['type'] = 'image' if bg.get('type', 'animated') == 'animated' else 'animated'
elif action == 'cycle-variant':
    cur = bg.get('variant', 'Moiré')
    idx = VARIANTS.index(cur) if cur in VARIANTS else 0
    bg['variant'] = VARIANTS[(idx + 1) % len(VARIANTS)]
elif action == 'set-variant':
    if val in VARIANTS: bg['variant'] = val
elif action == 'cycle-ink':
    cur = bg.get('ink', 'Duotone')
    idx = INKS.index(cur) if cur in INKS else 0
    bg['ink'] = INKS[(idx + 1) % len(INKS)]
elif action == 'set-ink':
    if val in INKS: bg['ink'] = val
elif action == 'cycle-pitch':
    cur = float(bg.get('pitch', 2.0))
    idx = min(range(len(PITCHES)), key=lambda i: abs(PITCHES[i] - cur))
    bg['pitch'] = PITCHES[(idx + 1) % len(PITCHES)]
elif action == 'set-pitch':
    try: bg['pitch'] = float(val)
    except Exception: pass
elif action == 'cycle-speed':
    cur = float(bg.get('speed', 1.0))
    idx = min(range(len(SPEEDS)), key=lambda i: abs(SPEEDS[i] - cur))
    bg['speed'] = SPEEDS[(idx + 1) % len(SPEEDS)]
elif action == 'set-speed':
    try: bg['speed'] = float(val)
    except Exception: pass
elif action == 'cycle-grain':
    cur = float(bg.get('grain', 0.5))
    idx = min(range(len(GRAINS)), key=lambda i: abs(GRAINS[i] - cur))
    bg['grain'] = GRAINS[(idx + 1) % len(GRAINS)]
elif action == 'cycle-brightness':
    cur = float(bg.get('brightness', 0.9))
    idx = min(range(len(BRIGHTNESSES)), key=lambda i: abs(BRIGHTNESSES[i] - cur))
    bg['brightness'] = BRIGHTNESSES[(idx + 1) % len(BRIGHTNESSES)]

with open(cfg_path, 'w') as f:
    json.dump(data, f, indent=2)

" "$CONFIG_FILE" "$ACTION" "$VALUE" 2>/dev/null || true

    touch "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../quickshell/shell.qml"
    get_wallpaper
}

# ------------------------------------------------------------------- power ---

get_power() {
    echo '{"actions":["reboot","poweroff","logout"]}'
}

do_power() {
    case "$ACTION" in
        reboot)   systemctl reboot ;;
        poweroff) systemctl poweroff ;;
        logout)   hyprctl dispatch "hl.dsp.exit()" >/dev/null 2>&1 ;;
    esac
    get_power
}

# -------------------------------------------------------------------- main ---

case "${1:-}" in
    get)
        case "$SECTION" in
            audio|network|bluetooth|vpn|display|system|power|wallpaper) "get_$SECTION" ;;
            *) echo '{"error":"unknown section"}'; exit 1 ;;
        esac
        ;;
    do)
        case "$SECTION" in
            audio|network|bluetooth|vpn|display|system|power|wallpaper) "do_$SECTION" ;;
            *) echo '{"error":"unknown section"}'; exit 1 ;;
        esac
        ;;
    *)
        echo "Usage: settings.sh get|do <section> [action] [value]" >&2
        exit 1
        ;;
esac
