# Ambience tracks

Background music for the shell, selected from **Util → Ambience** and stored in
`quickshell/config.json` under `ambience.track` (a bare filename, resolved
against this directory by `components/SoundManager.qml`).

The mp3s themselves are **gitignored** — they are ~90MB each and this is a
config repo, not a media library. They live only on the box. A fresh clone will
have this directory and no tracks in it; the shell logs the missing source and
plays nothing rather than failing.

To repopulate, drop mp3s in here and add their filenames to
`UtilWorkspace.qml`'s `ambientTracks` list so they appear in the selector.

Currently on the box:
- `Manami - Grounded 010.mp3`
- `Batu - Long Strange Dream.mp3`
- `Raica - Relaxing Experimental Ambient Mix Vol. 3.mp3`
