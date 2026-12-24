import QtQuick
import Quickshell
import "../Services/LauncherUsage.js" as Usage
import "Launch.js" as Launch
import "Match.js" as Match

// Installed desktop entries. An empty query orders them by use; a query ranks
// them by how well the name, id, and keywords match.
LauncherProvider {
    id: root

    providerId: "applications"
    listsWhenEmpty: true

    property var entries: []
    property var usage: null
    // Injectable so an isolated test never starts an application.
    property var launch: entry => Launch.activate(entry, command => Quickshell.execDetached(command))

    function emptyScore(entry) {
        return usage && usage.history[entry.id]
            ? -Usage.score(usage.history[entry.id], usage.referenceTime)
            : Usage.neutral(entry)
    }

    function results(query) {
        const rows = []
        const entries = root.entries || []
        for (let index = 0; index < entries.length; index++) {
            const entry = entries[index]
            if (!entry || entry.noDisplay || !String(entry.name || ""))
                continue
            const score = query ? Match.score(entry, query) : root.emptyScore(entry)
            if (query && score < 0)
                continue
            rows.push({
                "id": String(entry.id),
                "title": String(entry.name),
                "subtitle": String(entry.genericName || entry.comment || ""),
                "iconName": String(entry.icon || "application-x-executable"),
                "hint": "Enter",
                "score": score,
                "entry": entry
            })
        }
        return rows
    }

    function action(row) {
        const entry = row.entry
        const id = row.id
        return {
            "run": () => {
                root.launch(entry)
                if (root.usage) root.usage.record(id)
            }
        }
    }
}
