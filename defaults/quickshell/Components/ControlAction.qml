import QtQuick
import QtQuick.Layouts

Item {
    id: root

    required property var theme
    property string icon: ""
    property string label: ""
    property bool active: false
    property bool attention: false
    // A button standing alone on a surface, outside a panel's action row,
    // needs an edge at rest to read as one.
    property bool outlined: false

    signal pressed

    Layout.fillWidth: true
    Layout.preferredHeight: Math.max(30, content.implicitHeight + root.theme.spacing("xs") * 2)
    opacity: enabled ? 1 : 0.45

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: 7

        Text {
            visible: root.icon !== ""
            text: root.icon
            color: root.attention
                ? root.theme.critical
                : (root.active ? root.theme.accentBright : root.theme.text)
            font.family: root.theme.iconFontFamily
            font.pixelSize: root.theme.iconSize
            renderType: Text.NativeRendering
        }

        Text {
            text: root.label
            color: root.attention ? root.theme.critical : root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.smallTextSize
            font.weight: Font.Medium
            renderType: Text.NativeRendering
        }
    }

    Rectangle {
        z: -1
        anchors.fill: parent
        radius: Math.min(root.theme.widgetRadius, height / 2)
        color: actionMouse.pressed ? root.theme.surfacePressed
            : actionMouse.containsMouse ? root.theme.surfaceHover
            : root.active ? root.theme.accentSurface
            : root.theme.stateFillClear
        border.width: root.outlined ? root.theme.borderWidth : 0
        // Never drawn at zero width; no theme read, so a bare fixture theme works.
        border.color: root.outlined ? root.theme.outlineStrong : "transparent"

        Behavior on color {
            ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing }
        }
    }

    ControlMouseArea {
        theme: root.theme
        accessibleName: root.label
        id: actionMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.pressed()
    }
}
