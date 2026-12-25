pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import "../Services/FrameModel.js" as Frame
import "../Services/Workspaces.js" as Workspaces

// Where you are: this display's workspace, a miniature of its windows, and the
// other workspaces that have some. Pointing at it offers the empty ones too.
Item {
    id: root

    required property var bar
    required property var theme

    readonly property var monitor: bar.hyprlandMonitor
    readonly property var workspace: monitor ? monitor.activeWorkspace : null
    readonly property int activeId: workspace ? workspace.id : 0
    readonly property string activeName: !workspace ? ""
        : workspace.name && workspace.name !== String(activeId) ? workspace.name : "Workspace " + activeId
    readonly property string focusedAddress: bar.shell.activeWindow ? bar.shell.activeWindow.focusedAddress : ""
    readonly property var places: Frame.places((Hyprland.workspaces ? Hyprland.workspaces.values : []).map(item => ({
        "id": item.id, "monitor": item.monitor ? String(item.monitor.name || "") : "",
        "occupied": Boolean(item.toplevels && item.toplevels.values.length > 0)
    })), String((bar.screen && bar.screen.name) || ""), activeId)
    readonly property var map: Frame.miniature((bar.shell.windowMap ? bar.shell.windowMap.rows : [])
        .filter(window => window.workspace === activeId), bar.screen, 14, 120)

    implicitWidth: row.implicitWidth

    HoverHandler { id: hover }

    Row {
        id: row
        height: parent.height
        spacing: root.theme.spacing("md")

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 6; height: 6; radius: 3
            color: root.theme.accentBright
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 200)
            text: root.activeName
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.textSize
            font.weight: Font.DemiBold
        }
        Item {
            id: miniature
            objectName: "frameMiniature"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.map.windows.length > 0
            width: root.map.width
            height: 14

            Repeater {
                model: root.map.windows
                Rectangle {
                    required property var modelData
                    readonly property bool focused: root.focusedAddress !== "" && modelData.address === root.focusedAddress
                    // The focused window is filled and the rest are outlines, so
                    // colour is not the only difference. A pixel between them.
                    x: modelData.x; y: modelData.y
                    width: Math.max(2, modelData.width - 1); height: Math.max(2, modelData.height - 1)
                    radius: 2
                    color: focused ? root.theme.accentBright : root.theme.canvas
                    border.width: 1
                    border.color: focused ? root.theme.accentBright : root.theme.textMuted
                }
            }
        }
        Row {
            height: parent.height

            Repeater {
                model: hover.hovered ? root.places.used.concat(root.places.empty) : root.places.used
                Item {
                    id: place
                    required property int modelData
                    readonly property bool used: root.places.used.includes(modelData)
                    width: 24; height: parent.height

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width; height: root.theme.widgetHeight - 6
                        radius: root.theme.widgetRadius
                        color: mouse.pressed ? root.theme.surfacePressed : mouse.containsMouse ? root.theme.surfaceHover : root.theme.stateFillClear
                        Behavior on color { ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: place.modelData === 10 ? "0" : String(place.modelData)
                        color: place.used ? root.theme.text : root.theme.textMuted
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.smallTextSize
                        font.weight: place.used ? Font.DemiBold : Font.Normal
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.bar.showTooltip(place, "Workspace " + place.modelData + (place.used ? "" : " · empty"))
                        onExited: root.bar.hideTooltip(place)
                        onClicked: Hyprland.dispatch(Workspaces.summon(place.modelData, false, 0, Hyprland.usingLua))
                    }
                    Component.onDestruction: root.bar.hideTooltip(place)
                }
            }
        }
    }
}
