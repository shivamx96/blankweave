pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Components"

// The notification stack for one screen, shown on the focused monitor. It
// takes pointer input and never keyboard focus.
PanelWindow {
    id: root
    required property var modelData
    required property var theme
    required property var center
    // The shell's panel session: every bar panel registers with it.
    required property var panels
    readonly property bool focusedScreen: !Hyprland.focusedMonitor
        || modelData.name === Hyprland.focusedMonitor.name

    readonly property bool wanted: center.popups.length > 0 && focusedScreen
    // An open bar panel must not close when the last notification leaves.
    property OverlayHold hold: OverlayHold { wanted: root.wanted; panels: root.panels }

    screen: modelData
    visible: hold.mapped
    mask: Region { item: stack }
    color: "transparent"
    implicitWidth: theme.notificationWidth
    implicitHeight: Math.max(1, stack.implicitHeight)
    exclusiveZone: 0
    surfaceFormat.opaque: false
    anchors { top: true; right: true }
    margins { top: theme.popupGap; right: theme.barInset }
    WlrLayershell.namespace: "blankweave-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Column {
        id: stack
        width: parent.width
        spacing: root.theme.popupGap
        Repeater {
            model: root.wanted ? root.center.popups : []
            delegate: NotificationCard {
                id: card
                required property var modelData
                width: stack.width
                theme: root.theme
                row: modelData
                iconSource: root.center.iconSource(modelData)
                onHoveredChanged: root.center.hold(modelData.key, hovered)
                Component.onDestruction: root.center.hold(card.row.key, false)
                onActivated: root.center.activate(modelData.key)
                onDismissed: root.center.dismiss(modelData.key)
                onActionPressed: identifier => root.center.invoke(modelData.key, identifier)
            }
        }
    }
}
