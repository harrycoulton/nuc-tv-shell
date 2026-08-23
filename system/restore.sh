#!/usr/bin/env bash
# restore.sh — put a fresh box back into the state this repo describes.
#
# Run it from a clone: ./system/restore.sh [--apply]
#
# DRY RUN BY DEFAULT. Without --apply it prints exactly what it would do and
# changes nothing, because the first thing it does on a real run is move your
# existing ~/.config/hypr out of the way, and finding that out afterwards is
# not the way to find it out.
#
# It never uses sudo. The steps that need root are PRINTED for you to run — see
# CLAUDE.md rule 1 and the manual section at the end.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOT="$REPO/system/dotfiles"
APPLY=0
[ "${1:-}" = "--apply" ] && APPLY=1

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.config-backup-$STAMP"

say()  { printf '  %s\n' "$*"; }
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
run()  { if [ "$APPLY" = 1 ]; then eval "$@"; else say "would: $*"; fi; }

if [ "$APPLY" != 1 ]; then
    echo
    echo "  DRY RUN — nothing will be changed. Re-run with --apply to do it."
fi

# ------------------------------------------------------------------ symlinks
# These three are the live config: the repo IS ~/.config/hypr and
# ~/.config/quickshell, not a copy of them. Editing either edits the repo.
step "Symlinks (the repo becomes the live config)"
link() {
    local src="$1" dst="$2"
    if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
        say "already linked: $dst"; return
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        run "mkdir -p '$BACKUP'"
        run "mv '$dst' '$BACKUP/'"
        say "existing $dst -> $BACKUP/"
    fi
    run "mkdir -p '$(dirname "$dst")'"
    run "ln -s '$src' '$dst'"
    say "linked $dst -> $src"
}
link "$REPO/hyprland"                  "$HOME/.config/hypr"
link "$REPO/quickshell"                "$HOME/.config/quickshell"
link "$REPO/system/chrome-flags.conf"  "$HOME/.config/chrome-flags.conf"

# ------------------------------------------------------------------ dotfiles
step "Copied config (fish, kitty)"
for d in fish kitty; do
    if [ -d "$DOT/$d" ]; then
        if [ -e "$HOME/.config/$d" ]; then
            run "mkdir -p '$BACKUP'"
            run "cp -r '$HOME/.config/$d' '$BACKUP/'"
            say "backed up existing ~/.config/$d"
        fi
        run "mkdir -p '$HOME/.config/$d'"
        run "cp -r '$DOT/$d/.' '$HOME/.config/$d/'"
        say "restored ~/.config/$d"
    fi
done

# ---------------------------------------------------------------------- kodi
# BOTH profiles, and the FLATPAK is the one that matters.
#
# ⚠ Until 2026-08-23 this section restored only ~/.kodi — the NATIVE profile —
# while apps/launch-kodi.sh has DEFAULT_FLAVOUR="flatpak" and launches
# ~/.var/app/tv.kodi.Kodi/data. So a restored box came up with the skin and
# sources sitting in a profile nothing opens, and a stock Kodi on the tile.
# It is the same fault capture-config.sh fixed on 2026-08-21 for the capture
# half; the restore half was simply never brought into line. If you change the
# profile layout, change it in BOTH files.
step "Kodi settings"

restore_kodi() {
    local src="$1" dst="$2" label="$3"

    [ -d "$src/userdata" ] || { say "kodi ($label): nothing captured at $src, skipped"; return 0; }

    if [ -e "$dst/userdata" ]; then
        run "mkdir -p '$BACKUP'"
        run "cp -r '$dst/userdata' '$BACKUP/kodi-userdata-$label'"
        say "kodi ($label): backed up existing $dst/userdata"
    fi
    run "mkdir -p '$dst/userdata'"
    run "cp -r '$src/userdata/.' '$dst/userdata/'"
    say "kodi ($label): restored settings, sources and skin config"
    [ -f "$src/addons-installed.txt" ] \
        && say "kodi ($label): $(wc -l < "$src/addons-installed.txt") addons to reinstall, listed in $(realpath --relative-to="$REPO" "$src")/addons-installed.txt"
    [ -f "$src/CAPTURED-FROM.txt" ] \
        && say "kodi ($label): captured $(head -1 "$src/CAPTURED-FROM.txt" | cut -d. -f1)"
    return 0
}

# The flatpak profile only exists once the flatpak has been installed and run
# at least once; restoring into a directory Kodi has never created is harmless
# (it reads what is there on first start) but say so, because "restored" into
# a path no Kodi ever opens is exactly the failure this section had.
if [ ! -d "$HOME/.var/app/tv.kodi.Kodi" ]; then
    say "⚠ the flatpak Kodi is not installed yet — flatpak install flathub tv.kodi.Kodi"
    say "  restoring into its profile path anyway; it is read on first start"
fi

restore_kodi "$DOT/kodi-flatpak" "$HOME/.var/app/tv.kodi.Kodi/data" "flatpak"
restore_kodi "$DOT/kodi"         "$HOME/.kodi"                      "native"

