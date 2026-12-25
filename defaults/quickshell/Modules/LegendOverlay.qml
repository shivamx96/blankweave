import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Components"

// The shortcut legend on the screen it opened for: centred, above everything,
// and inert. It takes no keyboard focus and no pointer input, so the chord or
// the drag the user goes on to make reaches the desktop untouched.
PanelWindow {
    id: root
    required property var modelData
    required property var theme
    required property var legend
    // The shell's panel session; a fixture may leave it out.
    property var panels: null
    readonly property bool wanted: legend.open && modelData.name === legend.screenName
    // An open bar panel must not close when the legend leaves.
    property OverlayHold hold: OverlayHold { wanted: root.wanted; panels: root.panels }
    readonly property int margin: theme.spacing("content")
    readonly property real roomWidth: Math.max(1, modelData.width - margin * 2)
    readonly property real roomHeight: Math.max(1, modelData.height - margin * 2)
    // A small screen or a large text size gets fewer columns, then a smaller sheet.
    readonly property real fit: Math.min(1, roomWidth / Math.max(1, card.implicitWidth), roomHeight / Math.max(1, card.implicitHeight))

    screen: modelData
    visible: hold.mapped
    color: "transparent"
    implicitWidth: Math.ceil(card.implicitWidth * fit)
    implicitHeight: Math.ceil(card.implicitHeight * fit)
    exclusiveZone: 0
    surfaceFormat.opaque: false
    // Unanchored surfaces are centred.
    mask: Region { }
    WlrLayershell.namespace: "blankweave-legend"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    LegendCard {
        id: card
        visible: root.wanted
        theme: root.theme
        sections: root.legend.sections
        columns: Math.max(1, Math.min(3, Math.floor((root.roomWidth - pad * 2 + theme.spacing("content")) / (columnWidth + theme.spacing("content")))))
        width: implicitWidth
        height: implicitHeight
        scale: root.fit
        transformOrigin: Item.TopLeft
    }
}
