import QtQuick
import Quickshell.Hyprland
import "../Services/Workspaces.js" as Workspaces
import "Match.js" as Match

// Workspaces that have a name, typed or suggested, listed only for a query.
// Activating one brings it to the focused monitor, like its number key.
LauncherProvider {
    id: root

    providerId: "contexts"

    // The shell's Contexts service, or null where there is none.
    property var contexts: null
    property var dispatch: request => Hyprland.dispatch(request)
    property bool lua: Hyprland.usingLua

    function results(query) {
        if (!query || !root.contexts) return []
        const rows = []
        for (let id = 1; id <= 10; id++) {
            const name = root.contexts.label(id)
            if (name.kind === "number") continue
            const score = Match.score({ "name": name.text, "genericName": "Workspace " + id, "id": "" }, query)
            if (score >= 0) rows.push({
                "id": String(id), "title": name.text, "subtitle": "Workspace " + id,
                "iconName": "", "glyph": "󰕰", "hint": "Switch", "score": score
            })
        }
        return rows
    }
    function action(row) {
        return { "run": () => root.dispatch(Workspaces.summon(Number(row.id), false, 0, root.lua)) }
    }
}
