#!/usr/bin/env bash
# capture-config.sh — copy the config that lives OUTSIDE this repo into it, so a
# new box can be rebuilt from a clone. Re-runnable: run it again after changing
# settings and commit the diff.
#
# ---- This repo is PUBLIC. That is the whole design constraint. ----
#
# Kodi keeps live credentials in plaintext next to its harmless settings: the
# webserver password in guisettings.xml (the VPN scripts grep for it), an ITV
# session token, an iPlayer login, and depending on what is installed, Trakt
# OAuth and debrid API keys under addon_data. Publishing those would hand out
# working logins.
#
# So this script is an ALLOWLIST, never a denylist. Nothing is copied unless it
# is named below, and the guard at the end re-scans everything that was copied
# and ABORTS if a credential-shaped value survived. A denylist would have to
# predict every addon anyone installs later; an allowlist only has to be right
# about what it already knows.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$REPO/system/dotfiles"
KODI="$HOME/.kodi"

rm -rf "$OUT"
mkdir -p "$OUT"

say() { printf '  %s\n' "$*"; }

# ---------------------------------------------------------------- fish, kitty
# Both verified to hold no credentials. Note that fish's HISTORY is not here:
# it lives in ~/.local/share/fish/fish_history, is not config, and would be a
# transcript of everything ever typed on this box.
for d in fish kitty; do
    if [ -d "$HOME/.config/$d" ]; then
        mkdir -p "$OUT/$d"
        cp -r "$HOME/.config/$d/." "$OUT/$d/"
        say "fish/kitty: copied $d"
    fi
done

# ------------------------------------------------------------------ kodi
# The valuable part is the skin configuration and the sources — NOT the 291MB
# of addons (reinstallable), the Thumbnails, or the Databases (rebuildable).
if [ -d "$KODI/userdata" ]; then
    mkdir -p "$OUT/kodi/userdata"

    # Files: verified clean, or sanitised below.
    for f in sources.xml advancedsettings.xml profiles.xml RssFeeds.xml mediasources.xml favourites.xml; do
        [ -f "$KODI/userdata/$f" ] && cp "$KODI/userdata/$f" "$OUT/kodi/userdata/$f"
    done

    # guisettings.xml carries the webserver password. Copy it, then blank that
    # ONE value — the rest of the file is display/audio/skin settings worth
    # keeping. Redacted rather than dropped so a restore still has the shape.
    if [ -f "$KODI/userdata/guisettings.xml" ]; then
        sed -E 's|(<setting id="services.webserverpassword">)[^<]*|\1|' \
            "$KODI/userdata/guisettings.xml" > "$OUT/kodi/userdata/guisettings.xml"
        say "kodi: guisettings.xml copied, webserver password redacted"
    fi

    for d in keymaps playlists; do
        [ -d "$KODI/userdata/$d" ] && cp -r "$KODI/userdata/$d" "$OUT/kodi/userdata/$d"
    done

    # addon_data: SKIN configuration only. These were checked and hold no
    # credentials, and they are the part that took real effort to set up.
    # Everything else under addon_data stays on the box — that is where the
    # ITV session, the iPlayer login and any debrid keys live.
    mkdir -p "$OUT/kodi/userdata/addon_data"
    for d in "$KODI"/userdata/addon_data/skin.* "$KODI/userdata/addon_data/script.skinvariables"; do
        [ -d "$d" ] && cp -r "$d" "$OUT/kodi/userdata/addon_data/"
    done
    say "kodi: skin settings copied, everything else under addon_data skipped"

    # What to reinstall, rather than 291MB of what is installed.
    if [ -d "$KODI/addons" ]; then
        find "$KODI/addons" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' \
            | sort > "$OUT/kodi/addons-installed.txt"
        say "kodi: listed $(wc -l < "$OUT/kodi/addons-installed.txt") installed addons"
    fi
fi

# ------------------------------------------------------- the guard, not a note
# Re-scan everything about to be committed. If a credential-shaped key has a
# REAL value, ABORT — do not leave it for someone to notice in review.
#
# ⚠ The first version of this guard was a pair of chained greps and it DID NOT
# WORK. Planting a fake `<setting id="access_token">ghs_...` walked straight
# past it, because the exclusion pattern `[:=>"]{1,3}(""|<|...)` matched the
# `><` that appears in every line of XML, so nearly every hit was discarded as
# a false positive. A guard that always passes is worse than no guard: it is
# the same false confidence with a green tick on it. Test it by planting a
# secret, every time it changes.
#
# So: extract the VALUE and judge that, in python, rather than trying to
# express "key followed by a real value" in a chain of greps.
python3 - "$OUT" <<'GUARD' || { rm -rf "$OUT"; exit 1; }
import os, re, sys

root = sys.argv[1]
# `pass` on its own is NOT a credential word — it matched
# `audiooutput.passthroughdevice`, a 46-character ALSA device string, and
# aborted every clean run. A guard that always fails gets switched off, which
# is the same outcome as no guard. Require the full word.
KEY = r'(?:password|passwd|token|api[_-]?key|client_secret|secret|refresh_token|access_token|session)'

# Keys checked by hand and confirmed not to be credentials. Add to this only
# after LOOKING at the value — the whole point is that it is a short, audited
# list rather than a loose pattern.
ALLOW = {
    'audiooutput.passthroughdevice',   # an ALSA device string
}
PATTERNS = [
    # <setting id="...password...">VALUE</setting>
    re.compile(r'id="[^"]*' + KEY + r'[^"]*"\s*>([^<]*)<', re.I),
    # "key": "VALUE"   (json)
    re.compile(r'"[^"]*' + KEY + r'[^"]*"\s*:\s*"([^"]*)"', re.I),
    # key = VALUE / key: VALUE  (ini, conf, fish)
    re.compile(r'^\s*[^\s=:]*' + KEY + r'[^\s=:]*\s*[:=]\s*(\S+)', re.I | re.M),
]
# Values that are obviously not a credential.
BLANK = re.compile(r'^(|""|\'\'|null|none|false|true|0|1|default|<[^>]*>)$', re.I)

bad = []
for dirpath, _, files in os.walk(root):
    for fn in files:
        fp = os.path.join(dirpath, fn)
        try:
            text = open(fp, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        for pat in PATTERNS:
            for m in pat.finditer(text):
                val = m.group(1).strip()
                if BLANK.match(val) or len(val) < 6:
                    continue
                # Was the matched key audited and cleared?
                if any(a in m.group(0) for a in ALLOW):
                    continue
                bad.append((os.path.relpath(fp, root), len(val)))

if bad:
    print("", file=sys.stderr)
    print("ABORT: a credential-shaped key has a real value in %s" % root, file=sys.stderr)
    for f, n in sorted(set(bad)):
        # length only — never print the value itself
        print("  %s  (%d-char value)" % (f, n), file=sys.stderr)
    print("", file=sys.stderr)
    print("Nothing was committed. Exclude or sanitise it above, then re-run.", file=sys.stderr)
    sys.exit(1)
GUARD

echo
say "clean — no credential-shaped values in $OUT"
du -sh "$OUT" | sed 's/^/  total: /'
