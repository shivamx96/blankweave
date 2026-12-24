import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Components"
PanelWindow {
    id: root
    required property var modelData
    required property var theme
    required property var feedback
    // The shell's panel session; a fixture may leave it out.
    property var panels: null
    readonly property bool wanted: feedback.visible && modelData.name === feedback.screenName
    // An open bar panel must not close when the feedback fades.
    property OverlayHold hold: OverlayHold { wanted: root.wanted; panels: root.panels }
    screen: modelData
    visible: hold.mapped
    color: "transparent"
    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    exclusiveZone: 0
    surfaceFormat.opaque: false
    anchors.bottom: true
    margins.bottom: theme.spacing("page")
    mask: Region { }
    WlrLayershell.namespace: "blankweave-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    OsdCard { id: card; anchors.fill: parent; visible: root.wanted; theme: root.theme; feedback: root.feedback }
}
