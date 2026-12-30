pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import "../Services/FrameModel.js" as Frame
import "../Services/Workspaces.js" as Workspaces

// What is on this display, then every workspace in number order. The miniature
// has a fixed slot, so only the highlight moves when the focus changes.
Item {
    id: root

    required property var bar
    required property var theme

    readonly property var monitor: bar.hyprlandMonitor
    readonly property var workspace: monitor ? monitor.activeWorkspace : null
    readonly property int activeId: workspace ? workspace.id : 0
    readonly property var contexts: bar.shell.contexts || null
    readonly property bool pointed: hover.hovered
    readonly property var names: {
        const labels = {}
        if (contexts) {
            for (const id of bar.workspaceIds) {
                const label = contexts.label(id)
                if (label.kind !== "number") labels[id] = label
            }
        }
        return labels
    }
    // The screen's own shape. Windows beyond its edges shrink to fit the slot,
    // because a wider miniature would push the numbers along.
    readonly property int mapHeight: 14
    readonly property int mapWidth: bar.screen && bar.screen.height > 0
        ? Math.round(mapHeight * bar.screen.width / bar.screen.height) : 25
    readonly property int numberWidth: 24
    readonly property int nameCount: Object.keys(names).length
    readonly property real buttonSpace: bar.centerSpan.x - x - theme.spacing("section") - mapWidth - row.spacing
    readonly property int namedButtonLimit: Math.floor((buttonSpace - (bar.workspaceIds.length - nameCount) * numberWidth)
        / Math.max(1, nameCount))
    // On smaller screens or with many names, show just the active name after the numbers.
    readonly property bool spelled: bar.width >= 1600 && nameCount <= 4
    readonly property var detail: {
        if (!workspace) return null
        if (activeId < 1 || activeId > 10)
            return { text: workspace.name || "Workspace " + activeId, kind: "number" }
        return spelled ? null : names[activeId] || null
    }
    readonly property string focusedAddress: bar.shell.activeWindow ? bar.shell.activeWindow.focusedAddress : ""
    readonly property var map: Frame.miniature((bar.shell.windowMap ? bar.shell.windowMap.rows : [])
        .filter(window => window.workspace === activeId), bar.screen, mapHeight, mapWidth)

    implicitWidth: row.implicitWidth
    function keyLabel(id) { return id === 10 ? "0" : String(id) }

    HoverHandler { id: hover }
    // The miniature and the trailing name, on either side of the buttons, open
    // the same overview as the active one.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.bar.toggleContexts()
    }

    Row {
        id: row
        height: parent.height
        spacing: root.theme.spacing("md")

        // An empty workspace is an empty screen, so the slot never looks missing.
        Rectangle {
            id: miniature
            objectName: "frameMiniature"
            anchors.verticalCenter: parent.verticalCenter
            width: root.mapWidth
            height: root.mapHeight
            radius: 2
            color: "transparent"
            border.width: root.map.windows.length > 0 ? 0 : 1
            border.color: root.theme.outlineStrong

            Repeater {
                model: root.map.windows
                Rectangle {
                    required property var modelData
                    readonly property bool focused: root.focusedAddress !== "" && modelData.address === root.focusedAddress
                    // The focused window is filled and the rest are outlines, a
                    // pixel apart. Accent is left to the active workspace.
                    x: modelData.x; y: modelData.y
                    width: Math.max(2, modelData.width - 1); height: Math.max(2, modelData.height - 1)
                    radius: 2
                    color: focused ? root.theme.textMuted : root.theme.canvas
                    border.width: 1
                    border.color: root.theme.textMuted
                }
            }
        }
        Row {
            id: buttons
            objectName: "frameWorkspaces"
            height: parent.height

            Repeater {
                model: root.bar.workspaceIds
                Item {
                    id: place
                    required property int modelData
                    readonly property bool selected: modelData === root.activeId
                    readonly property bool used: root.contexts && root.contexts.workspaces.some(item =>
                        item.id === place.modelData && item.occupied)
                    readonly property var name: root.spelled ? root.names[modelData] || null : null
                    readonly property int padding: 8
                    width: name ? Math.ceil(label.x + label.width) + padding : root.numberWidth
                    height: parent.height

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width; height: root.theme.widgetHeight - 6
                        radius: root.theme.widgetRadius
                        color: place.selected ? root.theme.accentBright : mouse.pressed ? root.theme.surfacePressed
                            : mouse.containsMouse ? root.theme.surfaceHover : root.theme.stateFillClear
                        Behavior on color { ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }
                    }
                    Text {
                        id: number
                        objectName: "frameNumber"
                        x: place.name ? place.padding : (parent.width - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.keyLabel(place.modelData)
                        color: place.selected ? root.theme.canvas
                            : place.used && !place.name ? root.theme.text : root.theme.textMuted
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.smallTextSize
                        font.weight: place.used && !place.name ? Font.DemiBold : Font.Normal
                    }
                    Text {
                        id: label
                        objectName: place.selected && place.name ? "frameName" : ""
                        visible: place.name !== null
                        x: place.padding + number.width + 5
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, Math.min(implicitWidth, 110, root.namedButtonLimit - x - place.padding))
                        text: place.name ? place.name.text : ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: place.selected ? root.theme.canvas
                            : place.name && place.name.kind === "suggested" ? root.theme.textMuted : root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.smallTextSize
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (place.selected) root.bar.toggleContexts()
                            else Hyprland.dispatch(Workspaces.summon(place.modelData, false, 0, Hyprland.usingLua))
                        }
                    }
                }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            objectName: visible ? "frameName" : ""
            visible: root.detail !== null
            width: Math.max(0, Math.min(implicitWidth, 200, root.buttonSpace - buttons.width - row.spacing))
            text: root.detail ? root.detail.text : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.detail && root.detail.kind === "suggested" ? root.theme.textMuted : root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.textSize
            font.weight: Font.DemiBold
        }
    }
}
