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
# A second argument, for actions that need one — currently only a Wi-Fi
# password. `connect-with-password` used to read "${5:-}" directly from inside
# a function, where the positional parameters are the FUNCTION's, not the
# script's, so it was always empty. That is why it was unreachable.
VALUE2="${5:-}"

json() { python3 -c 'import json,sys; print(json.dumps(json.loads(sys.stdin.read())))' 2>/dev/null; }

# A one-line message for the UI, set by a `do` when the action could not be
# carried out and echoed back in that section's `notice` field. It is the only
# way the page can tell "done" from "silently failed" — nmcli and bluetoothctl
# both exit 0 on plenty of things that did not happen.
#
# Only `network` publishes one today, because it is the only section with a
# failure the user can do something about. Wire it into another section when
# that section has something to say, not pre-emptively.
NOTICE=""

# ------------------------------------------------------------------- audio ---

get_audio() {
    # Use wpctl to find the WirePlumber default — this is what Quickshell's
    # Pipewire.defaultAudioSink and the volume keys (wpctl set-volume
    # @DEFAULT_AUDIO_SINK@) actually follow. pactl get-default-sink can be
    # stale or point to a device Mixxx set as its own default (e.g. the
    # DDJ-SR) that is no longer in the live sink list, causing the active flag
    # to match nothing and leaving the menu showing no active output.
    local default
    default="$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null \
        | awk '/node\.name/{gsub(/[" ]/, ""); sub(/.*=/, ""); print; exit}')"
    # Fall back to pactl if wpctl gives nothing (e.g. no audio at all).
    [ -z "$default" ] && default="$(pactl get-default-sink 2>/dev/null)"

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
# If nothing matched (stale default name not in the current list), fall back
# to the first RUNNING sink so at least one row is marked active.
if not any(s['active'] for s in sinks):
    for s in sinks:
        s['active'] = True
        break

# ---- Outputs that exist in HARDWARE but not as a sink (T-056) ----------------
# A PipeWire card exposes ONE output at a time, whichever profile is active. So
# with the analog profile on, this box has no HDMI sink at all and the TV simply
# cannot be listed — the user asked why HDMI was missing and this is the whole
# answer. It is not a UI bug; the device is not there to list.
#
# Switching output therefore means switching the CARD PROFILE, not the default
# sink. These rows carry a 'profile:<card>/<profile>' name; do_audio routes
# on that prefix. The QML needs no change - it hands 'name' straight back.
import subprocess
try:
    cards = subprocess.check_output(['pactl', 'list', 'cards'], text=True)
except Exception:
    cards = ''

card = active_profile = None
profiles = {}          # card -> {profile_name: (description, available)}
for line in cards.splitlines():
    st = line.strip()
    m = re.match(r'^Name: (.+)$', st)
    if m and st.startswith('Name: alsa_card'):
        card = m.group(1); profiles[card] = {}; continue
    m = re.match(r'^Active Profile: (.+)$', st)
    if m and card:
        active_profile = (card, m.group(1)); continue
    m = re.match(r'^(output:\S+): (.+?) \(sinks: .*available: (yes|no)\)$', st)
    if m and card:
        profiles[card][m.group(1)] = (m.group(2), m.group(3) == 'yes')

def keep(name):
    # Stereo only. The surround and extra1/2 variants are noise on a TV, and
    # the extras are reported unavailable anyway (nothing plugged into them).
    return 'stereo' in name and 'surround' not in name and 'extra' not in name

