import QtQuick
import Quickshell
import Quickshell.Hyprland
import "ContextModel.js" as Model
import "FrameModel.js" as Frame

// What every workspace is called, once per shell. Names the user typed are a
// preference; suggested ones are worked out from the open windows and are
// never saved.
QtObject {
    id: root

    required property var preferences
    required property var windowMap
    readonly property var rows: windowMap ? windowMap.rows : []
    readonly property var names: preferences.workspaceNames || ({})
    property var suggestions: ({})
    property var lookup: appId => DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)

    readonly property var workspaces: (Hyprland.workspaces ? Hyprland.workspaces.values : []).map(item => ({
        "id": item.id, "monitor": item.monitor ? String(item.monitor.name || "") : "", "occupied": Frame.occupied(item)
    }))

    function appName(window) {
        const entry = window.appId ? root.lookup(window.appId) : null
        return entry && entry.name ? entry.name : ""
    }
    function appIcon(appId) {
        const entry = appId ? root.lookup(appId) : null
        return entry && entry.icon ? Quickshell.iconPath(String(entry.icon), true) : ""
    }
    // Reads the names and suggestions, so a binding on it follows both.
    function label(id) { return Model.label(id, root.names, root.suggestions) }
    function rename(id, text) {
        if (preferences.ready && id >= 1 && id <= 10) preferences.workspaceNames = Model.renamed(root.names, id, text)
    }
    function settle() { suggestions = Model.settleAll(suggestions, rows, appName) }

    onRowsChanged: settle()
    Component.onCompleted: settle()
}
