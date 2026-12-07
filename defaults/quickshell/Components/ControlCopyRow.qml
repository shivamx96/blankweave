import QtQuick
import QtQuick.Layouts
import Quickshell

RowLayout {
    id: root

    required property var theme
    property string label: ""
    property string value: ""
    property string copyText: value
    property bool copied: false

    Layout.fillWidth: true
    Layout.preferredHeight: 25
    spacing: root.theme.spacing("md")

    Text {
        Layout.preferredWidth: Math.round(82 * (root.theme.textScale || 1))
        text: root.label
        color: root.theme.textMuted
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.microTextSize
        renderType: Text.NativeRendering
    }

    Text {
        Layout.fillWidth: true
        text: root.value || "--"
        color: root.copyText ? root.theme.text : root.theme.textMuted
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideMiddle
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.microTextSize
        font.weight: Font.DemiBold
        renderType: Text.NativeRendering
    }

    Item {
        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        opacity: root.copyText ? 1 : 0.35

        Text {
            anchors.centerIn: parent
            text: root.copied ? "󰄬" : "󰆏"
            color: root.copied ? root.theme.success : root.theme.textMuted
            font.family: root.theme.iconFontFamily
            font.pixelSize: root.theme.iconSize
            renderType: Text.NativeRendering
        }

        Rectangle {
            z: -1
            anchors.fill: parent
            radius: Math.min(root.theme.widgetRadius, height / 2)
            color: copyMouse.containsMouse ? root.theme.surfaceHover : root.theme.stateFillClear

            Behavior on color { ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }
        }

        ControlMouseArea {
            theme: root.theme
            accessibleName: "Copy " + root.label
            id: copyMouse
            anchors.fill: parent
            enabled: root.copyText !== ""
            hoverEnabled: enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                Quickshell.clipboardText = root.copyText
                root.copied = true
                copiedTimer.restart()
            }
        }
    }

    Timer {
        id: copiedTimer
        interval: 1400
        onTriggered: root.copied = false
    }
}
