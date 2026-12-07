import QtQuick
import "PanelNavigation.js" as Navigation

// An inset two-pixel outline plus corner marks: focus changes shape as well as colour.
Item {
    id: root
    required property var theme
    property Item target: parent
    // Match the control's corners; a square control passes 0.
    property real radius: theme.widgetRadius
    readonly property var panel: Navigation.panel(target)
    anchors.fill: parent
    z: 100
    visible: target.activeFocus && (panel ? panel.keyboardMode : target.activeFocus)
    readonly property real innerRadius: Math.max(0, Math.min(radius, height / 2) - 2)
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: root.innerRadius
        color: "transparent"
        border.width: 2
        border.color: (root.theme.focusIndicator || root.theme.text)
    }
    // The marks sit where the top and bottom edges straighten out of the corners.
    Rectangle { x: 2 + root.innerRadius; y: 0; width: 7; height: 4; radius: 1; color: (root.theme.focusIndicator || root.theme.text) }
    Rectangle { x: parent.width - width - 2 - root.innerRadius; y: parent.height - height; width: 7; height: 4; radius: 1; color: (root.theme.focusIndicator || root.theme.text) }
}
