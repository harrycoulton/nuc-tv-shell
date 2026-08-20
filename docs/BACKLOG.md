# Backlog — future & separate-project tickets

> Split out of `TICKETS.md` on 2026-08-15. None of this is part of finishing
> the TV shell.
>
> - **T-031..T-035** — nice-to-have polish, deliberately deferred.
> - **T-036..T-042** — the `crate-dig` / Vibesort / Autodig music-tooling
>   project. A different product that happens to share this ticket numbering.

## Phase 7: Stretch Goals (Future)

### [ ] T-031: Dynamic Steam game tiles
Parse `~/.steam/steam/steamapps/` to list installed games. Show each as a tile with cover art on the Gaming workspace. Launch games directly via `steam steam://rungameid/XXXXX`.

### [ ] T-032: Music visualiser
Ambient audio visualiser on the DJ workspace background when Mixxx is playing. Use PipeWire to capture audio output and drive a shader-based visualisation.

### [ ] T-033: Screensaver / ambient mode
After N minutes of idle, dim the UI and show a slow ambient visual (drifting noise, album art, clock). Any key press returns to the shell.

### [-] T-034: Bluetooth management
**Superseded by T-048** (built 2026-08-16), which shipped the Util workspace's
Bluetooth scan / connect / disconnect lists. Left here marked rather than
deleted because the number is easy to mistake for live work. Current bluetooth
work lives in `TICKETS.md` as T-048 (list usability) and T-057 (the connection
popup).

