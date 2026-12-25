import QtQuick
import "ActivityPolicy.js" as Activity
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

    // Work in progress posted through `blankweave activity`. On screen an
    // activity is a card in this same stack, but it is not a notification:
    // nobody waits for an answer, it stays while the work runs, and it ends
    // with a result that is archived like any other card.
    // id -> {id, title, detail, progress, owner, timeout, deadline, started}
    property var work: ({})
    // The running ones, oldest first, as primitive rows for views and `list`.
    property var activities: []
    property int activityLimit: 8
    // The frame's live slot already shows running work, so it gets no card;
    // its result still does.
    property bool activitiesElsewhere: false
    property int activitySequence: 0
    // Replaced by tests that step time by hand.
    property var now: () => Date.now()

    property Timer activityClock: Timer {
        interval: 5000
        repeat: true
        running: root.ticking && root.activities.some(item => item.timeout > 0)
        onTriggered: root.sweepActivities(root.now())
    }

    property Timer clock: Timer {
        interval: 250
        repeat: true
        running: root.ticking && root.popups.length > 0
        onTriggered: root.advance(interval)
    }

    onPausedChanged: refresh()
    onActivitiesElsewhereChanged: refresh()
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
        // Dismissing the card of work that is still running only hides it.
        if (!entry.row.transient && entry.row.state !== "running") archive(entry.row)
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
            // Progress is not worth an interruption: while paused, running
            // work stays off screen and only its result waits.
            if ((paused || activitiesElsewhere) && entry.row.state === "running") continue
            if ((entry.notification || entry.activity) && Policy.held(paused, entry.row.urgency)) waiting += 1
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

    function activityRow(item, state) {
        const running = state === "running"
        return {
            "key": "a" + item.id, "appName": "", "title": item.title,
            "body": running ? item.detail : Activity.result(state, item.detail),
            "icon": "", "appIcon": "", "desktopEntry": "", "glyph": Activity.glyph(state),
            "urgency": "normal", "transient": false, "progress": running ? item.progress : -1,
            "activation": "", "actions": [], "live": true, "time": item.started,
            "activity": item.id, "state": state
        }
    }

    // Put an activity's card on screen, or refresh the one already there.
    function showActivity(item, state, remaining, reveal) {
        const key = "a" + item.id
        const row = activityRow(item, state)
        if (entries[key]) {
            entries[key].row = row
            entries[key].remaining = remaining
        } else if (reveal) {
            entries[key] = {"notification": null, "activity": item.id, "row": row, "remaining": remaining}
            order = order.concat([key])
        }
        refresh()
    }

    function publishActivities() {
        activities = Object.keys(work).map(id => work[id]).sort((a, b) => a.started - b.started).map(item => ({
            "id": item.id, "title": item.title, "detail": item.detail, "progress": item.progress,
            "owner": item.owner, "timeout": item.timeout, "started": item.started
        }))
    }

    // Starting an id that is already running restarts it in the same card.
    function startActivity(request) {
        const supplied = request.id !== undefined && request.id !== null && request.id !== ""
        let id = supplied ? Activity.id(request.id) : ""
        if (supplied && !id) return {"ok": false, "error": "the id may hold letters, digits, and . _ : - only"}
        const title = Activity.text(request.title, 80)
        if (!title) return {"ok": false, "error": "a title is required"}
        if (!(id && Activity.own(work, id)) && Object.keys(work).length >= activityLimit)
            return {"ok": false, "error": "too many activities are running"}
        while (!id) {
            activitySequence += 1
            if (!Activity.own(work, "a" + activitySequence)) id = "a" + activitySequence
        }
        const owner = Activity.owner(request.pid)
        const timeout = Activity.timeout(owner, request.timeout)
        const started = now()
        if (Activity.own(work, id)) releaseOwner(id)
        work[id] = {
            "id": id, "title": title, "detail": Activity.text(request.detail, 200),
            "progress": Activity.progress(request.progress), "owner": owner, "timeout": timeout,
            "deadline": timeout > 0 ? started + timeout * 1000 : 0, "started": started
        }
        publishActivities()
        showActivity(work[id], "running", 0, true)
        if (owner > 0) watchOwner(id, owner)
        return {"ok": true, "id": id}
    }

    // Only the fields a request carries change. A dismissed card stays
    // dismissed: an update is not a reason to interrupt again.
    function updateActivity(request) {
        const item = Activity.own(work, String(request.id))
        if (!item) return {"ok": false, "error": "no such activity"}
        if (request.title !== undefined) item.title = Activity.text(request.title, 80) || item.title
        if (request.detail !== undefined) item.detail = Activity.text(request.detail, 200)
        if (request.progress !== undefined) item.progress = Activity.progress(request.progress)
        if (item.timeout > 0) item.deadline = now() + item.timeout * 1000
        publishActivities()
        showActivity(item, "running", 0, false)
        return {"ok": true, "id": item.id}
    }

    // The result is shown even if the running card was dismissed. A result
    // for work this shell never saw start, such as one begun before a reload,
    // is still shown when the caller names it.
    function finishActivity(request, state) {
        const id = String(request.id === undefined || request.id === null ? "" : request.id)
        const title = Activity.text(request.title, 80)
        const running = Activity.own(work, id)
        const item = running || (Activity.id(id) && title ? {"id": id, "title": title, "started": now()} : null)
        if (!item) return {"ok": false, "error": "no such activity"}
        if (running) {
            delete work[id]
            releaseOwner(id)
            publishActivities()
        }
        item.detail = Activity.text(request.detail, 200)
        showActivity(item, state, Policy.timeout("normal", -1), true)
        return {"ok": true, "id": id}
    }

    // The owner exited, or the timeout passed, without a result.
    function loseActivity(id) {
        if (Activity.own(work, id)) finishActivity({"id": id}, "lost")
    }

    function sweepActivities(time) {
        for (const id of Object.keys(work))
            if (work[id].deadline > 0 && time >= work[id].deadline) loseActivity(id)
    }

    // NotificationService watches the owning process; the centre itself
    // starts nothing.
    function watchOwner(id, pid) { }
    function releaseOwner(id) { }

    // The `activity` IPC method: one JSON request in, one reply object out.
    function activityRequest(text) {
        let request = null
        try { request = JSON.parse(String(text)) } catch (error) { }
        if (!request || typeof request !== "object" || Array.isArray(request))
            return {"ok": false, "error": "malformed request"}
        if (request.action === "start") return startActivity(request)
        if (request.action === "update") return updateActivity(request)
        if (request.action === "finish") return finishActivity(request, request.failed === true ? "failed" : "done")
        if (request.action === "list") return {"ok": true, "activities": activities}
        return {"ok": false, "error": "unknown action"}
    }

    function removeHistory(key) {
        history = history.filter(item => item.key !== key)
    }

    function clearHistory() {
        history = []
    }
}
