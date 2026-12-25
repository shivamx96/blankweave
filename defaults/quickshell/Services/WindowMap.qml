import QtQuick
import Quickshell.Hyprland
import "FrameModel.js" as Frame

// Where every window is, for miniatures and workspace names. Hyprland's client data is
// a snapshot that Quickshell refreshes on request, so ask once per burst of
// window events and never poll. A resize sends no event; the miniature catches
// up with the next one.
QtObject {
    id: root

    property bool enabled: false
    property var hyprland: Hyprland
    readonly property var events: ["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "pin",
        "fullscreen", "activewindowv2", "workspacev2", "moveworkspacev2", "monitoraddedv2", "monitorremovedv2", "configreloaded"]
    readonly property var rows: {
        if (!enabled || !hyprland.toplevels) return []
        const found = []
        for (const window of hyprland.toplevels.values) {
            const row = Frame.row(String(window.address), window.workspace ? window.workspace.id : 0, window.lastIpcObject)
            if (row) found.push(row)
        }
        return found
    }

    onEnabledChanged: if (enabled) settle.start()
    Component.onCompleted: if (enabled) settle.start()

    // Fires a moment after the first event of a burst, so a steady stream of
    // them cannot hold the refresh back.
    property Timer settle: Timer {
        interval: 80
        onTriggered: root.hyprland.refreshToplevels()
    }
    property Connections listener: Connections {
        target: root.hyprland
        enabled: root.enabled
        function onRawEvent(event) {
            if (root.events.includes(event.name) && !root.settle.running) root.settle.start()
        }
    }
}
