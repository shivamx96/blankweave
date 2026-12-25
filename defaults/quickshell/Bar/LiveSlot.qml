import QtQuick
import "../Components"

// The one place the frame speaks up. Empty while all is well; otherwise a pill
// naming the single most important thing, and a click opens its panel.
Item {
    id: root

    required property var theme
    // {source, live, level} from FrameModel.pick, or null.
    property var entry: null
    // The last entry stays drawn while the pill fades out.
    property var shown: null
    readonly property bool filled: entry !== null
    readonly property real progress: shown && shown.live.progress >= 0 ? shown.live.progress : -1
    readonly property color levelColor: !shown ? theme.text : shown.level === "critical" ? theme.critical
        : shown.level === "warning" ? theme.warning : theme.accentBright
    signal activated

    onEntryChanged: if (entry) shown = entry
    Component.onCompleted: if (entry) shown = entry

    implicitWidth: filled ? pill.implicitWidth : 0

    Rectangle {
        id: pill
        objectName: "frameLivePill"
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: content.implicitWidth + root.theme.spacing("xl") * 2
        width: implicitWidth
        height: root.theme.widgetHeight - 4
        radius: height / 2
        color: root.theme.surfaceRaised
        border.width: root.theme.borderWidth
        border.color: root.theme.outline
        opacity: root.filled ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: root.theme.spacing("sm")

            RingGauge {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.progress >= 0
                theme: root.theme
                size: 14
                value: root.progress
                fillColor: root.levelColor
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.progress < 0
                width: 7; height: 7; radius: 3.5
                color: root.levelColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 240)
                text: root.shown ? root.shown.live.text : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.smallTextSize
                font.weight: Font.Medium
            }
            // Outside the elided title, so a long one never hides the figure.
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: root.shown && root.shown.live.suffix ? root.shown.live.suffix.trim() : ""
                textFormat: Text.PlainText
                color: root.theme.textMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.smallTextSize
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: root.filled
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: root.shown ? root.shown.live.text : ""
            onClicked: root.activated()
        }
    }
}
