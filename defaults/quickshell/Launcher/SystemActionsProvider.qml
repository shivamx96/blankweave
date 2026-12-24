import QtQuick
import Quickshell
import Quickshell.Io
import "../Services/PowerActions.js" as PowerActions
import "Match.js" as Match

// The fixed set of session and desktop actions. Their commands are the power
// panel's, never a second implementation.
LauncherProvider {
    id: root

    providerId: "system"

    property bool automaticSignIn: true
    readonly property string shellDir: Quickshell.env("HOME") + "/.local/share/blankweave/shell"
    readonly property var actions: [
        {id: "lock", name: "Lock", icon: "󰌾", command: PowerActions.lockCommand()},
        {id: "suspend", name: "Suspend", icon: "󰒲", command: PowerActions.suspendCommand()},
        {id: "restart", name: "Restart", icon: "󰜉", guarded: true, command: PowerActions.restartCommand()},
        {id: "shutdown", name: "Shut down", icon: "󰐥", guarded: true, command: PowerActions.shutdownCommand()},
        {id: "logout", name: PowerActions.exitLabel(automaticSignIn), icon: "󰍃", guarded: true, command: PowerActions.exitCommand()},
        {id: "theme-toggle", name: "Toggle dark mode", icon: "󰖔", command: PowerActions.themeCommand(shellDir)},
        {id: "dnd-toggle", name: "Toggle Do Not Disturb", icon: "󰂛", command: PowerActions.dndCommand(shellDir)}
    ]

    property FileView signIn: FileView {
        path: "/etc/blankweave/signin.conf"
        watchChanges: true
        printErrors: false
        onLoaded: root.automaticSignIn = text().trim() !== "no"
        onLoadFailed: root.automaticSignIn = true
        onFileChanged: reload()
    }

    function results(query) {
        if (!query)
            return []
        const rows = []
        root.actions.forEach(action => {
            const score = Match.score(action, query)
            if (score < 0)
                return
            rows.push({
                "id": action.id,
                "title": action.name,
                "subtitle": action.id === "dnd-toggle" ? "Critical alerts still appear" : "",
                "glyph": action.icon,
                "hint": "Enter",
                "score": score,
                "guarded": Boolean(action.guarded),
                "command": action.command
            })
        })
        return rows
    }

    function action(row) {
        return { "command": row.command }
    }
}
