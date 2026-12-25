import QtQuick
import "../Services/PowerActions.js" as PowerActions
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import "../Components"
import "../Services"

WidgetFrame {
    id: root

    readonly property string shellDir: Quickshell.env("HOME") + "/.local/share/blankweave/shell"
    // The shell-owned notification centre; absent only in a bar under test.
    readonly property var center: root.bar.shell ? root.bar.shell.notifications || null : null
    readonly property bool available: center !== null
    readonly property bool paused: available && center.paused
    readonly property int waiting: available ? center.waitingCount : 0
    readonly property var archived: available ? center.history : []
    // Work in progress posted through `blankweave activity`.
    readonly property var running: available ? center.activities : []

    // Do Not Disturb is saved by the helper; the centre follows its file.
    // The panel covers the corner where the card returns, so it closes. This
    // runs on the widget: restoring removes the row whose handler asked for it.
    function restoreRow(key) {
        notificationPanel.open = false
        center.restore(key)
    }

    function toggleDnd() {
        root.bar.run(PowerActions.dndCommand(root.shellDir))
        followTimer.restart()
    }

    iconMark: paused ? "notifications-paused" : "notifications"
    icon: paused ? "󰂛" : "󰂚"
    iconOnly: true
    active: notificationPanel.open
    attention: waiting > 0
    live: {
        if (waiting > 0) return {"kind": "waiting", "text": waiting + (waiting === 1 ? " notification waiting" : " notifications waiting")}
        const latest = running.length ? running[running.length - 1] : null
        if (!latest) return null
        const percent = latest.progress >= 0 ? " " + Math.round(latest.progress) + "%" : ""
        const others = running.length > 1 ? " +" + (running.length - 1) : ""
        return {"kind": "activity", "text": latest.title, "suffix": percent + others, "progress": latest.progress >= 0 ? latest.progress / 100 : -1}
    }
    rightClickHint: paused ? "resume notifications" : "pause notifications"
    tooltip: paused
        ? "Do not disturb · " + waiting + " waiting"
        : archived.length + " recent notifications" + (running.length > 0 ? " · " + running.length + " running" : "")

    onPressed: button => {
        if (button === Qt.LeftButton) {
            root.bar.hideTooltip(root)
            notificationPanel.open = !notificationPanel.open
        }
        else if (button === Qt.RightButton)
            root.toggleDnd()
    }

    Timer {
        id: followTimer
        interval: 400
        onTriggered: if (root.bar.shell.reloadNotificationPolicy) root.bar.shell.reloadNotificationPolicy()
    }

    ControlPopup {
        panelId: "notifications"
        id: notificationPanel
        bar: root.bar
        theme: root.theme
        anchorItem: root
        panelWidth: 420

        ControlPanelHeader {
            theme: root.theme
            atBottom: root.bar.atBottom
            icon: root.paused ? "󰂛" : "󰂚"
            title: "Notifications"
            subtitle: root.paused
                ? "Do not disturb · " + root.waiting + " waiting"
                : "Recent notifications"
            actions: [
                {"id": "dnd", "label": root.paused ? "Turn Do Not Disturb off" : "Turn Do Not Disturb on", "kind": "switch", "checked": root.paused},
                {
                    "id": "clear", "label": "Clear notification history",
                    "icon": "󰎟",
                    "attention": root.archived.length > 0
                }
            ]
            onActionPressed: actionId => {
                if (actionId === "dnd")
                    root.toggleDnd()
                else if (actionId === "clear" && root.available)
                    root.center.clearHistory()
            }
        }

        ControlDivider { theme: root.theme }

        ApplicationSummary {
            theme: root.theme
            metrics: [
                {
                    "label": "Archived",
                    "value": root.archived.length,
                    "active": root.archived.length > 0
                },
                {
                    "label": "Visible",
                    "value": root.available ? root.center.displayedCount : 0
                },
                {
                    "label": "Waiting",
                    "value": root.waiting,
                    "active": root.waiting > 0
                }
            ]
        }

        ControlSectionLabel {
            visible: root.running.length > 0
            theme: root.theme
            text: "Running"
        }

        // Still listed here after its card is dismissed, until it ends.
        Repeater {
            model: root.running
            delegate: ApplicationListRow {
                required property var modelData
                objectName: "runningActivity:" + modelData.id
                theme: root.theme
                icon: "󰔟"
                title: String(modelData.title)
                subtitle: String(modelData.detail || "")
                status: modelData.progress >= 0 ? modelData.progress + "%" : "Running"
            }
        }

        ControlSectionLabel {
            theme: root.theme
            text: "Recent"
        }

        ListView {
            id: notificationList

            visible: root.archived.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(contentHeight, 390) : 0
            model: root.archived
            clip: true
            spacing: 1
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                    background: Rectangle { color: "transparent" }
                policy: ScrollBar.AsNeeded
                width: 4

                contentItem: Rectangle {
                    implicitWidth: 2
                    color: root.theme.accentBright
                    opacity: 0.72
                }
            }

            delegate: NotificationListRow {
                id: notificationRow

                required property var modelData
                width: notificationList.width - 10
                theme: root.theme
                rowKey: String(modelData.key)
                appName: String(modelData.appName || (modelData.activity ? "Activity" : "Application"))
                title: String(modelData.title || "Notification")
                body: String(modelData.body || "").replace(/\s+/g, " ")
                iconPath: String(root.center.iconSource(modelData))
                urgency: String(modelData.urgency || "normal")
                onRestorePressed: root.restoreRow(rowKey)
                onDismissPressed: root.center.removeHistory(rowKey)
            }
        }

        ApplicationEmptyState {
            visible: root.archived.length === 0
            theme: root.theme
            icon: root.paused ? "󰂛" : "󰂚"
            title: "No recent notifications"
            message: root.paused
                ? "Notifications wait until do not disturb is disabled. Critical alerts still appear; muted apps stay muted."
                : "Notifications will appear here after they leave the screen."
        }
        PanelSettingsAction {
            theme: root.theme
            panelKey: "NotificationWidget"
            bar: root.bar
            panel: notificationPanel
        }
    }
}
