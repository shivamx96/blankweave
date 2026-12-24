import QtQuick
import "LegendModel.js" as Model

// The shortcut legend: whether it shows, on which screen, and what it lists.
// The compositor decides when (hypr/legend.lua holds the Super timing) and
// reports "hold" and "release"; this only answers them. It has no file or
// process access, so tests drive it directly; LegendService adds the catalog
// and the live bindings.
QtObject {
    id: root

    // The user's preference.
    property bool enabled: true
    // Something that owns the keyboard is open.
    property bool blocked: false
    property string focusedScreenName: ""
    property var catalog: []
    property var binds: []
    readonly property var sections: Model.sections(catalog, binds)

    property bool open: false
    // Fixed when the legend opens, so it does not follow focus to another screen.
    property string screenName: ""
    // A hide the compositor never sent (its configuration reloaded mid-hold)
    // must not leave the legend on screen.
    property int limit: 60000

    function show() {
        if (!enabled || blocked || sections.length === 0) return false
        if (!open) screenName = focusedScreenName
        open = true
        watchdog.restart()
        refresh()
        return true
    }

    function hide() {
        open = false
        watchdog.stop()
    }

    function request(action) {
        if (action === "hold") show()
        else if (action === "release") hide()
    }

    // Re-read what may have changed since the last show.
    function refresh() { }

    onEnabledChanged: if (!enabled) hide()
    onBlockedChanged: if (blocked) hide()

    property Timer watchdog: Timer {
        interval: root.limit
        onTriggered: root.hide()
    }
}
