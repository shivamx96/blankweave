import QtQuick
import Quickshell.Io
import "Match.js" as Match

// Clipboard history, read from cliphist once per open. Recency is its order,
// so a query only narrows the list.
LauncherProvider {
    id: root

    providerId: "clipboard"
    listsWhenEmpty: true

    property var entries: []
    property bool available: true
    property bool loaded: false
    readonly property bool loading: listing.running
    readonly property bool busy: mutation.running || listing.running
    // The row index to select once a delete or wipe has been read back.
    property int pendingIndex: -1
    // Emitted after each read; `index` is -1 unless a mutation asked for one.
    signal reloaded(int index)
    property var runMutation: command => {
        mutation.command = command
        mutation.running = true
    }

    function refresh() {
        if (!listing.running)
            listing.running = true
    }

    // `cliphist list` emits "<id>\t<single-line preview>", most recent first,
    // and describes anything unprintable as "[[ binary data … ]]".
    function parse(output) {
        const rows = []
        const lines = String(output || "").split("\n")
        for (let index = 0; index < lines.length; index++) {
            const line = lines[index]
            const separator = line.indexOf("\t")
            if (separator <= 0)
                continue
            const preview = line.slice(separator + 1)
            rows.push({
                "clipboardId": line.slice(0, separator),
                "preview": preview,
                "binary": preview.startsWith("[[ binary data")
            })
        }
        return rows
    }

    function results(query) {
        const rows = []
        root.entries.forEach((entry, index) => {
            if (query && !Match.contains(entry.preview, query))
                return
            rows.push({
                "id": entry.clipboardId,
                "clipboardId": entry.clipboardId,
                "title": entry.preview,
                "subtitle": entry.binary ? "Binary clipboard entry" : "",
                "glyph": entry.binary ? "󰋩" : "󰅌",
                "hint": "Copy",
                "mono": true,
                "score": index
            })
        })
        return rows
    }

    // The id is passed as an argument rather than spliced into the shell
    // string, so a preview can never become shell syntax.
    function action(row) {
        return { "command": ["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", String(row.clipboardId)] }
    }

    function remove(row, index) {
        if (root.busy || !row)
            return false
        root.pendingIndex = index
        root.runMutation(["sh", "-c", 'cliphist delete "$1"', "sh", String(row.clipboardId)])
        return true
    }

    function wipe() {
        if (root.busy || !root.entries.length)
            return false
        root.pendingIndex = 0
        root.runMutation(["cliphist", "wipe"])
        return true
    }

    function completeLoad(text) {
        root.entries = root.parse(text)
        root.loaded = true
        const index = root.pendingIndex
        root.pendingIndex = -1
        root.reloaded(index)
    }

    property Process mutation: Process {
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) root.refresh()
            else root.pendingIndex = -1
        }
    }

    property Process listing: Process {
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.completeLoad(text)
        }
        onExited: (exitCode, exitStatus) => {
            root.available = exitCode === 0
        }
    }
}
