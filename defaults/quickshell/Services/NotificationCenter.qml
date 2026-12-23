import QtQuick
import "NotificationPolicy.js" as Policy

// The shell's notification state: what is on screen, what is waiting, and the
// archive. It owns no D-Bus object. shell.qml feeds it the server's
// notifications, so tests drive it with plain objects and never reach a bus.
// Views get primitive rows and act by key; the live object is resolved here.
QtObject {
    id: root

    // Do Not Disturb, written by notification-settings.py and followed here.
    property bool paused: false
    // Application names whose notifications skip the screen.
    property var blocked: []
    // The user has been away; a notification that is not transient waits.
    property bool idle: false
    property int limit: 4
    property int historyLimit: 100
    property bool ticking: true

    property var popups: []
    property var history: []
    property int waitingCount: 0
    property string hovered: ""
    readonly property int displayedCount: popups.length
    readonly property var apps: {
        const names = history.concat(popups).map(row => row.appName).filter(name => name !== "")
        return Array.from(new Set(names)).sort((a, b) => a.localeCompare(b))
    }

    // key -> {notification, row, remaining}. Arrival order is display order.
    property var entries: ({})
    property var order: []
    property int sequence: 0

    property Timer clock: Timer {
        interval: 250
        repeat: true
        running: root.ticking && root.popups.length > 0
        onTriggered: root.advance(interval)
    }

    onPausedChanged: refresh()
    onBlockedChanged: refresh()

    function snapshot(key, notification) {
        const actions = Array.from(notification.actions || []).map(action => ({
            "identifier": String(action.identifier), "text": Policy.oneLine(action.text)
        }))
        const activation = Policy.defaultAction(actions)
        return {
            "key": key,
            "appName": Policy.oneLine(notification.appName),
            "title": Policy.oneLine(notification.summary) || "Notification",
            "body": Policy.plain(notification.body),
            "icon": Policy.icon(notification.image) || Policy.icon(notification.appIcon),
            "appIcon": Policy.icon(notification.appIcon),
            "desktopEntry": String(notification.desktopEntry || ""),
            "urgency": Policy.urgency(notification.urgency),
            "transient": notification.transient === true,
            "progress": Policy.progress(notification.hints),
            "activation": activation,
            "actions": actions.filter(action => action.identifier !== activation),
            "live": true,
            "time": Date.now()
        }
    }

    function accept(notification) {
        if (!notification) return
        const key = "n" + notification.id
        const known = entries[key]
        const row = snapshot(key, notification)
        if (known) {
            // A replacement or an update: same slot, fresh text and timer.
            known.row = row
            known.remaining = Policy.timeout(row.urgency, notification.expireTimeout)
            refresh()
            return
        }
        notification.tracked = true
        if (blocked.includes(row.appName)) {
            archive(row)
            notification.expire()
            return
        }
        // A transient notification only matters now: do not replay it later.
        if (row.transient && Policy.held(paused, row.urgency)) {
            notification.expire()
            return
        }
        entries[key] = {
            "notification": notification, "row": row,
            "remaining": Policy.timeout(row.urgency, notification.expireTimeout)
        }
        order = order.concat([key])
        notification.closed.connect(() => root.closed(key))
        for (const name of ["summaryChanged", "bodyChanged", "hintsChanged", "actionsChanged", "urgencyChanged"])
            if (notification[name]) notification[name].connect(() => root.updated(key))
        refresh()
    }

    function updated(key) {
        const entry = entries[key]
        if (!entry || !entry.notification) return
        const time = entry.row.time
        entry.row = snapshot(key, entry.notification)
        entry.row.time = time
        // A replacement restarts the countdown, so a progress update stays up.
        entry.remaining = Policy.timeout(entry.row.urgency, entry.notification.expireTimeout)
        refresh()
    }

    // The sender closed it, it expired, or the user dismissed it.
    function closed(key) {
        const entry = entries[key]
        if (!entry) return
        delete entries[key]
        order = order.filter(other => other !== key)
        if (hovered === key) hovered = ""
        if (!entry.row.transient) archive(entry.row)
        refresh()
    }

    function archive(row) {
        sequence += 1
        // Image data lives only as long as its notification; keep the app icon.
        const icon = row.icon.startsWith("image:") ? row.appIcon : row.icon
        const kept = Object.assign({}, row, {"key": "h" + sequence, "icon": icon, "live": false, "actions": [], "activation": ""})
        history = [kept].concat(history).slice(0, historyLimit)
    }

    // What a view should draw for a row, or "" for the glyph. Only paths and
    // ready URLs are known here; NotificationService adds the icon theme.
    function iconSource(row) {
        const icon = String(row && row.icon || "")
        if (icon.startsWith("/")) return "file://" + icon
        return icon.includes("://") ? icon : ""
    }

    function refresh() {
        const shown = []
        let waiting = 0
        for (const key of order) {
            const entry = entries[key]
            if (entry.notification && Policy.held(paused, entry.row.urgency)) waiting += 1
            else if (shown.length < limit) shown.push(entry.row)
            else waiting += 1
        }
        // Newest first, so a new arrival appears next to the bar.
        popups = shown.reverse()
        waitingCount = waiting
    }

    function advance(elapsed) {
        const due = []
        for (const row of popups) {
            const entry = entries[row.key]
            if (!entry || entry.remaining <= 0 || row.key === hovered) continue
            if (idle && !row.transient) continue
            entry.remaining -= elapsed
            if (entry.remaining <= 0) due.push(row.key)
        }
        for (const key of due) expire(key)
    }

    function expire(key) {
        const entry = entries[key]
        if (!entry) return
        if (entry.notification) entry.notification.expire()
        else closed(key)
    }

    function dismiss(key) {
        const entry = entries[key]
        if (!entry) return
        if (entry.notification) entry.notification.dismiss()
        else closed(key)
    }

    function dismissAll() {
        for (const row of popups.slice()) dismiss(row.key)
    }

    // Run one action and close, unless the sender marked it resident.
    function invoke(key, identifier) {
        const entry = entries[key]
        if (!entry || !entry.notification) return false
        const notification = entry.notification
        const action = Array.from(notification.actions || []).find(item => String(item.identifier) === identifier)
        if (!action) return false
        const resident = notification.resident === true
        action.invoke()
        if (!resident && entries[key]) notification.dismiss()
        return true
    }

    // The primary click: the default or only action, then close.
    function activate(key) {
        const entry = entries[key]
        if (!entry) return
        if (!entry.row.activation || !invoke(key, entry.row.activation)) dismiss(key)
    }

    function hold(key, held) {
        if (held) hovered = key
        else if (hovered === key) hovered = ""
    }

    // Put an archived row back on screen. It carries no actions: its sender
    // was told it closed.
    function restore(key) {
        const row = history.find(item => item.key === key)
        if (!row) return
        history = history.filter(item => item.key !== key)
        sequence += 1
        const shown = Object.assign({}, row, {"key": "r" + sequence})
        entries[shown.key] = {"notification": null, "row": shown, "remaining": Policy.timeout("normal", -1)}
        order = order.concat([shown.key])
        refresh()
    }

    function removeHistory(key) {
        history = history.filter(item => item.key !== key)
    }

    function clearHistory() {
        history = []
    }
}
