import QtQuick
import "PanelNavigation.js" as Navigation
import QtQuick.Controls.Basic

Slider {
    id: root
    Keys.onPressed: event => {
        if (Navigation.route(root, event)) return
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) { pressed = true; event.accepted = true }
    }
    Keys.onReleased: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) { pressed = false; event.accepted = true }
    }
    FocusRing { theme: root.theme }

    required property var theme

    // High contrast replaces the theme palette: its outlineStrong equals text,
    // so use a mid-grey track to retain a visible filled/unfilled boundary.
    readonly property color trackColor: root.theme.sliderTrack || root.theme.outlineStrong

    readonly property color fillColor: root.theme.accent

    implicitHeight: 28
    hoverEnabled: true

    background: Item {
        x: root.leftPadding
        implicitWidth: 180
        implicitHeight: 6
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.availableWidth
        height: implicitHeight

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.trackColor
        }

        Rectangle {
            width: Math.max(height, root.visualPosition * parent.width)
            height: parent.height
            radius: height / 2
            color: root.fillColor
        }
    }

    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: root.topPadding + root.availableHeight / 2 - height / 2
        implicitWidth: root.pressed ? 18 : 16
        implicitHeight: implicitWidth
        radius: width / 2
        color: root.fillColor
        // A halo on hover, so the knob reads as grabbable without moving.
        border.width: root.hovered || root.pressed ? 4 : 0
        border.color: Qt.rgba(root.fillColor.r, root.fillColor.g, root.fillColor.b, 0.28)

        Behavior on implicitWidth {
            NumberAnimation { duration: Math.round(root.theme.motionDuration * 100 / 150) }
        }
    }
}