### [ ] T-035: System updates
Add a tile on Util workspace that checks for and installs system updates. Shows available updates count, runs `pacman -Syu` with a progress display. Requires careful handling (don't update mid-stream).


### [ ] T-061: Replace the terminal's CachyOS splash

> Raised 2026-08-20. **The user's explicit call: backlog, not now.**

"There's graphical issues with the cachy terminal at this resolution and zoom. I
want something that looks better and is clean and matches the terminal. Maybe an
ascii camel? Stick it in the backlog."

**What it actually is** (checked 2026-08-20): the login shell is fish
(`getent passwd` -> `/bin/fish`), and `~/.config/fish/config.fish:1` sources
`/usr/share/cachyos-fish-config/cachyos-config.fish`, which runs **fastfetch**
with the CachyOS logo on every new terminal. The artefacts are fastfetch's logo
rendering at this resolution and kitty font size — not a kitty bug, and not
anything this repo owns yet. (`.zshrc` sources the zsh equivalent, but fish is
the login shell, so fish is the one that matters.)

**What to do when it comes up**: a custom `~/.config/fastfetch/config.jsonc`
with an ASCII camel as the logo and the module list cut down to what is worth
reading on a TV, in the project palette. Or drop fastfetch and just print the
camel. `system/blinking-eye/eye-loop.sh` is the existing precedent for terminal
ASCII art on this box — match its approach rather than inventing a second one.

**Note**: T-059 changes what the left terminal pane runs, and the splash appears
in every pane. Do that first; this is cosmetic on top of it.


### [ ] T-062: PC dock nice-to-haves — minimise-on-Home, tile-to-fit

> Raised inside T-053 and **explicitly deprioritised by the user, 2026-08-20**:
> "We can leave things open when going home tbh, it's fine as it is. Maybe
> leave it as a ticket that's in the backlog and not essential."

Two behaviour changes that were part of T-053's original wish list. Neither is
a bug — the dock works, and these are refinements.

- **Home minimises every window on the PC workspace**, rather than leaving them
  open behind the bar. ⚠ Weigh this against **UX-001**, which deliberately
  exempted the PC workspace from Home closing anything, on the grounds that its
  taskbar exists to switch between apps that stay open. The user has now
  independently landed on the same answer. If this is ever built, it should
  minimise (park on the shelf), never close.
- **Open windows tile to fit** — however many are open, they share the screen.
  The PC workspace has no tiling policy today; windows land wherever Hyprland's
  dwindle layout puts them.

Both are cheap to attempt now that the dock's pointer path works and
`window-manager.sh` can move a window by address without focusing it first
(T-053) — that primitive is what a tiling pass would be built on.

---

## Separate Project: Music Sorter (crate-dig)

**This is a separate repo: `~/crate-dig`**

A music curation pipeline that combines automated discovery/downloading with AI-assisted vibe-based sorting. Two main components:

1. **Autodig** — agent that monitors your playlists for new additions, finds them on Soulseek, and downloads them automatically
2. **Vibesort** — Python TUI where you listen to tracks, describe the vibe in your own words, and Claude API sorts them into folders based on your description + detected BPM/key

### How They Connect

```
Spotify/YouTube/etc playlist
         |
         v
   Autodig
   - Watches playlists for new tracks
   - Searches Soulseek via Nicotine+ CLI/API
   - Downloads best quality match
   - Drops into ~/music/inbox/
         |
         v
   ~/music/inbox/          <-- raw unsorted downloads
         |
         v
   Vibesort (Python TUI + Claude API)
   - Detects BPM, key, duration
   - Plays the track
   - You type a vibe description
   - AI categorises into folder
   - Moves the file
         |
         v
   ~/music/sorted/
     chunky-house/
     garage-rollers/
     peak-time-weapons/
     deep-minimal/
     4am-hypnotic/
     ...
```

---

### [ ] T-036: crate-dig repo skeleton

**Description**: Initialise the `crate-dig` repo with the project structure for both Autodig and Vibesort.

**What to do**:
- Create `~/crate-dig` repo
- Directory structure:
  ```
  crate-dig/
    CLAUDE.md               # Project spec (copy relevant sections from this file)
    autodig/
      agents/
        playlist-watcher.py   # Monitors playlists for new tracks
        soulseek-finder.py    # Searches Soulseek for tracks
        downloader.py         # Downloads and verifies quality
      config.yaml             # Playlist URLs, quality preferences, download path
      pipeline.yaml           # Agent pipeline definitions
    vibesort/
      sorter.py               # Main TUI application
      analyzer.py             # BPM/key detection
      taxonomy.json           # Folder definitions + vibe descriptions (grows over time)
      config.yaml             # Paths, API keys, preferences
    requirements.txt          # Python dependencies
    setup.sh                  # Install script
  ```
- Create `requirements.txt`:
  ```
  anthropic                  # Claude API for vibesort
  aubio                      # BPM/key detection
  rich                       # Terminal UI
  textual                    # TUI framework (alternative to rich)
  pyyaml                     # Config parsing
  watchdog                   # File system watching
  mutagen                    # Audio metadata reading
  ```
- Create starter `taxonomy.json`:
  ```json
  {
    "folders": {},
    "sort_history": []
  }
  ```

**Acceptance criteria**:
- [ ] Repo initialised with all directories
- [ ] `requirements.txt` has all dependencies
- [ ] `taxonomy.json` is valid JSON
- [ ] `config.yaml` files have documented schema (placeholder values)
- [ ] First commit: "T-036: crate-dig repo skeleton"

**Tests**:
```bash
cd ~/crate-dig
find . -type f | sort
python3 -c "import json; json.load(open('vibesort/taxonomy.json'))"
pip install -r requirements.txt --dry-run
git log --oneline
```

**Dependencies**: None (separate project, but runs on the NUC)

---

### [ ] T-037: Vibesort — audio analyzer

**Description**: Build the audio analysis module that detects BPM, musical key, and duration from audio files. This runs automatically when a track is loaded in the sorter.

**What to do**:
- Write `vibesort/analyzer.py`:
  - `analyze_track(filepath)` returns:
    ```python
    {
      "bpm": 132.0,
      "key": "Am",
      "duration_seconds": 342,
      "duration_display": "5:42",
      "format": "flac",
      "bitrate": 1411,
      "artist": "...",       # from metadata if available
      "title": "...",        # from metadata if available
      "filename": "..."
    }
    ```
  - Use `aubio` for BPM detection (beat tracking, not just onset)
  - Use `aubio` or `librosa` for key detection (chromagram analysis)
  - Use `mutagen` for metadata (artist, title, format, bitrate)
  - Handle common formats: FLAC, MP3, WAV, OGG, M4A
  - Handle files with no metadata gracefully (use filename)
  - BPM should be rounded to nearest integer
  - For tracks with ambiguous BPM (e.g., 132 vs 66), prefer the value in dance music range (120-160)

**Acceptance criteria**:
- [ ] `analyze_track()` returns correct dict for FLAC file
- [ ] `analyze_track()` returns correct dict for MP3 file
- [ ] BPM is within ~2 BPM of known value (test with tracks of known BPM)
- [ ] Key detection returns a sensible key (verify manually for 3-5 tracks)
- [ ] Duration is accurate
- [ ] Metadata extraction works (artist/title from tags)
- [ ] Files with no metadata don't crash (filename used as fallback)
- [ ] Analysis completes in < 10s per track

**Tests**:
```bash
cd ~/crate-dig

# Need some test audio files — download or use existing
# Test with a known track:
python3 -c "
from vibesort.analyzer import analyze_track
result = analyze_track('/path/to/known-track.flac')
print(f'BPM: {result[\"bpm\"]}')
print(f'Key: {result[\"key\"]}')
print(f'Duration: {result[\"duration_display\"]}')
print(f'Format: {result[\"format\"]}')
assert 120 < result['bpm'] < 160, f'BPM out of range: {result[\"bpm\"]}'
assert result['duration_seconds'] > 0
print('OK')
"

# Test with file with no metadata
python3 -c "
from vibesort.analyzer import analyze_track
result = analyze_track('/path/to/untagged-file.mp3')
assert result['filename'], 'No filename fallback'
print('OK: no metadata handled')
"

# Performance test
time python3 -c "
from vibesort.analyzer import analyze_track
analyze_track('/path/to/track.flac')
"
# Should be < 10s
```

**Dependencies**: T-036

---

### [ ] T-038: Vibesort — TUI and sorting flow

**Description**: Build the main Vibesort TUI — the interactive loop where you listen to tracks, describe the vibe, and the AI sorts them. This is the core user-facing tool.

**What to do**:
- Write `vibesort/sorter.py` using `rich` or `textual`:
  - Scan `~/music/inbox/` for audio files
  - Show count: "47 unsorted tracks"
  - For each track:
    1. Display analysis: BPM, key, duration, artist/title (from analyzer.py)
    2. Start playback via `mpv` (subprocess, background)
    3. Playback controls: Space=pause/resume, S=skip, Q=quit
    4. Prompt: "Describe the vibe:"
    5. User types free-text description (e.g., "proper garage roller, not too heavy, would mix well after a vocal track")
    6. Send to Claude API with the track info + existing taxonomy
    7. Display AI suggestion: folder name + confidence
    8. User confirms: Enter=accept, E=edit folder name, N=new folder, S=skip
    9. On accept: move file to `~/music/sorted/{folder}/`, update taxonomy.json
    10. Show progress: "[3/47] sorted"
  - Handle existing folders: if AI suggests a new folder, show existing similar ones first
  - After sorting: show summary ("Sorted 42 tracks into 8 folders, skipped 5")

- Claude API prompt structure:
  ```
  You are a DJ's music librarian. Sort tracks into vibe-based folders.

  Existing folders and what's in them:
  {taxonomy with descriptions and example tracks}

  New track:
  - File: {filename}
  - BPM: {bpm} | Key: {key} | Duration: {duration}
  - Artist: {artist} | Title: {title}
  - DJ's vibe description: "{user_input}"

  Either suggest an existing folder that fits, or propose a new folder name.
  Response format:
  {"folder": "folder-name", "new": false, "confidence": "high", "reason": "..."}
  ```

- Taxonomy evolution:
  - `taxonomy.json` stores folder descriptions that get refined over time
  - Each time a track is sorted, add it to the folder's track list
  - Periodically (every 10 sorts), ask Claude to refine the folder description based on what's been added

**Acceptance criteria**:
- [ ] TUI launches and shows unsorted track count
- [ ] Track analysis displays correctly (BPM, key, duration)
- [ ] Audio plays via mpv, Space pauses/resumes
- [ ] Can type a vibe description and get an AI suggestion
- [ ] Accept moves the file to the correct folder
- [ ] `taxonomy.json` updates with new folder/track info
- [ ] Existing folders are suggested when appropriate (not always new)
- [ ] Skip works (track stays in inbox)
- [ ] Summary shown at end
- [ ] Handles 100+ tracks without issues
- [ ] Graceful handling of API errors (retry, or skip with message)

**Tests**:
```bash
# Setup test inbox
mkdir -p ~/music/inbox ~/music/sorted
cp /path/to/test-tracks/* ~/music/inbox/

# Run the sorter
cd ~/crate-dig
python3 vibesort/sorter.py

# After sorting some tracks:
# Verify files moved
ls ~/music/sorted/
# Should show folders
find ~/music/sorted -type f | wc -l
# Should match number of accepted sorts

# Verify taxonomy updated
python3 -c "
import json
t = json.load(open('vibesort/taxonomy.json'))
print(f'Folders: {len(t[\"folders\"])}')
for name, info in t['folders'].items():
    print(f'  {name}: {len(info.get(\"tracks\", []))} tracks')
print(f'Total sorts: {len(t[\"sort_history\"])}')
"

# Verify no files lost
INBOX=$(find ~/music/inbox -type f | wc -l)
SORTED=$(find ~/music/sorted -type f | wc -l)
echo "Inbox: $INBOX, Sorted: $SORTED"
```

**Dependencies**: T-037

---

### [ ] T-039: Autodig — playlist watcher agent

**Description**: An agent that monitors music playlists (Spotify, YouTube, SoundCloud) for newly added tracks and triggers the download pipeline. Uses Claude API to interpret track listings and find search terms.

**What to do**:
- Write `autodig/agents/playlist-watcher.py`:
  - Monitors configured playlists for new additions
  - Spotify: use Spotify Web API (needs API key + OAuth) to poll playlist contents
  - YouTube: use `yt-dlp --flat-playlist` to list video titles
  - Stores a local cache of known tracks per playlist (to detect new ones)
  - On new track detected: extract artist + title, pass to the finder agent
  - Polling interval: configurable (default 15 minutes)

- Write `autodig/config.yaml`:
  ```yaml
  playlists:
    - type: spotify
      url: "https://open.spotify.com/playlist/xxxxx"
      name: "My Discoveries"
    - type: youtube
      url: "https://www.youtube.com/playlist?list=xxxxx"
      name: "DJ Sets to Dig"

  download:
    inbox_path: "~/music/inbox"
    preferred_format: ["flac", "320"]  # prefer FLAC, fallback to 320kbps MP3
    max_concurrent: 3

  polling_interval_minutes: 15
  ```

- AI role (Claude API):
  - When a YouTube playlist has set titles (e.g., "DJ Mix - Deep House Summer 2026"), use Claude to:
    - Identify tracklists from YouTube descriptions/comments
    - Parse "Artist - Title" from various formats
    - Fuzzy match against Soulseek search results to find the right file

**Acceptance criteria**:
- [ ] Playlist watcher detects new tracks added to a Spotify playlist
- [ ] Playlist watcher detects new videos added to a YouTube playlist
- [ ] New tracks are logged with artist + title
- [ ] Known tracks are cached (no duplicates on re-poll)
- [ ] Config file is documented and parseable
- [ ] Claude API integration works for parsing YouTube set tracklists
- [ ] Polling interval is respected

**Tests**:
```bash
# Add a track to a test Spotify playlist, then:
cd ~/crate-dig
python3 autodig/agents/playlist-watcher.py --once  # single poll, no loop

# Check output
# Should show the new track with artist + title

# Test YouTube parsing
python3 -c "
from autodig.agents.playlist_watcher import parse_youtube_playlist
tracks = parse_youtube_playlist('https://www.youtube.com/playlist?list=YOUR_TEST_LIST')
for t in tracks:
    print(f'{t[\"artist\"]} - {t[\"title\"]}')
"

# Test tracklist parsing
python3 -c "
from autodig.agents.playlist_watcher import extract_tracklist_from_description
description = '''
1. Artist One - Track Name
2. Another Artist - Another Track (Original Mix)
3. DJ Name feat. Singer - Deep Tune
'''
tracks = extract_tracklist_from_description(description)
assert len(tracks) == 3
for t in tracks: print(t)
"

# Test duplicate detection
python3 autodig/agents/playlist-watcher.py --once
python3 autodig/agents/playlist-watcher.py --once
# Second run should report 0 new tracks
```

**Dependencies**: T-036

---

### [ ] T-040: Autodig — Soulseek finder & downloader

**Description**: The agent that searches Soulseek for tracks identified by the playlist watcher, picks the best quality match, and downloads to the inbox.

**What to do**:
- Research Nicotine+ API/CLI capabilities:
  - Nicotine+ may have a headless/CLI mode or a D-Bus API
  - Alternative: use `slskd` (Soulseek daemon with REST API) — may be better for automation
  - Alternative: use `nicotine+` with its plugin system
  - Decide on the best automation approach
- Write `autodig/agents/soulseek-finder.py`:
  - Given an artist + title string, search Soulseek
  - Use Claude API to rank results by relevance (fuzzy matching artist/title against filenames)
  - Filter by quality: prefer FLAC > 320kbps MP3 > 256kbps > lower
  - Filter by availability: prefer users with many slots, fast connections
  - Return the best match
- Write `autodig/agents/downloader.py`:
  - Download the selected file
  - Verify the download completed and file is valid audio
  - Move to `~/music/inbox/`
  - Tag with metadata if missing (use Claude API to confirm artist/title)
  - Log the download

**Acceptance criteria**:
- [ ] Given "Artist - Title", finds relevant results on Soulseek
- [ ] Results are ranked by quality and relevance
- [ ] Best match is downloaded to inbox
- [ ] Downloaded file is valid audio (not corrupted, not 0 bytes)
- [ ] FLAC preferred over MP3 when available
- [ ] Download is logged
- [ ] Handles "no results" gracefully (logs, moves on)
- [ ] Handles slow/unresponsive Soulseek peers gracefully (timeout, try next)

**Tests**:
```bash
# Test search
python3 -c "
from autodig.agents.soulseek_finder import search_track
results = search_track('Disclosure', 'Latch')
for r in results[:5]:
    print(f'{r[\"filename\"]} | {r[\"format\"]} | {r[\"bitrate\"]}kbps | {r[\"user\"]}')
assert len(results) > 0, 'No results found'
"

# Test download
python3 -c "
from autodig.agents.downloader import download_track
result = download_track('Disclosure', 'Latch')
assert result['success'], f'Download failed: {result[\"error\"]}'
print(f'Downloaded: {result[\"path\"]}')

import os
assert os.path.getsize(result['path']) > 100000, 'File too small'
"

# Verify file in inbox
ls -la ~/music/inbox/ | grep -i latch

# Test no results handling
python3 -c "
from autodig.agents.soulseek_finder import search_track
results = search_track('zzzzznonexistent', 'xxxxxxfaketrack')
print(f'Results: {len(results)}')  # Should be 0, no crash
"
```

**Dependencies**: T-039

---

### [ ] T-041: Autodig — full pipeline integration

**Description**: Wire the three Autodig agents into a continuous pipeline. The system watches playlists, finds tracks, downloads them, and drops them in the inbox for Vibesort.

**What to do**:
- Write `autodig/pipeline.yaml` (pipeline config):
  - Define the agent pipeline: Watcher -> Finder -> Downloader
  - Configure Claude API as the LLM backend
  - Set up scheduling (poll every 15 min)
  - Error handling: if one agent fails, log and continue with next track
  - Rate limiting: don't hammer Soulseek (max N downloads per hour)
- Write `autodig/run.sh` — starts the pipeline as a background process
- Create systemd service `autodig.service`:
  - Starts after network
  - Runs the pipeline continuously
  - Restarts on failure

**Acceptance criteria**:
- [ ] Pipeline runs: playlist poll -> find new tracks -> search Soulseek -> download
- [ ] Downloaded tracks appear in `~/music/inbox/`
- [ ] No duplicate downloads (tracks already in inbox or sorted are skipped)
- [ ] Rate limiting prevents Soulseek abuse
- [ ] Pipeline recovers from individual track failures (continues to next)
- [ ] Runs as systemd service, survives reboot
- [ ] Memory usage stays within budget (check with `free -h` during operation)
- [ ] Logs are useful for debugging (`journalctl -u autodig`)

**Tests**:
```bash
# Add a known track to the test playlist
# Wait for next poll cycle (or trigger manually)

# Check pipeline ran
journalctl -u autodig --since "15 min ago" | tail -20

# Verify track downloaded
ls -lt ~/music/inbox/ | head -5
# New track should be there

# Verify no duplicates
# Trigger another poll cycle
journalctl -u autodig --since "5 min ago" | grep "already downloaded\|skipping"
# Should show the track was skipped

# Memory check during operation
free -h
# Available memory should be > 2GB while Autodig running

# Stress test: add 10 tracks to playlist at once
# Verify all 10 eventually download (may take multiple cycles)
```

**Dependencies**: T-039, T-040

---

### [ ] T-042: Vibesort — taxonomy refinement & Mixxx integration

**Description**: As the taxonomy grows, make Vibesort smarter — refine folder descriptions automatically and optionally export the sorted library to Mixxx crates.

**What to do**:
- Taxonomy refinement:
  - Every 10 sorts, ask Claude to update the folder description based on all tracks in it
  - Store: folder name, description, BPM range, key tendencies, example tracks, track count
  - Show folder stats in the TUI ("chunky-house: 23 tracks, 124-128 BPM, mostly G/Am")
- Mixxx integration:
  - Mixxx stores its library in a SQLite database (`~/.mixxx/mixxxdb.sqlite`)
  - After sorting, optionally add the track to Mixxx's library
  - Create Mixxx crates that match the vibe folders
  - Set BPM/key in Mixxx metadata from the analyzer results
- Re-sort capability:
  - `vibesort --rescan` to re-evaluate already-sorted tracks against the evolved taxonomy
  - Suggest moves if a track no longer fits its folder based on updated descriptions

**Acceptance criteria**:
- [ ] Taxonomy descriptions evolve after every 10 sorts
- [ ] Folder stats are accurate (BPM range, track count)
- [ ] Sorted tracks appear in Mixxx library
- [ ] Mixxx crates match vibe folder names
- [ ] BPM/key set correctly in Mixxx database
- [ ] `--rescan` suggests sensible moves (not random reshuffling)

**Tests**:
```bash
# Sort 15 tracks, then check taxonomy
python3 -c "
import json
t = json.load(open('vibesort/taxonomy.json'))
for name, info in t['folders'].items():
    print(f'{name}:')
    print(f'  Description: {info[\"description\"]}')
    print(f'  Tracks: {info[\"track_count\"]}')
    print(f'  BPM range: {info.get(\"bpm_range\", \"unknown\")}')
"

# Verify Mixxx integration
sqlite3 ~/.mixxx/mixxxdb.sqlite "SELECT COUNT(*) FROM library;"
# Should show tracks
sqlite3 ~/.mixxx/mixxxdb.sqlite "SELECT name FROM crates;"
# Should show vibe folder names

# Test rescan
python3 vibesort/sorter.py --rescan
# Should show suggested moves (or "all tracks well-placed")
```

**Dependencies**: T-038

---
