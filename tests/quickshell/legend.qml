import QtQuick
import Quickshell
import Quickshell.Io
import "Services"

// The real legend service against the catalog and the stub hyprctl that
// tests/legend.sh provides. The overlay needs a compositor and is left out.
ShellRoot {
    id: root
    property bool allowed: true
    property LegendService legend: LegendService { enabled: root.allowed; focusedScreenName: "TEST-1" }
    IpcHandler {
        target: "blankweave"
        function legend(action: string): void { root.legend.request(action) }
        function allow(value: bool): void { root.allowed = value }
        function dump(): string {
            const rows = root.legend.sections.reduce((all, section) => all.concat(section.rows), [])
            const keys = id => { const row = rows.find(entry => entry.id === id); return row ? row.keys.join(" + ") : "" }
            return JSON.stringify({
                "open": root.legend.open, "screen": root.legend.screenName,
                "sections": root.legend.sections.map(section => section.title),
                "rows": rows.length, "terminal": keys("terminal"), "browser": keys("browser"), "focus": keys("focus-left")
            })
        }
    }
}
