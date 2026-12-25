import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// The plain background behind a working view: it covers the wallpaper while the
// display's workspace has windows, and leaves it alone when it has none. It
// stays mapped and takes no input.
PanelWindow {
    id: root

    required property var modelData
    required property var theme
    readonly property var monitor: Hyprland.monitorFor(modelData)
    readonly property bool occupied: Boolean(monitor && monitor.activeWorkspace
        && monitor.activeWorkspace.toplevels
        && monitor.activeWorkspace.toplevels.values.length > 0)

    screen: modelData
    color: "transparent"
    surfaceFormat.opaque: false
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    mask: Region { }
    WlrLayershell.namespace: "blankweave-canvas"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: root.theme.canvas
        opacity: root.occupied ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }
    }
}