for card, plist in profiles.items():
    # Prefer the variant that KEEPS THE MICROPHONE — output-only profiles drop
    # the analog input entirely.
    best = {}
    for name, (desc, avail) in plist.items():
        if not avail or not keep(name):
            continue
        key = name.split('+')[0]
        if key not in best or '+input:' in name:
            best[key] = (name, desc)
    # Trim the label for a 10-foot UI: the '+ Analog Stereo Input' half is an
    # implementation detail (it is there so switching output does not silently
    # drop the microphone) and 'Output' is redundant in a list of outputs.
    def tidy(d):
        d = re.sub(r' \+ .*? Input$', '', d)
        d = re.sub(r' (Output|Duplex)$', '', d)
        return d.strip()

    for _, (name, desc) in sorted(best.items()):
        if active_profile and active_profile[0] == card and active_profile[1] == name:
            continue          # already active — its sink is in the list above
        sinks.append({'name': 'profile:%s/%s' % (card, name),
                      'label': tidy(desc), 'active': False, 'kind': 'profile'})

print(json.dumps({'sinks': sinks}))
" "$default"
}

do_audio() {
    case "$ACTION" in
        set)
            [ -z "$VALUE" ] && return
            # A `profile:<card>/<profile>` row switches the CARD PROFILE rather
            # than the default sink — that is how HDMI gets exposed at all, see
            # get_audio. Resolve the card BY NAME, never by index: T-050 found
            # these ids move when a device suspends.
            case "$VALUE" in
                profile:*)
                    _pv="${VALUE#profile:}"
                    pactl set-card-profile "${_pv%%/*}" "${_pv#*/}" 2>/dev/null
                    # The new sink appears asynchronously. Wait for it, then
                    # make it the default, otherwise the profile flips and the
                    # audio keeps coming out of the old output.
                    for _ in 1 2 3 4 5 6 7 8 9 10; do
                        # output:hdmi-stereo+input:analog-stereo -> hdmi-stereo,
                        # which is the suffix PipeWire gives the new sink
                        # (alsa_output.pci-0000_00_1f.3.hdmi-stereo). Match it
                        # literally: an earlier version turned the hyphen into a
                        # dot and only worked because '.' is a regex wildcard.
                        _sfx="$(printf '%s' "${_pv#*/}" | sed 's/^output://; s/+.*//')"
                        _new="$(pactl list short sinks 2>/dev/null | awk '{print $2}' \
                                | grep -m1 -F -- "$_sfx" || true)"
                        [ -n "$_new" ] && break
                        sleep 0.2
                    done
                    if [ -n "$_new" ]; then
                        wpctl set-default "$(pactl list short sinks 2>/dev/null \
                            | awk -v n="$_new" '$2==n{print $1; exit}')" 2>/dev/null || true
                        pactl set-default-sink "$_new" 2>/dev/null || true
                        pactl list short sink-inputs 2>/dev/null | awk '{print $1}' | while read -r id; do
                            pactl move-sink-input "$id" "$_new" 2>/dev/null || true
                        done
                    fi
                    get_audio
                    return
                    ;;
            esac
            # Set via both layers so WirePlumber (Quickshell / volume keys)
            # and PulseAudio clients agree on the default.
            wpctl set-default "$(pactl list short sinks 2>/dev/null \
                | awk -v n="$VALUE" '$2==n{print $1; exit}')" 2>/dev/null || true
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

# "yes" / "no" / "unknown" — is this SSID password-protected?
# Same unescaping as get_network: `nmcli -t` escapes colons inside a field as
# '\:', so a plain split on ':' mangles any SSID containing one.
nm_ssid_secure() {
    nmcli -t -f SSID,SECURITY device wifi list 2>/dev/null | python3 -c '
import sys
want = sys.argv[1]
for line in sys.stdin:
    parts, cur, esc = [], "", False
    for ch in line.rstrip("\n"):
        if esc: cur += ch; esc = False
        elif ch == "\\": esc = True
        elif ch == ":": parts.append(cur); cur = ""
        else: cur += ch
    parts.append(cur)
    if len(parts) >= 2 and parts[0] == want:
        print("yes" if parts[1] not in ("", "--") else "no")
        break
else:
    print("unknown")
' "$1"
}

get_network() {
    local radio; radio="$(nmcli radio wifi 2>/dev/null)"
    # --rescan no: use NetworkManager's cache. A routine read must not kick off
    # a fresh scan — it is slower, and worse, the results reshuffle under the
    # cursor every few seconds while you are trying to pick something. An
    # explicit rescan is the `scan` action below.
    nmcli -t -f ACTIVE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null | python3 -c "
import json, sys
radio, notice = sys.argv[1], sys.argv[2]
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
# 'saved' drives whether the UI offers the row as connectable at all: a secured
# network with no saved profile cannot be joined from a remote control.
saved = set(sys.argv[3].split('\n')) if len(sys.argv) > 3 else set()
for n in nets: n['saved'] = n['ssid'] in saved
print(json.dumps({'wifiEnabled': radio == 'enabled', 'networks': nets[:12], 'notice': notice}))
" "$radio" "$NOTICE" "$(nmcli -t -f NAME connection show 2>/dev/null)"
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
                nmcli connection up id "$VALUE" >/dev/null 2>&1 \
                    || NOTICE="Could not bring up $VALUE"
            elif [ "$(nm_ssid_secure "$VALUE")" = "yes" ]; then
                # No saved profile and the network wants a password. There is
                # no way to type one from a Rii remote, and `nmcli device wifi
                # connect` with no password EXITS 0 having done nothing — so
                # this row used to be a button that visibly did nothing at all.
                # Say why instead. Adding an on-screen keyboard is T-047's
                # territory, not a silent failure's.
                NOTICE="$VALUE needs a password — join it once from the PC workspace"
            else
                # Open network: joinable blind.
                nmcli device wifi connect "$VALUE" >/dev/null 2>&1 \
                    || NOTICE="Could not join $VALUE"
            fi
            ;;
        connect-with-password)
            [ -z "$VALUE" ] && return
            if [ -z "$VALUE2" ]; then NOTICE="No password given"; else
                # nmcli's own message is the useful one here — "Secrets were
                # required, but not provided" for a wrong key looks nothing
                # like "No network with SSID ... found", and the user can act
                # on the difference.
                err="$(nmcli device wifi connect "$VALUE" password "$VALUE2" 2>&1 >/dev/null)"
                if [ -n "$err" ]; then
                    case "$err" in
                        *[Ss]ecrets*)  NOTICE="Wrong password for $VALUE" ;;
                        *)             NOTICE="$(printf '%s' "$err" | head -1)" ;;
                    esac
                fi
            fi
            ;;
        scan)
            # The explicit one. Blocking, so the page can show it running.
            nmcli device wifi rescan >/dev/null 2>&1
            sleep 2
            ;;
        forget)
            [ -z "$VALUE" ] && return
            if nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$VALUE"; then
                nmcli connection delete id "$VALUE" >/dev/null 2>&1 \
                    || NOTICE="Could not forget $VALUE"
            else
                NOTICE="$VALUE was not saved"
            fi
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
    # ONE D-Bus call for the whole adapter, devices and all.
    #
    # This used to be `bluetoothctl show` plus three `bluetoothctl devices`
    # invocations, which was itself a fix for a worse version that ran
    # `bluetoothctl info <mac>` per device. Every bluetoothctl invocation spawns
    # a process AND opens its own D-Bus connection, so the flat version was
    # still paying four of those per read.
    #
    # ObjectManager.GetManagedObjects returns every object with every property
    # in a single round trip, and `--json=short` means python can read it
    # directly instead of scraping columns.
    #
    # MEASURED, like for like, both functions end to end on this box with two
    # paired devices: old 56.7ms median, new 36.1ms. (Do not compare the four
    # bluetoothctl calls on their own against this — that is 20.6ms and omits
    # the bash and python the real function also pays. It was the first number
    # taken here and it said the opposite of the truth.)
    #
    # It also carries MORE: Alias, Icon, Connected, Paired and the adapter's
    # Powered all come out of the same payload, where the old shape could only
    # reach Icon by reintroducing the per-device `info` calls it had just been
    # rewritten to remove.
    busctl --json=short call org.bluez / \
        org.freedesktop.DBus.ObjectManager GetManagedObjects 2>/dev/null \
    | python3 -c "
