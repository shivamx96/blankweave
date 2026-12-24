import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "Match.js" as Match
import "Windows.js" as Windows

// Open windows, read from the compositor once per open and listed only for a
// query. Activating a row focuses that window where it is; it never moves a
// window or a workspace.
LauncherProvider {
    id: root

    providerId: "windows"

    // Primitive snapshots of this open's windows; empty while closed.
    property var windows: []
    // Injectable so an isolated test never reaches a compositor.
    property var dispatch: request => Hyprland.dispatch(request)
    property bool lua: Hyprland.usingLua
    property var lookup: appId => DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)

    function refresh() {
        // A window list from an earlier open may name windows that are gone.
        root.windows = []
        if (!clients.running)
            clients.running = true
    }

    function reset() {
        root.windows = []
    }

    function completeLoad(text) {
        root.windows = Windows.parse(text).map(row => {
            const entry = row.appId ? root.lookup(row.appId) : null
            row.appName = entry && entry.name ? String(entry.name) : row.appId
            row.iconName = entry && entry.icon ? String(entry.icon) : ""
            return row
        })
    }

    function results(query) {
        if (!query)
            return []
        const rows = []
        root.windows.forEach(row => {
            const score = Match.score({
                "name": row.title || row.appName,
                "genericName": row.appName,
                "id": row.appId
            }, query)
            if (score < 0)
                return
            rows.push({
                "id": row.address,
                "title": row.title || row.appName,
                "subtitle": row.appName && row.title
                    ? Windows.place(row) + " · " + row.appName
                    : Windows.place(row),
                "iconName": row.iconName,
                "glyph": "󰖯",
                "hint": "Switch",
                // Among equally good matches the most recently used comes first.
                "score": score + Math.min(row.recency, 99) / 100
            })
        })
        return rows
    }

    function action(row) {
        const request = Windows.focusRequest(row.id, root.lua)
        return request ? { "run": () => root.dispatch(request) } : ({})
    }

    property Process clients: Process {
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.completeLoad(text)
        }
    }
}
