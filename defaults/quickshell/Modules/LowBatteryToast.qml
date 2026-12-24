import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Components"

PanelWindow {
    id: root
    required property var modelData
    required property var theme
    required property var power
    readonly property var warning: power.lowBattery
    readonly property bool focusedScreen: !Hyprland.focusedMonitor
        || modelData.name === Hyprland.focusedMonitor.name
    // The shell's panel session; a fixture may leave it out.
    property var panels: null
    readonly property bool wanted: warning.warningLevel > 0 && focusedScreen
    // An open bar panel must not close when the warning leaves.
    property OverlayHold hold: OverlayHold { wanted: root.wanted; panels: root.panels }

    screen: modelData
    visible: hold.mapped
    // A held surface draws nothing and passes the pointer through.
    mask: Region { width: root.wanted ? root.width : 0; height: root.wanted ? root.height : 0 }
    color: "transparent"
    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    exclusiveZone: 0
    surfaceFormat.opaque: false
    anchors.bottom: true
    margins.bottom: theme.spacing("page")
    WlrLayershell.namespace: "blankweave-low-battery"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    LowBatteryCard {
        id: card
        anchors.fill: parent
        visible: root.wanted
        theme: root.theme
        power: root.power
    }
}