import json, sys

# bluez's own Icon vocabulary -> the shell's icon files (quickshell/icons).
# Anything unrecognised gets the bluetooth rune rather than no icon, so a row
# is never left with a hole where the others have a glyph.
ICONS = {
    'input-gaming':      'bt-gamepad',
    'audio-headset':     'bt-headphones',
    'audio-headphones':  'bt-headphones',
    'audio-card':        'bt-speaker',
    'audio-speakers':    'bt-speaker',
    'multimedia-player': 'bt-speaker',
    'input-keyboard':    'bt-keyboard',
    'input-mouse':       'bt-mouse',
    'input-tablet':      'bt-mouse',
    'phone':             'bt-phone',
    'computer':          'bt-computer',
}

notice = sys.argv[1] if len(sys.argv) > 1 else ''

try:
    objs = json.load(sys.stdin)['data'][0]
except Exception:
    # bluez down, or no permission. Report it as off rather than as an error
    # page: the row that matters then is 'Turn Bluetooth on'.
    print(json.dumps({'powered': False, 'devices': [], 'discovered': [],
                      'notice': notice}))
    raise SystemExit

def prop(iface, key, default=None):
    v = iface.get(key)
    return v.get('data') if isinstance(v, dict) else default

powered = False
devs, found = [], []

