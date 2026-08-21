// OnScreenKeyboard.qml — arrow-key text entry for the couch.
//
// Exists for exactly one job so far: typing a Wi-Fi password on a box whose
// only input is a Rii remote's D-pad. Before this, joining a new secured
// network was impossible from the sofa — `nmcli device wifi connect` with no
// password exits 0 having done nothing, so the row was a button that silently
// failed (see settings.sh's `connect`).
//
// ---- The password is shown in clear, deliberately ----
// The user asked for it and it is the right call here. Dots are a shoulder-
// surfing defence, and the threat model of a living-room TV is "I cannot tell
// whether I fumbled a character with a D-pad and will now get a wrong-password
// error 20 seconds later". Correctness beats concealment on this box.
//
// ---- Input ----
// It does NOT take Qt focus. The bar owns the keyboard grab system-wide, so
// keys arrive by call — `handleKey(key)` — exactly like the rest of the util
// page. Nothing here should ever call forceActiveFocus().

import QtQuick
import "root:/"

Item {
    id: kb

    // What has been typed so far.
    property string text: ""

    // Shown above the keys, e.g. the SSID being joined.
    property string prompt: ""

    signal accepted(string value)
    signal cancelled()

    // ---- Layout ----
    // Rows of key labels. The last row is the function row and is built
    // separately so its keys can be wider than one cell.
    readonly property var lettersLower: [
        "1234567890",
        "qwertyuiop",
        "asdfghjkl",
        "zxcvbnm"
    ]
    readonly property var lettersUpper: [
        "!@#$%^&*()",
        "QWERTYUIOP",
        "ASDFGHJKL",
        "ZXCVBNM"
    ]
    readonly property var symbols: [
        "1234567890",
        "-_=+[]{}\\|",
        ";:'\",.<>/?",
        "`~£€¥§±"
    ]

    property bool shifted: false
    property bool symbolMode: false

    readonly property var rowsModel: symbolMode ? symbols
                                    : (shifted ? lettersUpper : lettersLower)

    // The function row, as objects so a key can be wide and carry an action.
    // What the accept key says. It was hardcoded to "connect" when Wi-Fi was
    // the only caller; T-048 made this keyboard rename bluetooth devices too,
    // and a rename that offers you "connect" is exactly the "feedback isn't
    // good" the user reopened that ticket for.
    property string doneLabel: "connect"

    readonly property var funcRow: [
        { id: "shift",  label: kb.symbolMode ? "abc" : (kb.shifted ? "ABC" : "abc"), span: 1.4 },
        { id: "sym",    label: kb.symbolMode ? "123" : "#+=",                        span: 1.4 },
        { id: "space",  label: "space",                                              span: 3.0 },
        { id: "back",   label: "delete",                                             span: 1.8 },
        { id: "done",   label: kb.doneLabel,                                          span: 2.0 },
        { id: "cancel", label: "cancel",                                             span: 1.6 }
    ]

    // ---- Cursor ----
    // row == rowsModel.length is the function row.
    property int row: 1
    property int col: 0

    readonly property int rowCount: rowsModel.length + 1
    function colsIn(r) {
        return (r >= rowsModel.length) ? funcRow.length : rowsModel[r].length
    }

    function clampCol() { col = Math.max(0, Math.min(colsIn(row) - 1, col)) }

    function handleKey(key) {
        if (key === Qt.Key_Left)       { col = Math.max(0, col - 1) }
        else if (key === Qt.Key_Right) { col = Math.min(colsIn(row) - 1, col + 1) }
        else if (key === Qt.Key_Up) {
            if (row > 0) {
                // Keep the horizontal position PROPORTIONAL when moving between
                // rows of different lengths, rather than clamping to the end.
                // Clamping walks the cursor to the right edge as you go up
                // through the shorter rows, which feels like drift.
                const frac = colsIn(row) > 1 ? col / (colsIn(row) - 1) : 0
                row--
                col = Math.round(frac * Math.max(0, colsIn(row) - 1))
            }
        }
        else if (key === Qt.Key_Down) {
            if (row < rowCount - 1) {
                const frac = colsIn(row) > 1 ? col / (colsIn(row) - 1) : 0
                row++
                col = Math.round(frac * Math.max(0, colsIn(row) - 1))
            }
        }
        else if (key === Qt.Key_Backspace) { kb.text = kb.text.slice(0, -1) }
        else if (key === Qt.Key_Escape)    { kb.cancelled() }
        else if (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space) {
            press()
        }
    }

    function press() {
        if (row < rowsModel.length) {
            kb.text += rowsModel[row].charAt(col)
            // One-shot shift, like a phone keyboard. Sticky shift is a state
            // you forget you are in and then mistype the whole password.
            if (shifted) shifted = false
            return
        }
        const f = funcRow[col]
        if (!f) return
        switch (f.id) {
        case "shift":  shifted = !shifted; symbolMode = false; break
        case "sym":    symbolMode = !symbolMode; shifted = false; break
        case "space":  kb.text += " "; break
        case "back":   kb.text = kb.text.slice(0, -1); break
        case "done":   kb.accepted(kb.text); break
        case "cancel": kb.cancelled(); break
        }
    }

    function reset() {
        text = ""; row = 1; col = 0; shifted = false; symbolMode = false
    }

    // Switching between letters and symbols changes row lengths under the
    // cursor, so it has to be pulled back in bounds.
    onRowsModelChanged: clampCol()

    // ------------------------------------------------------------------ UI --

    readonly property real keyH: Theme.sf(96)
    readonly property real keyGap: Theme.sf(12)
    readonly property real cellW: (width - 9 * keyGap) / 10

    implicitHeight: Theme.sf(120) + rowCount * (keyH + keyGap)

    // Field
    Rectangle {
        id: field
        width: parent.width
        height: Theme.sf(104)
        radius: Theme.sf(24)
        color: Qt.rgba(0.027, 0.035, 0.031, 0.62)
        border.width: Math.max(1, Theme.sf(2))
        border.color: Qt.rgba(0.831, 0.773, 0.663, 0.40)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Theme.sf(28)
            text: kb.prompt
            color: Theme.boneDim
            font.family: Theme.fontMono
            font.pixelSize: Theme.sf(32)
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Theme.sf(28)
            anchors.left: parent.left
            anchors.leftMargin: Theme.sf(28) + Theme.sf(360)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            // In clear — see the header.
            text: kb.text.length ? kb.text : "…"
            color: kb.text.length ? Theme.bone : Theme.boneDim
            font.family: Theme.fontMono
            font.pixelSize: Theme.sf(40)
        }
    }

    // Character rows
    //
    // Each row is its own delegate with an id, and the keys inside reference
    // that id rather than walking `parent.parent`. The parent chain here is
    // Repeater -> Item -> Rectangle -> Text and it silently resolves to the
    // wrong object as soon as anything is nested one level differently.
    Repeater {
        model: kb.rowsModel.length

        delegate: Item {
            id: kbRow
            required property int index
            readonly property string chars: kb.rowsModel[index] || ""

            y: Theme.sf(120) + index * (kb.keyH + kb.keyGap)
            width: kb.width
            height: kb.keyH

            // Rows shorter than ten keys are centred, so the keyboard keeps a
            // keyboard's shape instead of ragging left.
            readonly property real rowW: chars.length * (kb.cellW + kb.keyGap) - kb.keyGap
            readonly property real originX: (kb.width - rowW) / 2

            Repeater {
                model: kbRow.chars.length

                delegate: Rectangle {
                    id: keyCell
                    required property int index

                    readonly property bool here: kb.row === kbRow.index && kb.col === index
                    readonly property string glyph: kbRow.chars.charAt(index)

                    width: kb.cellW
                    height: kb.keyH
                    x: kbRow.originX + index * (kb.cellW + kb.keyGap)
                    radius: Theme.sf(18)

                    color: here ? Qt.rgba(0.741, 0.718, 0.420, 0.42)
                                : Qt.rgba(0.831, 0.773, 0.663, 0.09)
                    border.width: Math.max(1, Theme.sf(2))
                    border.color: here ? Qt.rgba(0.88, 0.84, 0.48, 0.55)
                                       : Qt.rgba(0.925, 0.906, 0.863, 0.16)
                    Behavior on color { ColorAnimation { duration: 90 } }

                    Text {
                        anchors.centerIn: parent
                        text: keyCell.glyph
                        color: Theme.bone
                        font.family: Theme.fontPrimary
                        font.pixelSize: Theme.sf(42)
                        font.weight: keyCell.here ? Font.Bold : Font.Normal
                    }
                }
            }
        }
    }

    // Function row
    Item {
        id: funcRowItem
        y: Theme.sf(120) + kb.rowsModel.length * (kb.keyH + kb.keyGap)
        width: kb.width
        height: kb.keyH

        readonly property real totalSpan: {
            let t = 0
            for (const f of kb.funcRow) t += f.span
            return t
        }
        readonly property real unit:
            (kb.width - (kb.funcRow.length - 1) * kb.keyGap) / totalSpan

        Repeater {
            model: kb.funcRow.length

            delegate: Rectangle {
                id: funcKey
                required property int index
                readonly property var spec: kb.funcRow[index]
                readonly property bool here: kb.row === kb.rowsModel.length && kb.col === index

                readonly property real xOff: {
                    let x = 0
                    for (let i = 0; i < index; i++) {
                        x += kb.funcRow[i].span * funcRowItem.unit + kb.keyGap
                    }
                    return x
                }

                x: xOff
                width: spec.span * funcRowItem.unit
                height: kb.keyH
                radius: Theme.sf(18)

                readonly property bool affirmative: spec.id === "done"

                color: here
                    ? (affirmative ? Qt.rgba(0.29, 0.87, 0.50, 0.34)
                                   : Qt.rgba(0.741, 0.718, 0.420, 0.42))
                    : Qt.rgba(0.831, 0.773, 0.663, 0.09)
                border.width: Math.max(1, Theme.sf(2))
                border.color: here ? Qt.rgba(0.88, 0.84, 0.48, 0.55)
                                   : Qt.rgba(0.925, 0.906, 0.863, 0.16)
                Behavior on color { ColorAnimation { duration: 90 } }

                Text {
                    anchors.centerIn: parent
                    text: funcKey.spec.label
                    color: funcKey.affirmative ? Theme.green : Theme.bone
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.sf(34)
                    font.weight: funcKey.here ? Font.Bold : Font.Normal
                }
            }
        }
    }
}
