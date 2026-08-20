// SoundManager.qml — Ambient background music + UI sound effects
//
// Ambient music (Batu - Long Strange Dream):
//   - Starts at a random offset, quiet (~0.20), on shell start / login
//   - Loops forever
//   - Fades out when a media/audio/gaming app takes the screen
//   - Fades back in — from a NEW random offset — when you come back to the shell
//   - Keeps playing on the terminal and PC workspaces
//
// Deliberately has no spectrum analyser / waveform widget. That existed briefly
// (SoundwavePlayer.qml + system/audio-visualizer*) and was removed on 2026-08-15:
// it cost a 40fps Canvas repaint plus a PipeWire FFT daemon for a decoration.
// Its stream monitor (system/audio-monitor.py) leaked one polling process per
// shell reload — ten of them were burning ~35% of a core. Don't reintroduce a
// polling helper process here without a kill path tied to the shell's lifetime.

import QtQuick
import QtMultimedia
import "root:/"

Item {
    id: soundManager

    property var nav: null

    // Ambient audio configuration
    readonly property string ambientSource: nav
        ? ("file:///home/camelandpigeon/nuc-tv-shell/audio/ambience/" + nav.ambientTrack)
        : "file:///home/camelandpigeon/nuc-tv-shell/audio/ambience/Manami - Grounded 010.mp3"
    readonly property real targetVolume: (nav && nav.ambientVolume !== undefined) ? nav.ambientVolume : 0.20
    readonly property bool ambientEnabled: (nav && nav.ambientEnabled !== undefined) ? nav.ambientEnabled : true

    onAmbientSourceChanged: {
        console.log("[SoundManager] Ambient source changed to:", ambientSource)
        initialSeekDone = false
        if (ambientPlayer.playbackState === MediaPlayer.PlayingState) {
            ambientPlayer.stop()
        }
        ambientPlayer.source = ambientSource
        if (shouldAmbientPlay()) {
            ambientPlayer.play()
        }
    }

    onAmbientEnabledChanged: {
        updateAmbientPlayback("enabled_changed")
    }

    onTargetVolumeChanged: {
        if (isPlaying && !isFadingOut) {
            ambientAudioOut.volume = targetVolume
        }
    }

    // Playback state
    readonly property bool isPlaying: ambientPlayer.playbackState === MediaPlayer.PlayingState
    readonly property real position: ambientPlayer.position
    readonly property real duration: ambientPlayer.duration
    readonly property real progress: duration > 0 ? position / duration : 0.0
    readonly property real currentVolume: ambientAudioOut.volume
    property bool isFadingIn: false
    property bool isFadingOut: false

    // Set while we are paused/faded out because an app owns the screen, so the
    // next return to the shell knows to pick a fresh random offset.
    property bool wantsRandomOnResume: true

    // ---- Audio Output & Media Player ----
    AudioOutput {
        id: ambientAudioOut
        volume: 0.0
    }

    MediaPlayer {
        id: ambientPlayer
        audioOutput: ambientAudioOut
        source: soundManager.ambientSource
        loops: MediaPlayer.Infinite

        onPlaybackStateChanged: {
            console.log("[SoundManager] Ambient playbackState:", playbackState,
                        "pos:", position, "vol:", ambientAudioOut.volume)
        }

        // ⚠ DO NOT seek off onDurationChanged. That was the bug that made the
        // track "keep starting from the beginning" even after setPosition was
        // fixed, and it is a nasty one because the log looked correct.
        //
        // duration arrives PROGRESSIVELY while the file loads: for this 60-minute
        // mp3 the first non-zero value is a few seconds, not 3590225ms. seekRandom
        // computes `duration - 30000`, clamps that to 0, and so picks a random
        // offset inside a zero-length window — i.e. 0. It then logged a perfectly
        // reasonable "Random seek to: 8 s" and the guard against re-seeking a
        // playing track meant the real duration, arriving milliseconds later,
        // never got a second chance.
        //
        // mediaStatus is the signal that actually means "loaded, duration final".
        onMediaStatusChanged: {
            if (soundManager.initialSeekDone) return
            if (!soundManager.ambientEnabled) return
            if (mediaStatus !== MediaPlayer.LoadedMedia
                && mediaStatus !== MediaPlayer.BufferedMedia) return
            // Belt and braces: a plausible duration, not just a non-zero one.
            if (ambientPlayer.duration < 60000) return

            soundManager.initialSeekDone = true
            console.log("[SoundManager] Media loaded (status", mediaStatus,
                        "duration", ambientPlayer.duration, ") — seeking to a random offset")
            soundManager.seekRandom()
            if (soundManager.shouldAmbientPlay()) soundManager.fadeIn()
        }
    }

    // Set once the track has really loaded and had its one random start applied.
    property bool initialSeekDone: false

    // Last-resort catch. If mediaStatus never reaches a loaded state in a way we
    // recognise — a backend quirk, a slow read of a 57MB file — this still gets
    // the track off the beginning rather than leaving it playing from 0 forever,
    // which is the exact symptom the user reported.
    Timer {
        interval: 4000
        running: !soundManager.initialSeekDone && soundManager.ambientEnabled
        repeat: true
        onTriggered: {
            if (soundManager.initialSeekDone) return
            if (ambientPlayer.duration < 60000) return
            soundManager.initialSeekDone = true
            console.log("[SoundManager] Fallback seek — mediaStatus never reported loaded")
            soundManager.seekRandom()
            if (soundManager.shouldAmbientPlay()) soundManager.fadeIn()
        }
    }

    // ---- Fade In / Out Animations ----
    NumberAnimation {
        id: fadeInAnim
        target: ambientAudioOut
        property: "volume"
        to: soundManager.targetVolume
        duration: 2200
        easing.type: Easing.OutQuad
        onStarted: {
            soundManager.isFadingIn = true
            soundManager.isFadingOut = false
        }
        onFinished: soundManager.isFadingIn = false
    }

    NumberAnimation {
        id: fadeOutAnim
        target: ambientAudioOut
        property: "volume"
        to: 0.0
        duration: 1600
        easing.type: Easing.InQuad
        onStarted: {
            soundManager.isFadingOut = true
            soundManager.isFadingIn = false
        }
        onFinished: {
            soundManager.isFadingOut = false
            ambientPlayer.pause()
        }
    }

    // MediaPlayer.position is READ-ONLY in Qt6 — assigning to it silently does
    // nothing (the log said "Random seek to: 2486s" while position stayed 0 for
    // weeks). setPosition() is the only thing that actually seeks.
    function seekRandom() {
        // Refuse to seek against a duration that is still loading. Without this
        // the clamp below silently collapses the random window to zero and
        // "random" always means the very beginning — see onMediaStatusChanged.
        if (ambientPlayer.duration < 60000) {
            console.log("[SoundManager] seekRandom skipped — duration not settled yet:",
                        ambientPlayer.duration)
            return
        }
        const maxSeek = Math.max(0, ambientPlayer.duration - 30000)
        const randomPos = Math.floor(Math.random() * maxSeek)
        ambientPlayer.setPosition(randomPos)
        console.log("[SoundManager] Random seek to:", Math.round(randomPos / 1000),
                    "s /", Math.round(ambientPlayer.duration / 1000), "s")
    }

    function fadeIn() {
        if (!ambientEnabled) return
        fadeOutAnim.stop()
        if (ambientPlayer.playbackState !== MediaPlayer.PlayingState) ambientPlayer.play()
        fadeInAnim.restart()
    }

    function fadeOut() {
        fadeInAnim.stop()
        if (ambientAudioOut.volume <= 0.001) {
            ambientPlayer.pause()
            return
        }
        fadeOutAnim.restart()
    }

    function shouldAmbientPlay() {
        if (!ambientEnabled) return false
        if (!nav) return true

        // Selector / grid: the shell owns the screen, ambient always plays.
        if (nav.state === "selector" || nav.state === "grid") return true

        if (nav.state === "app_running") {
            // Terminals and the PC desktop are ambient-friendly.
            if (nav.isTerminalWorkspace || nav.isPCWorkspace) return true
            // Kodi / YouTube / Mixxx / Steam own the audio, so we get out of the way.
            return false
        }

        return true
    }

    function updateAmbientPlayback(reason) {
        const wantsPlay = shouldAmbientPlay()
        console.log("[SoundManager] updateAmbientPlayback:", reason,
                    "-> wantsPlay:", wantsPlay, "isPlaying:", isPlaying,
                    "state:", nav ? nav.state : "")

        if (wantsPlay) {
            if (!isPlaying || isFadingOut) {
                // Coming back from an app that silenced us — new random offset.
                if (wantsRandomOnResume) seekRandom()
                wantsRandomOnResume = false
                fadeIn()
            }
        } else if (isPlaying || isFadingIn) {
            wantsRandomOnResume = true
            fadeOut()
        }
    }

    // ---- Nav State / Workspace Watchers ----
    Connections {
        target: nav
        function onStateChanged() {
            if (!nav) return
            if (nav.state === "selector" || nav.state === "grid") {
                soundManager.updateAmbientPlayback("state_return_to_shell")
            } else if (nav.state === "app_running") {
                soundManager.updateAmbientPlayback("state_app_running")
            }
        }
        function onActiveWorkspaceChanged() {
            soundManager.updateAmbientPlayback("workspace_changed")
        }
        function onLaunchingChanged() {
            if (nav && nav.launching && !nav.isPCWorkspace && !nav.isTerminalWorkspace) {
                soundManager.wantsRandomOnResume = true
                soundManager.fadeOut()
            }
        }
    }

    // Reconciler. Every signal-driven path in this shell has at some point missed
    // an edge (see the openApps-is-a-beat-behind class of bug), and a missed edge
    // here means the music is silently dead until the next workspace switch. This
    // costs nothing and guarantees it always comes back.
    Timer {
        interval: 5000
        running: soundManager.ambientEnabled
        repeat: true
        onTriggered: {
            const wantsPlay = soundManager.shouldAmbientPlay()
            if (wantsPlay && !soundManager.isPlaying && !soundManager.isFadingIn)
                soundManager.updateAmbientPlayback("reconcile")
            else if (!wantsPlay && soundManager.isPlaying && !soundManager.isFadingOut)
                soundManager.updateAmbientPlayback("reconcile")
        }
    }

    // ---- UI Sound Effects ----
    SoundEffect {
        id: sfxNavTick
        source: Qt.resolvedUrl("../sounds/nav_tick.wav")
        volume: 0.35
    }

    SoundEffect {
        id: sfxTileFocus
        source: Qt.resolvedUrl("../sounds/tile_focus.wav")
        volume: 0.40
    }

    SoundEffect {
        id: sfxSwitch
        source: Qt.resolvedUrl("../sounds/workspace_switch.wav")
        volume: 0.45
    }

    SoundEffect {
        id: sfxLaunch
        source: Qt.resolvedUrl("../sounds/app_launch.wav")
        volume: 0.50
    }

    SoundEffect {
        id: sfxBack
        source: Qt.resolvedUrl("../sounds/nav_back.wav")
        volume: 0.45
    }

    function playNavTick() { try { sfxNavTick.play() } catch (e) {} }
    function playTileFocus() { try { sfxTileFocus.play() } catch (e) {} }
    function playWorkspaceSwitch() { try { sfxSwitch.play() } catch (e) {} }
    function playLaunch() { try { sfxLaunch.play() } catch (e) {} }
    function playBack() { try { sfxBack.play() } catch (e) {} }

    function togglePlayPause() {
        if (isPlaying) fadeOut()
        else fadeIn()
    }

    function seekToRatio(ratio) {
        if (ambientPlayer.duration <= 0) return
        const clamped = Math.max(0.0, Math.min(1.0, ratio))
        ambientPlayer.setPosition(Math.floor(clamped * ambientPlayer.duration))
    }

    Component.onCompleted: {
        console.log("[SoundManager] Initialized.")
        ambientPlayer.play()
    }
}