for path, ifaces in objs.items():
    ad = ifaces.get('org.bluez.Adapter1')
    if ad is not None and prop(ad, 'Powered'):
        powered = True
    dv = ifaces.get('org.bluez.Device1')
    if dv is None:
        continue
    mac = prop(dv, 'Address') or ''
    if not mac:
        continue
    # Alias is what the user sees and what 'rename' writes; it falls back to
    # Name in bluez itself, so it is always populated.
    name = prop(dv, 'Alias') or prop(dv, 'Name') or mac
    rec = {'mac': mac, 'name': name,
           'icon': ICONS.get(prop(dv, 'Icon') or '', 'bt-generic'),
           'connected': bool(prop(dv, 'Connected'))}
    (devs if prop(dv, 'Paired') else found).append(rec)

# ---- The disambiguating hint ----
#
# Two paired DualShocks both report 'Wireless Controller' and there is no way
# to tell which row is which. The MAC tail is ugly, so it is shown ONLY on the
# rows that actually collide — rename one and the hint disappears from it, and
# once no name is duplicated the column is clean again.
seen = {}
for d in devs:
    seen[d['name'].lower()] = seen.get(d['name'].lower(), 0) + 1
for d in devs:
    d['hint'] = d['mac'][-5:] if seen[d['name'].lower()] > 1 else ''

devs.sort(key=lambda d: (not d['connected'], d['name'].lower()))
found.sort(key=lambda d: d['name'].lower())

print(json.dumps({'powered': powered, 'devices': devs,
                  'discovered': found, 'notice': notice}))
