import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland

Item {
    id: root

    required property var bar
    required property var theme

    // Each bar starts with the 1-5 placeholders and adds existing ids 6-10
    // on its own monitor (or with no monitor name), omitting any workspace
    // assigned to another monitor whether visible or not, and ids outside 1-10.
    // Super+N or a click pulls a workspace over from elsewhere, and
    // clicking the one already showing here sends it on to the next monitor.
    readonly property var workspaceIds: {
        const ids = [1, 2, 3, 4, 5]
        const screenName = String((root.bar.screen && root.bar.screen.name) || "")
        const values = Hyprland.workspaces ? Hyprland.workspaces.values : []
        for (let index = 0; index < values.length; index++) {
            const workspace = values[index]
            const workspaceId = workspace.id
            if (workspaceId < 1 || workspaceId > 10)
                continue
            const monitorName = workspace.monitor ? String(workspace.monitor.name || "") : ""
            const elsewhere = monitorName !== "" && monitorName !== screenName
            const position = ids.indexOf(workspaceId)
            if (elsewhere && position !== -1)
                ids.splice(position, 1)
            else if (!elsewhere && position === -1)
                ids.push(workspaceId)
        }
        return ids.sort((left, right) => left - right)
    }

    function workspaceById(workspaceId) {
        const values = Hyprland.workspaces ? Hyprland.workspaces.values : []
        for (let index = 0; index < values.length; index++) {
            if (values[index].id === workspaceId)
                return values[index]
        }
        return null
    }

    readonly property int monitorCount: Hyprland.monitors ? Hyprland.monitors.values.length : 0

    function activateWorkspace(workspaceId, showingHere) {
        // Hovering the bar has already focused its monitor, so "current
        // monitor" is the one this bar belongs to. Mirrors summon_workspace
        // in keybindings.lua.
        let request
        if (showingHere && root.monitorCount > 1) {
            request = Hyprland.usingLua
                ? "hl.dsp.workspace.move({ monitor = \"+1\" })"
                : "movecurrentworkspacetomonitor +1"
        }
        else {
            request = Hyprland.usingLua
                ? "hl.dsp.focus({ workspace = " + workspaceId + ", on_current_monitor = true })"
                : "focusworkspaceoncurrentmonitor " + workspaceId
        }
        Hyprland.dispatch(request)
    }

    implicitWidth: row.implicitWidth
    implicitHeight: theme.widgetHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    readonly property real pillRadius: Math.max(0, theme.barRadius - (theme.barHeight - theme.widgetHeight) / 2)
    readonly property Item activeButton: {
        const count = workspaceButtons.count
        for (let index = 0; index < count; index++) {
            const button = workspaceButtons.itemAt(index)
            if (button && button.activeWorkspace)
                return button
        }
        return null
    }

    // One pill for the workspace showing on this monitor; it slides between
    // buttons rather than each button lighting its own.
    Rectangle {
        visible: root.activeButton !== null
        x: root.activeButton ? root.activeButton.x : 0
        width: root.activeButton ? root.activeButton.width : 0
        height: parent.height
        radius: root.pillRadius
        color: root.theme.accentSurface

        Behavior on x {
            NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing }
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 2

        Repeater {
            id: workspaceButtons
            model: root.workspaceIds

            Item {
                id: workspaceButton

                required property int modelData
                readonly property var workspace: root.workspaceById(modelData)
                readonly property bool occupied: workspace && workspace.toplevels && workspace.toplevels.values.length > 0
                readonly property bool activeWorkspace: workspace
                    && workspace.active
                    && workspace.monitor
                    && root.bar.screen
                    && workspace.monitor.name === root.bar.screen.name

                Layout.preferredWidth: 24
                Layout.preferredHeight: theme.widgetHeight

                Text {
                    anchors.centerIn: parent
                    text: modelData === 10 ? "0" : String(modelData)
                    color: workspaceButton.activeWorkspace
                        ? theme.accentBright
                        : (workspaceButton.occupied ? theme.text : theme.textMuted)
                    font.family: theme.fontFamily
                    font.pixelSize: theme.smallTextSize
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.15
                }

                Rectangle {
                    visible: workspaceButton.occupied
                        && !workspaceButton.activeWorkspace
                        && !workspaceMouse.containsMouse
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.bar.atBottom ? 3 : parent.height - height - 3
                    width: 3
                    height: 3
                    radius: 2
                    color: theme.accentBright
                }

                Rectangle {
                    z: -1
                    anchors.fill: parent
                    radius: root.pillRadius
                    color: workspaceMouse.pressed ? theme.surfacePressed : theme.surfaceHover
                    opacity: workspaceMouse.containsMouse && !workspaceButton.activeWorkspace ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing }
                    }
                }

                MouseArea {
                    id: workspaceMouse
                    anchors.fill: parent
                    // Pushing the pointer against the screen edge still selects.
                    anchors.topMargin: root.bar.atBottom ? 0 : -root.bar.edgeReach
                    anchors.bottomMargin: root.bar.atBottom ? -root.bar.edgeReach : 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.bar.showTooltip(workspaceButton, "Workspace " + workspaceButton.modelData)
                    onExited: root.bar.hideTooltip(workspaceButton)
                    onClicked: root.activateWorkspace(workspaceButton.modelData, workspaceButton.activeWorkspace)
                }
            }
        }
    }
}
