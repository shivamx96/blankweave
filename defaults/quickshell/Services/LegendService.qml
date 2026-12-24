import QtQuick
import Quickshell
import Quickshell.Io
import "LegendModel.js" as Model

// Feeds the legend the shortcut catalog and the compositor's live bindings, so
// it shows the keys that work now, including ones changed in Settings. Both
// are read at start and again on each show; nothing is polled.
LegendState {
    id: root

    readonly property string catalogPath: Quickshell.env("HOME") + "/.local/share/blankweave/shell/shortcut-catalog.json"
    // Unchanged output must not rebuild a legend that is on screen.
    property string bindsText: ""

    function refresh() {
        catalogFile.reload()
        if (!reader.running) reader.running = true
    }

    property FileView catalogFile: FileView {
        path: root.catalogPath
        printErrors: false
        onLoaded: {
            const next = Model.parseList(text())
            if (JSON.stringify(next) !== JSON.stringify(root.catalog)) root.catalog = next
        }
    }

    property Process reader: Process {
        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.bindsText) return
                root.bindsText = text
                root.binds = Model.parseList(text)
            }
        }
    }

    Component.onCompleted: refresh()
}