" "$NOTICE"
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
            # 30s at the user's request (2026-08-16) — 8s rarely found a device
            # that was not already paired. The util page suspends its 5s poll
            # while an action is in flight, so nothing cancels this any more.
            bluetoothctl --timeout 30 scan on >/dev/null 2>&1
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
        rename)
            # Two paired DualShocks both call themselves "Wireless Controller".
            # Alias is bluez's own user-facing override for Name — it persists
            # across reconnects, `bluetoothctl devices` and GetManagedObjects
            # both report it, so setting it is all that is needed.
            #
            # Written over D-Bus rather than with bluetoothctl: `set-alias`
            # applies to whatever device is SELECTED in interactive mode and has
            # no reliable "set alias of <mac>" form. The property write needs no
            # sudo — verified on this box, the session user may write it.
            #
            # VALUE is the MAC, VALUE2 the new name. Use VALUE2, NOT "${5:-}"
            # — inside a function those are the FUNCTION's positional
            # parameters and always empty. See the comment on VALUE2 at the top
            # of this file; connect-with-password was unreachable for exactly
            # this reason, and writing it the wrong way here reproduced it.
            [ -z "$VALUE" ] && return
            NEWNAME="$VALUE2"
            [ -z "$NEWNAME" ] && { NOTICE="No name entered"; get_bluetooth; return; }
            DEVPATH="/org/bluez/hci0/dev_$(printf '%s' "$VALUE" | tr ':' '_')"
            if busctl set-property org.bluez "$DEVPATH" \
                    org.bluez.Device1 Alias s "$NEWNAME" >/dev/null 2>&1; then
                NOTICE="Renamed to $NEWNAME"
            else
                NOTICE="Could not rename that device"
            fi
            ;;
        forget)
            # `remove` un-pairs and drops the device entirely, which is what
            # "forget" means to a user. Disconnect alone leaves it in the list.
            [ -z "$VALUE" ] && return
            bluetoothctl remove "$VALUE" >/dev/null 2>&1 \
                || NOTICE="Could not forget that device"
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
notice = sys.argv[1] if len(sys.argv) > 1 else ''
WHITELIST = ['3840x2160@60', '2560x1440@60', '1920x1080@60']
def rate(mode):
    try: return float(mode.split('@')[1].rstrip('Hz'))
    except Exception: return 0.0
try: mons = json.load(sys.stdin)
except Exception: mons = []
if not mons:
    print(json.dumps({'monitor': '', 'current': '', 'modes': [], 'notice': notice})); raise SystemExit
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
    'notice': notice,
}))
" "$NOTICE"
}

do_display() {
    case "$ACTION" in
        set)
            [ -z "$VALUE" ] && return
            local mon; mon="$(hyprctl monitors -j 2>/dev/null | python3 -c "
import json,sys
try: print(json.load(sys.stdin)[0]['name'])
except Exception: print('')")"
            [ -z "$mon" ] && { NOTICE="No monitor to configure"; get_display; return; }

            # `hyprctl keyword monitor ...` was a no-op here — see hypr_eval.
            # The Lua form is the same call monitors.lua makes at startup, and
            # it wants the mode WITHOUT the trailing "Hz" that get_display's
            # labels carry ("2560x1440@59.95", not "...@59.95Hz").
            local mode; mode="${VALUE%Hz}"
            # Only ever a whitelisted mode from get_display, or "preferred".
            # Validated anyway because this string goes into Lua source.
            case "$mode" in
                preferred|[0-9]*x[0-9]*@[0-9.]*) ;;
                *) NOTICE="Unrecognised display mode"; get_display; return ;;
            esac
            hypr_eval "hl.monitor({ output = '$mon', mode = '$mode', position = 'auto', scale = 'auto' })"
            ;;
    esac
    get_display
}

# ------------------------------------------------------------------ system ---

# ⚠ `hyprctl keyword` DOES NOT WORK ON THIS BUILD.
#
# Every write in this section and in do_display used to go through it, and every
# one of them was a no-op — Hyprland answers:
#
#     keyword can't work with non-legacy parsers. Use eval.
#
# on stdout while exiting 0, so the util page's System and Display sections had
# never applied a single setting. Found 2026-08-16 while fixing the rounding
# cycle; the cycle was only the visible half of it.
#
# The working form is a Lua config call through `hyprctl eval`, which returns
# "ok" and takes effect immediately (each verified against `hyprctl getoption`):
#
#     hyprctl eval 'hl.config({ decoration = { rounding = 24 } })'
#
# Nested options nest as tables — `decoration:blur:enabled` is
# `decoration = { blur = { enabled = ... } }`. Read the answer back before
# believing any new one of these.
hypr_eval() { hyprctl eval "$1" >/dev/null 2>&1; }

