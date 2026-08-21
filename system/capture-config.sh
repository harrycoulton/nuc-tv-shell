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

# ---- BOTH Kodi profiles, and the flatpak one is the live one ----
#
# `apps/launch-kodi.sh` has DEFAULT_FLAVOUR="flatpak", so the tile launches the
# FLATPAK, and its profile is a separate directory — the two are copies, not a
# share, and they drift. Until 2026-08-21 this script captured only ~/.kodi and
# therefore backed up the profile that ISN'T running: measured that day, the
# flatpak's guisettings.xml was a full day newer than the native one. A backup
# that looks right and holds the stale copy is worse than no backup.
#
# ⚠ The flatpak profile is at .../tv.kodi.Kodi/data, NOT .../data/kodi — the
# comment in launch-kodi.sh said `data/kodi` and there is nothing there.
# Verified by listing it, 2026-08-21.
KODI_NATIVE="$HOME/.kodi"
KODI_FLATPAK="$HOME/.var/app/tv.kodi.Kodi/data"

MANIFEST="$REPO/system/manifest"

rm -rf "$OUT" "$MANIFEST"
mkdir -p "$OUT" "$MANIFEST"

say() { printf '  %s\n' "$*"; }

# ------------------------------------------------------------- what is INSTALLED
#
# `system/packages.txt` is the hand-curated bootstrap list — what to install
# first on a bare machine, in a readable order. It is NOT a record of this box:
# measured 2026-08-21 it named 16 packages against 194 explicitly-installed
# ones, and three of the 16 were wrong (it said `aur:hyprglaze` for what is
# actually `hyprglaze-git`, and `aur:quickshell-git` for something that is not
# a foreign package here at all, while `ds4drv` — the DualShock driver the
# whole of T-065 rests on — was missing).
#
# These files are the record. Generated, never hand-edited: if the two ever
# disagree, THESE are right and packages.txt is stale.
#
# ⚠ The three apps that matter most are not pacman packages at all. Kodi,
# PCSX2 and GeForce NOW are FLATPAKS, and nothing in this repo mentioned
# flatpak until 2026-08-21 — a rebuild from packages.txt alone would install a
# NATIVE Kodi, which is a different profile directory from the one that
# actually runs (see the Kodi section below).

if command -v pacman >/dev/null 2>&1; then
    pacman -Qqe > "$MANIFEST/pacman-explicit.txt"
    pacman -Qqm > "$MANIFEST/pacman-foreign.txt"
    say "packages: $(wc -l < "$MANIFEST/pacman-explicit.txt") explicit, $(wc -l < "$MANIFEST/pacman-foreign.txt") foreign/AUR"
fi

if command -v flatpak >/dev/null 2>&1; then
    # --app so the runtimes and locales are left out: they come back on their
    # own as dependencies, and listing them buries the four that are decisions.
    flatpak list --app --columns=application,origin > "$MANIFEST/flatpak-apps.txt" 2>/dev/null || true
    say "packages: $(wc -l < "$MANIFEST/flatpak-apps.txt") flatpak apps"
fi

