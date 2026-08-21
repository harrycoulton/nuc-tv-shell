# NUC TV Shell

A TV-style 10-foot UI for an Intel NUC: **CachyOS + Hyprland + Quickshell**.
Arrow-key only, driven from the sofa with a Rii i8 mini keyboard. No mouse, no
desktop metaphor — a selector bar of glass bubbles across the top, a grid of app
tiles below, six workspaces.

Aesthetic: *Dune meets Apple Liquid Glass* — desert at night, where the
interactive elements are the rare water.

<!-- A screenshot belongs here. `grim -o DP-1 shot.png` from the box. -->

## What's in here

| Path | What |
|---|---|
| `quickshell/` | The interface — QML, shaders, icons, fonts. **Symlinked live to `~/.config/quickshell`.** |
| `hyprland/` | Compositor config, Lua (not hyprlang). **Symlinked live to `~/.config/hypr`.** |
| `system/` | Settings backend, launchers, the controller-idle daemon, capture/restore |
| `apps/`, `vpn/` | App launch wrappers and the NordVPN monitor |
| `docs/` | Design spec, glass/shader notes, hardware detail, completed tickets |

`CLAUDE.md` is the entry point: hard rules and a file map. `STATE.md` is where
the project actually is. `TICKETS.md` is open work.

## Rebuilding this on another machine

```bash
git clone <this repo> ~/nuc-tv-shell
cd ~/nuc-tv-shell
./system/restore.sh            # dry run — prints what it would do
./system/restore.sh --apply    # symlinks, copies config, lists the manual steps
```

`restore.sh` never uses sudo. The steps needing root — packages, greetd
autologin, hyprglass — are printed for you to run. It backs up anything it
replaces into `~/.config-backup-<timestamp>/`.

To refresh the captured config after changing settings on the box:

```bash
./system/capture-config.sh     # re-copies fish/kitty/kodi config, then commit
```

## What is deliberately NOT in here

**This repo is public, so nothing that authenticates anything is in it.**
`capture-config.sh` works from an allowlist and has a guard that aborts the
whole run if a credential-shaped key turns up with a real value — test it by
planting a fake secret, because a guard that always passes is worse than none.

Left out on purpose:

- Kodi's webserver password (redacted from `guisettings.xml`)
- The ITV session token and the iPlayer login
- Everything under `~/.kodi/userdata/addon_data` except skin settings — that is
  where Trakt OAuth and any debrid API keys live
- Kodi addons themselves (291MB, reinstallable — see `addons-installed.txt`)
- Ambience tracks (181MB of mp3s; the shell falls back to silence)
- Shell history, and anything under `~/.local/share`

Carry those between machines by hand.

## Notes

Built with [Claude Code](https://claude.com/claude-code). The commit messages
and `docs/TICKETS-ARCHIVE.md` carry the reasoning — including the wrong turns,
which are usually the useful part.