# Values below are interpolated into Lua source, so anything that is supposed
# to be a number has to actually be one. The UI only ever sends integers, but
# this is a command-line entry point too.
num() { case "${1:-}" in ''|*[!0-9]*) echo 0 ;; *) echo "$1" ;; esac; }

hypr_bool() {
    hyprctl getoption "$1" -j 2>/dev/null | python3 -c "
import json,sys
try: print('true' if json.load(sys.stdin).get('bool') else 'false')
except Exception: print('false')"
}

get_system() {
    # ONE python process. This was five — a `hypr_bool` pipeline per boolean,
    # another for rounding, another for gaps, and a final one to assemble the
    # JSON. Python startup is ~30ms on this box, so the section cost ~156ms
    # against ~40ms for every other section, and it was the slowest thing in
    # the util menu by a factor of three. hyprctl itself is a fast C binary;
    # the interpreter startups were the whole bill.
    python3 -c "
import json, subprocess

def getopt(name):
    try:
        out = subprocess.run(['hyprctl', 'getoption', name, '-j'],
                             capture_output=True, text=True, timeout=3).stdout
        return json.loads(out)
    except Exception:
        return {}

def as_int(v, default=0):
    # rounding comes back as an int, gaps as a CSS quad ('0 0 0 0'). Both are
    # ONE number to the user, and the page used to render the raw quad string.
    try: return int(str(v).split()[0])
    except Exception: return default

anim = getopt('animations:enabled').get('bool', False)
blur = getopt('decoration:blur:enabled').get('bool', False)
rounding = getopt('decoration:rounding').get('int', 0)

g = getopt('general:gaps_in')
# gaps_in is a CSS-gap type: it comes back as 'css', never 'int'.
gaps = g.get('css') if g.get('css') is not None else g.get('int', 0)

print(json.dumps({
    'animations': bool(anim),
    'blur': bool(blur),
    'rounding': as_int(rounding),
    'gaps': as_int(gaps),
}))
"
}

do_system() {
    case "$ACTION" in
        toggle-animations)
            if [ "$(hypr_bool animations:enabled)" = true ]; then
                hypr_eval 'hl.config({ animations = { enabled = false } })'
            else
                hypr_eval 'hl.config({ animations = { enabled = true } })'
            fi ;;
        toggle-blur)
            if [ "$(hypr_bool decoration:blur:enabled)" = true ]; then
                hypr_eval 'hl.config({ decoration = { blur = { enabled = false } } })'
            else
                hypr_eval 'hl.config({ decoration = { blur = { enabled = true } } })'
            fi ;;
        set-rounding) hypr_eval "hl.config({ decoration = { rounding = $(num "$VALUE") } })" ;;
        set-gaps)     hypr_eval "hl.config({ general = { gaps_in = $(num "$VALUE") } })" ;;
        reload)       hyprctl reload >/dev/null 2>&1 ;;
        reload-shell)
            # This used to be `touch .../shell.qml`, which does NOTHING —
            # Quickshell logs "Ignoring file change with unchanged content"
            # (CLAUDE.md says so, and the button had been dead the whole time).
            # A real restart is also what the user actually wants here: a
            # content hot-reload does not re-apply layer-surface CREATION
            # properties, so it cannot fix the class of problem you reach for
            # "reload shell" to fix.
            "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/reload-shell.sh" ;;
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

import os
tmp_path = cfg_path + ".tmp"
with open(tmp_path, 'w') as f:
    json.dump(data, f, indent=2)
os.replace(tmp_path, cfg_path)

" "$CONFIG_FILE" "$ACTION" "$VALUE" 2>/dev/null || true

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
        # ⚠ MUST be the Lua expression form. `hyprctl dispatch exit` is wrapped
        # as `hl.dispatch(exit)`, where `exit` is a nil global — probed
        # 2026-08-16, it answers "hl.dispatch: expected a dispatcher" and the
        # session stays up. `hl.dsp.exit` is in /usr/share/hypr/stubs.
        # Unlike the other two this one cannot be tested from an agent session
        # without killing the user's terminals, so it is verified by hand.
        logout)   hyprctl dispatch "hl.dsp.exit()" >/dev/null 2>&1 ;;
    esac
    get_power
}

