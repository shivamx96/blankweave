import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The shell is the notification daemon. This is the centre plus the two things
// that reach outside the process: the D-Bus server and the files it follows.
// Instantiate it once, in shell.qml: a second instance would claim the session
// bus name, so tests of the views use NotificationCenter instead.
NotificationCenter {
    id: root

    property NotificationServer server: NotificationServer {
        // Stay registered, and keep what is on screen, across a shell reload.
        keepOnReload: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: notification => root.accept(notification)
    }

    // notification-settings.py is the only writer of both files. Do Not
    // Disturb is this login's ledger; the muted applications are a preference.
    property FileView stateFile: FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/blankweave/notifications-state.json"
        watchChanges: true
        printErrors: false
        onLoaded: {
            let state = null
            try { state = JSON.parse(text()) } catch (error) { }
            root.paused = Boolean(state && state.paused === true)
            root.stateFound = true
        }
        onLoadFailed: { root.paused = false; root.stateFound = false }
        onFileChanged: reload()
    }
    property FileView preferencesFile: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/blankweave/notifications.json"
        watchChanges: true
        printErrors: false
        onLoaded: {
            let saved = null
            try { saved = JSON.parse(text()) } catch (error) { }
            root.blocked = saved && Array.isArray(saved.blocked)
                ? saved.blocked.filter(name => typeof name === "string") : []
            root.preferencesFound = true
        }
        onLoadFailed: { root.blocked = []; root.preferencesFound = false }
        onFileChanged: reload()
    }

    // A watch cannot start on a file that does not exist yet, and neither file
    // exists until Do Not Disturb is first used. Look again until each one
    // appears; from then on its own watch reports every change.
    property bool stateFound: false
    property bool preferencesFound: false
    property Timer discovery: Timer {
        interval: 2000
        repeat: true
        running: !root.stateFound || !root.preferencesFound
        onTriggered: {
            if (!root.stateFound) root.stateFile.reload()
            if (!root.preferencesFound) root.preferencesFile.reload()
        }
    }

    // A sender's own image or file first, then its named icon, then the icon
    // of the application that sent it. Every lookup is checked, so a name the
    // icon theme lacks yields "" and the view draws its glyph instead.
    function iconSource(row) {
        const icon = String(row && row.icon || "")
        if (icon.startsWith("/")) return "file://" + icon
        if (icon.includes("://")) return icon
        const named = icon ? Quickshell.iconPath(icon, true) : ""
        if (named) return named
        const id = String(row && (row.desktopEntry || row.appName) || "")
        const entry = id ? (DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)) : null
        return entry && entry.icon ? Quickshell.iconPath(String(entry.icon), true) : ""
    }

    // For a caller that has just run the helper and should not wait.
    function reloadPolicy() {
        stateFile.reload()
        preferencesFile.reload()
    }
}