say "⚠ the TILE launches the FLATPAK (apps/launch-kodi.sh, DEFAULT_FLAVOUR)"
say "⚠ addons are NOT in the repo — only the list of which ones to reinstall"
say "⚠ logins are NOT in the repo — see 'What was deliberately left out' below"
say "⚠ the video DATABASE is not captured: watched states and resume points do"
say "  not come across. sources.xml does, so a library re-scan rebuilds the rest."

# ------------------------------------------------- the webserver password
# Not a note at the end — it is checked, because forgetting it breaks the VPN
# guard silently. capture-config.sh blanks services.webserverpassword (public
# repo), and vpn/nord-monitor.sh + vpn/vpn-exception.sh authenticate with it to
# ask Kodi whether something is playing before they rotate or drop the tunnel.
# Since 2026-08-23 a refused probe counts as "playing" so nothing is torn down
# under a stream — but that means an unset password leaves the VPN unable to
# rotate whenever Kodi is open. Set it and both behave properly again.
# On a dry run, read the file that WOULD be put in place rather than the one
# already on disk — otherwise a box whose live password is fine reports "fine"
# about a restore that is about to blank it.
if [ "$APPLY" = 1 ]; then
    gs_list="$HOME/.var/app/tv.kodi.Kodi/data/userdata/guisettings.xml $HOME/.kodi/userdata/guisettings.xml"
else
    gs_list="$DOT/kodi-flatpak/userdata/guisettings.xml $DOT/kodi/userdata/guisettings.xml"
fi
for gs in $gs_list; do
    [ -f "$gs" ] || continue
    pw=$(grep -oP '(?<=<setting id="services.webserverpassword">)[^<]*' "$gs" 2>/dev/null | head -1)
    if [ -z "${pw:-}" ]; then
        say ""
        say "⚠ ACTION: Kodi's webserver password will be blank in the $(basename "$(dirname "$(dirname "$gs")")") profile"
        say "  Set it in Kodi: Settings > Services > Control > Password."
        say "  Until you do, the VPN monitor cannot tell whether Kodi is playing"
        say "  and will refuse to rotate the exit while Kodi is open."
        say "  Verify afterwards with: ./system/testing/test-kodi-probe.sh"
    fi
done

# -------------------------------------------------------------------- manual
step "Manual steps — these need root or a login, so do them yourself"
cat <<'MANUAL'
  1. Packages — use setup.sh, NOT a bare pacman. packages.txt carries `aur:`
     and `flatpak:` prefixes and pacman chokes on both; setup.sh sorts them:
       ./system/setup.sh

     The three flatpaks are most of what this box does (Kodi, PCSX2, GeForce
     NOW), and the Kodi settings restored above are useless without the Kodi
     flatpak. system/manifest/ is the generated record of what is really
     installed here — packages.txt is the readable bootstrap list.

  2. Autologin straight to the shell (T-028) — closed 2026-08-23, and there is
     a script for it now:
       sudo ./system/t028-apply.sh          # adds greetd's initial_session
       sudo ./system/t028-apply.sh --revert # undoes it, from its own backup

     Then power off and on. Do NOT `systemctl restart greetd` to test it: that
     kills the session without exercising the boot path at all. After the boot:
       ./system/t028-verify.sh

  3. NordVPN — log in once, then the monitor takes over:
       nordvpn login
       nordvpn set killswitch on

  4. hyprglass (the compositor-side liquid glass). system/load-hyprglass.sh is
     called from hyprland.start; it needs the plugin built for THIS Hyprland
     version. ⚠ hyprpm shells out to sudo internally — see CLAUDE.md rule 1.

  5. Fonts: quickshell/fonts/*.otf are in the repo. Install them for the system
     if anything outside the shell should use them:
       mkdir -p ~/.local/share/fonts && cp quickshell/fonts/*.otf ~/.local/share/fonts/ && fc-cache -f

  6. Ambience tracks are gitignored (181MB of mp3s). config.json's
     ambience.track names a file in audio/ambience/; the shell falls back to
     silence if it is missing, so a fresh clone runs without them.

What was deliberately left out, because this repo is PUBLIC:
  - Kodi's webserver password (redacted from guisettings.xml)
  - The ITV (viwx) session token and the iPlayer login
  - Everything under ~/.kodi/userdata/addon_data except skin settings —
    that is where Trakt OAuth and any debrid API keys live
  - The video database: watched states and resume points. Rebuildable by a
    library re-scan, since sources.xml IS captured.
  Carry those across by hand, or copy the live profile's userdata/addon_data
  directly between machines over the network — for the FLATPAK that is
  ~/.var/app/tv.kodi.Kodi/data/userdata/addon_data, which is the one the tile
  runs. Do not commit them.
MANUAL

echo
if [ "$APPLY" != 1 ]; then
    say "That was a dry run. Re-run with --apply to make the changes."
else
    [ -d "$BACKUP" ] && say "Anything replaced is in $BACKUP"
    say "Done. Log out and back in, or start Hyprland."
fi