# ---------------------------------------------------------------- typography ---

get_typography() {
    python3 -c "
import json, sys
cfg_path = sys.argv[1]
try:
    with open(cfg_path, 'r') as f:
        data = json.load(f)
except Exception:
    data = {}
fn = data.get('fonts', {})
print(json.dumps({
    'primary': fn.get('primary', 'Caer'),
    'popups': fn.get('popups', 'Caer'),
    'clock': fn.get('clock', 'Caer'),
    'vpn': fn.get('vpn', 'Caer'),
    'util': fn.get('util', 'Caer'),
    'mono': fn.get('mono', 'IBM Plex Mono'),
    'families': ['Caer', 'Space Grotesk', 'IBM Plex Mono', 'Caer SpreadStyle-025', 'Caer SpreadStyle-050']
}))
" "$CONFIG_FILE"
}

do_typography() {
    python3 -c "
import json, sys, os
cfg_path = sys.argv[1]
action = sys.argv[2]
val = sys.argv[3] if len(sys.argv) > 3 else ''

FAMILIES = ['Caer', 'Space Grotesk', 'IBM Plex Mono', 'Caer SpreadStyle-025', 'Caer SpreadStyle-050']

try:
    with open(cfg_path, 'r') as f:
        data = json.load(f)
except Exception:
    data = {}

fn = data.setdefault('fonts', {})

def next_in_list(lst, cur):
    idx = lst.index(cur) if cur in lst else 0
    return lst[(idx + 1) % len(lst)]

if action == 'cycle-all':
    nxt = next_in_list(FAMILIES, fn.get('primary', 'Caer'))
    fn['primary'] = nxt
    fn['popups'] = nxt
    fn['clock'] = nxt
    fn['vpn'] = nxt
    fn['util'] = nxt
elif action == 'cycle-popups':
    fn['popups'] = next_in_list(FAMILIES, fn.get('popups', 'Caer'))
elif action == 'cycle-clock':
    fn['clock'] = next_in_list(FAMILIES, fn.get('clock', 'Caer'))
elif action == 'cycle-vpn':
    fn['vpn'] = next_in_list(FAMILIES, fn.get('vpn', 'Caer'))
elif action == 'cycle-util':
    fn['util'] = next_in_list(FAMILIES, fn.get('util', 'Caer'))
elif action == 'cycle-primary':
    fn['primary'] = next_in_list(FAMILIES, fn.get('primary', 'Caer'))
elif action == 'set':
    field = sys.argv[4] if len(sys.argv) > 4 else 'primary'
    if val in FAMILIES:
        fn[field] = val

tmp_path = cfg_path + '.tmp'
with open(tmp_path, 'w') as f:
    json.dump(data, f, indent=2)
os.replace(tmp_path, cfg_path)
" "$CONFIG_FILE" "$ACTION" "$VALUE" "${5:-}" 2>/dev/null || true

    get_typography
}

# -------------------------------------------------------------------- main ---

case "${1:-}" in
    get)
        case "$SECTION" in
            audio|network|bluetooth|vpn|display|system|power|wallpaper|typography) "get_$SECTION" ;;
            *) echo '{"error":"unknown section"}'; exit 1 ;;
        esac
        ;;
    do)
        case "$SECTION" in
            audio|network|bluetooth|vpn|display|system|power|wallpaper|typography) "do_$SECTION" ;;
            *) echo '{"error":"unknown section"}'; exit 1 ;;
        esac
        ;;
    *)
        echo "Usage: settings.sh get|do <section> [action] [value]" >&2
        exit 1
        ;;
esac
