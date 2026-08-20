// BluetoothNotifier.qml — T-057: our own "device connected" toast.
//
// ---- What this replaces, and why it had to be replaced rather than styled ----
//
// The popup the user reported ("hard to remove", off-style) was NOT ours. It
// was `blueman-applet`'s ConnectionNotifier plugin, and the reason it behaved
// so badly is worth writing down because it is not obvious from looking at it:
//
//   - Nothing on this box owns `org.freedesktop.Notifications`. There is no
//     mako/dunst/swaync — the TV shell IS the desktop, and it never needed one.
//   - blueman asks that bus name for its capabilities, gets nothing, and falls
//     back to `_NotificationDialog` (blueman/gui/Notification.py) — a real
//     `Gtk.MessageDialog`, not a notification.
//   - That fallback class takes a `_timeout` argument and **ignores it**. The
//     leading underscore is load-bearing: it never auto-dismisses.
//
// So it was an untimed, unstyled GTK dialog. Both halves of the complaint, one
// cause. Styling it was never an option; it is another process's window.
//
// The suppression is a gsettings key, applied by `system/bluetooth-notify.sh`
// and NOT by this file — see that script. It disables the ConnectionNotifier
// plugin only, deliberately leaving blueman's AuthAgent alone, because that
// agent is what answers a PIN prompt during pairing (see T-048's closing note
// on why nothing pairs a new device without one).
//
// ---- Why a per-device watcher and not a poll ----
//
// `Quickshell.Bluetooth` is a live DBus view of BlueZ — no `bluetoothctl`, no
// timer. CLAUDE.md's rule about not shelling out is about the nav path, but the
// reason behind it (two cores, ~54ms a call) applies just as much to something
// that would otherwise wake up forever to notice an event that has its own
// signal.

import QtQuick
import Quickshell
import Quickshell.Bluetooth

Item {
    id: root

    // Emitted with the finished line of text. shell.qml routes it to the same
    // Notice instance the VPN uses — the ticket asked for one toast vocabulary,
    // not a second one that happens to look similar.
    signal notice(string text)

    // ---- The startup burst ----
    //
    // Every already-connected device fires `connectedChanged` as its delegate
    // is built, and a Quickshell config reload rebuilds all of them. Without
    // this the user gets a toast per paired device every time a QML file is
    // saved, which is both wrong and the most annoying possible way to be
    // wrong. Nothing is announced until the model has settled.
    property bool armed: false
    Timer {
        interval: 3000
        running: true
        repeat: false
        onTriggered: root.armed = true
    }

    // ---- Why a connect is TWO code paths and a disconnect is one ----
    //
    // OBSERVED on hardware 2026-08-20: a disconnect fires `onConnectedChanged`
    // and toasts correctly. A reconnect of the same device fired NOTHING — the
    // device really did reconnect (`bluetoothctl` said so and `settings.sh get
    // bluetooth` agreed), and no handler ran.
    //
    // INFERRED, not proven: BlueZ replaces the device object on reconnect, the
    // Instantiator tears the delegate down and builds a new one, and that new
    // delegate is born with `connected` already true — so there is no change to
    // signal. The reason this is inference rather than fact is that
    // `log.qslog` DEDUPES IDENTICAL LINES (CLAUDE.md says so, and it is easy to
    // forget when reading a log rather than counting keypresses): the
    // "delegate created" trace for a rebuild is character-for-character
    // identical to the one from startup, so a rebuild leaves no new line and
    // cannot be told apart from no rebuild at all. If you need certainty,
    // instrument with a monotonically increasing counter in the line.
    //
    // Either way the handling is the same and covers both: announce on the
    // CHANGE, and also on ARRIVAL-already-connected. The debounce below is what
    // stops the two paths double-toasting if both happen to fire.

    // address -> timestamp of the last notice for that device. A rebuild can
    // deliver a destroy and a create within the same frame, and BlueZ can
    // settle a connection in two steps; without this one physical connect could
    // put two identical toasts up back to back.
    property var lastAnnounced: ({})
    readonly property int debounceMs: 1500

    function announce(address, text) {
        if (!armed) return
        const now = Date.now()
        const key = address || text
        const prev = lastAnnounced[key]
        if (prev !== undefined && (now - prev) < debounceMs) return
        // Reassigned wholesale rather than mutated in place: a JS object held in
        // a `property var` does not notify on key writes, and a silent
        // half-update is not worth the shortcut.
        const next = Object.assign({}, lastAnnounced)
        next[key] = now
        lastAnnounced = next
        root.notice(text)
    }

    Instantiator {
        model: Bluetooth.devices

        delegate: QtObject {
            id: watcher
            required property var modelData

            // Mirrored rather than read through at emit time: by the moment the
            // handler runs on a DISCONNECT the device may already be gone from
            // the model, and `modelData.name` reads as empty. Captured here it
            // is whatever the device was called while it was still connected.
            readonly property string label: {
                if (!modelData) return "Bluetooth device"
                return modelData.deviceName || modelData.name || modelData.address
                       || "Bluetooth device"
            }

            readonly property string addr: modelData ? modelData.address : ""

            readonly property bool connected: modelData ? modelData.connected : false

            // Path 1: the object survives and its property moves. Every
            // disconnect, and a connect BlueZ chose not to rebuild for.
            //
            // Battery is deliberately not in the text. It is not available on
            // every device, and on the ones that report it it arrives a beat
            // AFTER the connection — reading it here would print "0%" more
            // often than a real number. The util page is where you go for that.
            onConnectedChanged: {
                root.announce(addr, label + (connected ? " — connected" : " — disconnected"))
            }

            // Path 2: the object is new and already connected — the reconnect
            // case described above. Not gated on `connected` having changed,
            // because for this delegate it never did; it started that way.
            Component.onCompleted: {
                if (connected) root.announce(addr, label + " — connected")
            }
        }
    }
}
