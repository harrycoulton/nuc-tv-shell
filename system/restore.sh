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
step "Kodi settings"
if [ -d "$DOT/kodi/userdata" ]; then
    if [ -e "$HOME/.kodi/userdata" ]; then
        run "mkdir -p '$BACKUP'"
        run "cp -r '$HOME/.kodi/userdata' '$BACKUP/kodi-userdata'"
        say "backed up existing ~/.kodi/userdata"
    fi
    run "mkdir -p '$HOME/.kodi/userdata'"
    run "cp -r '$DOT/kodi/userdata/.' '$HOME/.kodi/userdata/'"
    say "restored Kodi settings and skin config"
    say "⚠ addons are NOT in the repo — see system/dotfiles/kodi/addons-installed.txt"
    say "⚠ logins are NOT in the repo — see 'What was deliberately left out' below"
fi

# -------------------------------------------------------------------- manual
step "Manual steps — these need root or a login, so do them yourself"
cat <<'MANUAL'
  1. Packages:
       sudo pacman -S --needed - < system/packages.txt

  2. Autologin straight to the shell (T-028). Add initial_session to
     /etc/greetd/config.toml, leaving default_session alone:

       [initial_session]
       command = "/usr/bin/start-hyprland"
       user    = "YOUR_USER"

       sudoedit /etc/greetd/config.toml
       sudo systemctl restart greetd     # ends the current graphical session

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
  Carry those across by hand, or copy ~/.kodi/userdata/addon_data directly
  between machines over the network. Do not commit them.
MANUAL

echo
if [ "$APPLY" != 1 ]; then
    say "That was a dry run. Re-run with --apply to make the changes."
else
    [ -d "$BACKUP" ] && say "Anything replaced is in $BACKUP"
    say "Done. Log out and back in, or start Hyprland."
fi