# hyprpm plugins, with the COMMIT they were built from. hyprglass is built
# against this Hyprland (0.56.2) and HEAD may not be; `setup-hyprpm.sh` has the
# URL but nothing had the pin, so a rebuild was a roll of the dice.
#
# Read out of hyprpm's own state rather than by running hyprpm, which shells
# out to sudo internally on EVERY invocation — see the no-sudo rule in
# CLAUDE.md. This is a file read; it cannot trigger a faillock.
HYPRPM_STATE="/var/cache/hyprpm/$USER"
if [ -d "$HYPRPM_STATE" ]; then
    {
        echo "# hyprpm plugins — name, repo, commit built. Generated; do not edit."
        for d in "$HYPRPM_STATE"/*/; do
            [ -f "$d/state.toml" ] || continue
            name="$(sed -n "s/^name = '\(.*\)'/\1/p"   "$d/state.toml" | head -1)"
            url="$(sed  -n "s/^url = '\(.*\)'/\1/p"    "$d/state.toml" | head -1)"
            hash="$(sed -n "s/^hash = '\(.*\)'/\1/p"   "$d/state.toml" | head -1)"
            [ -n "$name$url" ] && printf '%s\t%s\t%s\n' "${name:-?}" "${url:-?}" "${hash:-?}"
        done
    } > "$MANIFEST/hyprpm-plugins.txt"
    say "packages: hyprpm plugins recorded with their commit pins"
fi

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
# The valuable part is the skin configuration and the sources — NOT the
# hundreds of MB of addons (reinstallable), the Thumbnails, or the Databases
# (rebuildable). Measured 2026-08-21: the flatpak profile is 796MB of addons
# against 50MB of userdata, of which the skin settings are 88KB.
#
# Run once per profile. Both are captured because both exist on this box and
# they drift apart; the live one is named in the summary at the end so a
# restore knows which it is looking at.
capture_kodi() {
    local root="$1" dest="$2" label="$3"

    [ -d "$root/userdata" ] || { say "kodi ($label): no profile at $root, skipped"; return 0; }

    mkdir -p "$dest/userdata"

    # Files: verified clean, or sanitised below.
    for f in sources.xml advancedsettings.xml profiles.xml RssFeeds.xml mediasources.xml favourites.xml; do
        [ -f "$root/userdata/$f" ] && cp "$root/userdata/$f" "$dest/userdata/$f"
    done

    # guisettings.xml carries the webserver password. Copy it, then blank that
    # ONE value — the rest of the file is display/audio/skin settings worth
    # keeping. Redacted rather than dropped so a restore still has the shape.
    if [ -f "$root/userdata/guisettings.xml" ]; then
        sed -E 's|(<setting id="services.webserverpassword">)[^<]*|\1|' \
            "$root/userdata/guisettings.xml" > "$dest/userdata/guisettings.xml"
        say "kodi ($label): guisettings.xml copied, webserver password redacted"
    fi

    for d in keymaps playlists; do
        [ -d "$root/userdata/$d" ] && cp -r "$root/userdata/$d" "$dest/userdata/$d"
    done

    # addon_data: SKIN configuration only. These were checked and hold no
    # credentials, and they are the part that took real effort to set up.
    # Everything else under addon_data stays on the box — that is where the
    # ITV session, the iPlayer login and any debrid keys live.
    mkdir -p "$dest/userdata/addon_data"
    for d in "$root"/userdata/addon_data/skin.* "$root/userdata/addon_data/script.skinvariables"; do
        [ -d "$d" ] && cp -r "$d" "$dest/userdata/addon_data/"
    done
    say "kodi ($label): skin settings copied, everything else under addon_data skipped"

    # What to reinstall, rather than the addons themselves.
    if [ -d "$root/addons" ]; then
        find "$root/addons" -maxdepth 1 -mindepth 1 -type d -printf '%f\n' \
            | sort > "$dest/addons-installed.txt"
        say "kodi ($label): listed $(wc -l < "$dest/addons-installed.txt") installed addons"
    fi

    # Which profile was newer at capture time. The two drift, and a restore has
    # to know which one it is holding.
    if [ -f "$root/userdata/guisettings.xml" ]; then
        stat -c '%y' "$root/userdata/guisettings.xml" > "$dest/CAPTURED-FROM.txt"
        printf '%s\n' "$root" >> "$dest/CAPTURED-FROM.txt"
    fi
}

capture_kodi "$KODI_FLATPAK" "$OUT/kodi-flatpak" "flatpak — the one launch-kodi.sh runs by default"
capture_kodi "$KODI_NATIVE"  "$OUT/kodi"         "native — kept, but NOT what the tile launches"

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
du -sh "$OUT" "$MANIFEST" | sed 's/^/  /'
