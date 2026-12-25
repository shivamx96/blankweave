import QtQuick
import Quickshell
import Quickshell.Io
import "Services"

// The real server and the real file followers, on the private bus and the
// isolated directories tests/notifications.sh provides. Time is stepped by hand.
ShellRoot {
    id: root
    property NotificationService notifications: NotificationService { ticking: false }
    IpcHandler {
        target: "blankweave"
        function notificationApps(): string { return JSON.stringify(root.notifications.apps) }
        function dump(): string {
            const centre = root.notifications
            return JSON.stringify({
                "popups": centre.popups.map(row => row.title), "history": centre.history.map(row => row.title),
                "waiting": centre.waitingCount, "paused": centre.paused, "blocked": centre.blocked,
                "running": centre.activities.map(item => item.title),
                "body": centre.popups.length ? centre.popups[0].body : "",
                "actions": centre.popups.length ? centre.popups[0].actions.map(action => action.identifier) : []
            })
        }
        function activity(request: string): string { return JSON.stringify(root.notifications.activityRequest(request)) }
        function dismissAll(): void { root.notifications.dismissAll() }
        function activate(key: string): void { root.notifications.activate(key) }
        function invoke(key: string, identifier: string): void { root.notifications.invoke(key, identifier) }
        function advance(elapsed: int): void { root.notifications.advance(elapsed) }
    }
}
