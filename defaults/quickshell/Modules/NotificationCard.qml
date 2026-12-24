pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../Components"

// One notification on screen. It draws a primitive row and reports intent;
// NotificationCenter resolves the live notification behind the row's key.
GlassSurface {
    id: root
    required property var theme
    surfaceTheme: theme
    required property var row
    property url iconSource: ""
    readonly property bool hovered: hover.hovered
    readonly property bool critical: row.urgency === "critical"
    readonly property int iconExtent: theme.heroIconSize * 2

    signal activated()
    signal dismissed()
    signal actionPressed(string identifier)

    implicitWidth: theme.notificationWidth
    implicitHeight: content.implicitHeight + theme.spacing("xl") * 2
    radius: theme.notificationRadius
    color: theme.panelSurface
    border.width: theme.borderWidth
    border.color: critical ? theme.critical : (row.urgency === "low" ? theme.outline : theme.outlineStrong)
    Accessible.role: Accessible.Notification
    Accessible.name: row.title + (row.body ? ". " + row.body : "")

    HoverHandler { id: hover }

    // Primary and middle click act and close; secondary click only closes.
    MouseArea {
        objectName: "notificationCardArea"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) root.dismissed()
            else root.activated()
        }
    }

    RowLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.theme.spacing("xl") }
        spacing: root.theme.spacing("xl")

        Item {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: root.iconExtent
            Layout.preferredHeight: root.iconExtent

            Image {
                id: artwork
                anchors.fill: parent
                visible: status === Image.Ready
                source: root.iconSource
                sourceSize.width: root.iconExtent * 2
                sourceSize.height: root.iconExtent * 2
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Text {
                objectName: "notificationCardGlyph"
                visible: !artwork.visible
                anchors.centerIn: parent
                // An activity row brings its own glyph for its state.
                text: root.row.glyph || (root.critical ? "󰂚" : "󰂞")
                color: root.critical || root.row.state === "failed" ? root.theme.critical : root.theme.accentBright
                font.family: root.theme.iconFontFamily
                font.pixelSize: root.theme.heroIconSize
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.spacing("xs")

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.row.appName
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.theme.textMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.microTextSize
            }
            Text {
                objectName: "notificationCardTitle"
                Layout.fillWidth: true
                text: root.row.title
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.textSize
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "notificationCardBody"
                Layout.fillWidth: true
                visible: text !== ""
                text: root.row.body
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                color: root.row.urgency === "low" ? root.theme.textMuted : root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.smallTextSize
            }
            Rectangle {
                objectName: "notificationCardProgress"
                Layout.fillWidth: true
                Layout.topMargin: root.theme.spacing("xs")
                visible: root.row.progress >= 0
                implicitHeight: root.theme.osdBarHeight
                radius: height / 2
                color: root.theme.sliderTrack
                Rectangle {
                    width: parent.width * Math.max(0, root.row.progress) / 100
                    height: parent.height
                    radius: parent.radius
                    color: root.theme.accent
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: root.theme.spacing("xs")
                visible: root.row.actions.length > 0
                spacing: root.theme.spacing("md")
                Repeater {
                    model: root.row.actions
                    delegate: ControlAction {
                        required property var modelData
                        objectName: "notificationAction:" + modelData.identifier
                        theme: root.theme
                        label: modelData.text || modelData.identifier
                        outlined: true
                        onPressed: root.actionPressed(modelData.identifier)
                    }
                }
            }
        }
    }
}
