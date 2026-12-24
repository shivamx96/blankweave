import QtQuick
import QtTest
import "../../defaults/quickshell/Services"
import "../../defaults/quickshell/Modules"
import "../../defaults/quickshell/Services/LegendModel.js" as Model

// The shortcut legend: what it lists, when it shows, and that the sheet draws it.
TestCase {
    id: test
    name: "ShortcutLegend"
    when: windowShown
    width: 1400
    height: 900

    property var catalog: []

    QtObject {
        id: shellTheme
        property real textScale: 1
        property int textSize: 13
        property int smallTextSize: 12
        property int headingWeight: 600
        property int panelRadius: 16
        property int widgetRadius: 10
        property int borderWidth: 1
        property bool highContrast: false
        property string barHighlight: "#20ffffff"
        property string panelSurface: "#202020"
        property string surfaceRaised: "#303030"
        property string accentSurface: "#203050"
        property string accent: "#6688ff"
        property string outlineStrong: "#808080"
        property string text: "#ffffff"
        property string textMuted: "#b0b0b0"
        property string fontFamily: "sans-serif"
        function spacing(name) { return ({ xs: 4, sm: 6, md: 8, lg: 10, group: 16, panel: 18, page: 20, content: 32 })[name] || 8 }
    }

    Component {
        id: stateComponent
        LegendState {
            property int refreshes: 0
            function refresh() { refreshes += 1 }
        }
    }
    Component { id: cardComponent; LegendCard { theme: shellTheme } }

    function initTestCase() {
        const request = new XMLHttpRequest()
        request.open("GET", Qt.resolvedUrl("../../defaults/shell/shortcut-catalog.json"), false)
        request.send()
        catalog = JSON.parse(request.responseText)
        verify(catalog.length > 50)
    }

    // The compositor's list as it stands with nothing changed.
    function defaults() {
        return catalog.map(entry => {
            const chord = Model.chord(entry.default)
            return { description: "blankweave:" + entry.id, key: chord.key, modmask: chord.mask, submap: "" }
        }).concat([
            { description: "blankweave:drag-move", key: "mouse:272", modmask: 64, submap: "" },
            { description: "blankweave:drag-resize", key: "mouse:273", modmask: 64, submap: "" },
            { description: "blankweave:drag-resize-left", key: "mouse:272", modmask: 65, submap: "" },
            { description: "blankweave:legend", key: "Super_L", modmask: 0, submap: "" },
            { description: "voice", key: "d", modmask: 64, submap: "" }
        ])
    }
    function row(sections, id) {
        for (const section of sections)
            for (const entry of section.rows)
                if (entry.id === id) return entry
        return null
    }
    function ids(sections) {
        return sections.reduce((all, section) => all.concat(section.rows.map(entry => entry.id)), [])
    }

    function test_chord() {
        compare(Model.chord("SUPER + SHIFT + left"), { mask: 65, key: "left" })
        compare(Model.chord("Print"), { mask: 0, key: "Print" })
        compare(Model.chord("SUPER + CTRL + ALT + F8").mask, 76)
        compare(Model.chord("HYPER + x"), null)
        compare(Model.chord(""), null)
    }

    function test_defaults_without_the_compositor() {
        const sections = Model.sections(catalog, [])
        compare(sections.map(section => section.title), ["Applications", "Screenshots", "Windows", "Workspaces", "Accessibility", "Panels"])
        compare(row(sections, "launcher").keys, ["Space"])
        compare(row(sections, "terminal").keys, ["Enter"])
        compare(row(sections, "clipboard").keys, ["Shift", "V"])
        compare(row(sections, "settings-shortcuts").keys, ["/"])
        compare(row(sections, "logout").keys, ["Esc"])
        compare(row(sections, "notification-dismiss").keys, ["Backspace"])
        compare(row(sections, "panel-audio").keys, ["Ctrl", "A"])
        // Keys that do not involve Super are not what the legend is about.
        for (const id of ["volume-up", "screenshot-print", "power-menu", "brightness-down"])
            compare(row(sections, id), null)
        // The pointer gestures close the Windows section.
        const windows = sections.find(section => section.title === "Windows").rows
        compare(windows.slice(-2).map(entry => entry.id), ["drag-move", "drag-resize"])
        compare(windows[windows.length - 2].keys, ["Left button"])
        compare(windows[windows.length - 1].keys, ["Right button"])
    }

    function test_families_fold() {
        const sections = Model.sections(catalog, defaults())
        compare(row(sections, "focus-left").label, "Move focus")
        compare(row(sections, "focus-left").keys, ["← ↑ ↓ →"])
        compare(row(sections, "move-left").keys, ["Shift", "← ↑ ↓ →"])
        compare(row(sections, "resize-left").keys, ["Alt", "← ↑ ↓ →"])
        compare(row(sections, "workspace-previous").keys, ["Ctrl", "← →"])
        compare(row(sections, "workspace-1").label, "Go to workspace")
        compare(row(sections, "workspace-1").keys, ["1 – 0"])
        compare(row(sections, "move-workspace-1").keys, ["Shift", "1 – 0"])
        for (const id of ["focus-right", "focus-up", "move-down", "resize-up", "workspace-next", "workspace-2", "workspace-10", "move-workspace-10"])
            compare(row(sections, id), null)
        // The same sheet with or without the compositor's list.
        compare(ids(sections), ids(Model.sections(catalog, [])))
        verify(ids(sections).length < 45)
    }

    function test_live_bindings_win() {
        const binds = defaults().filter(bind => bind.description !== "blankweave:files")
        function set(id, key, mask) {
            const bind = binds.find(entry => entry.description === "blankweave:" + id)
            bind.key = key
            bind.modmask = mask
        }
        set("terminal", "F8", 68)
        set("browser", "B", 12)
        set("focus-left", "H", 64)
        binds.push({ description: "blankweave:float-window", key: "Z", modmask: 64, submap: "resize" })
        binds.unshift({ description: "blankweave:constructor", key: "X", modmask: 64, submap: "" })
        const sections = Model.sections(catalog, binds)
        compare(row(sections, "terminal").keys, ["Ctrl", "F8"])
        // Moved off Super, and unbound altogether.
        compare(row(sections, "browser"), null)
        compare(row(sections, "files"), null)
        // A family that is no longer uniform is listed key by key.
        compare(row(sections, "focus-left").label, "Focus left")
        compare(row(sections, "focus-left").keys, ["H"])
        compare(row(sections, "focus-right").keys, ["→"])
        compare(row(sections, "move-left").keys, ["Shift", "← ↑ ↓ →"])
        // A binding inside a submap is not the desktop's.
        compare(row(sections, "float-window").keys, ["V"])
        compare(row(sections, "constructor"), null)
    }

    function test_malformed_input() {
        compare(Model.sections(null, null), [])
        compare(Model.sections([{ id: 1 }, null, "x"], [null, { description: 5 }, { description: "blankweave:x" }]), [])
        compare(Model.parseList("not json"), [])
        compare(Model.parseList("{}"), [])
        compare(Model.parseList("[1]"), [1])
    }

    function test_columns() {
        const sections = Model.sections(catalog, [])
        const three = Model.columns(sections, 3)
        compare(three.length, 3)
        compare(three.reduce((all, column) => all.concat(column.map(section => section.title)), []), sections.map(section => section.title))
        const heights = three.map(column => column.reduce((sum, section) => sum + section.rows.length + 1.5, 0))
        verify(Math.max(...heights) - Math.min(...heights) <= 8, heights.join("/"))
        compare(Model.columns(sections, 1).length, 1)
        compare(Model.columns(sections, 1)[0].length, sections.length)
        compare(Model.columns(sections.slice(0, 2), 5).length, 2)
        compare(Model.columns([], 3), [])
    }

    function test_state() {
        const legend = createTemporaryObject(stateComponent, test, { focusedScreenName: "DP-1" })
        // Nothing to list yet.
        verify(!legend.show())
        legend.catalog = catalog
        verify(legend.show())
        verify(legend.open)
        compare(legend.screenName, "DP-1")
        compare(legend.refreshes, 1)
        // A repeated show keeps the screen it opened on.
        legend.focusedScreenName = "DP-2"
        legend.request("hold")
        compare(legend.screenName, "DP-1")
        legend.request("release")
        verify(!legend.open)
        // "show" is not an action: the IPC command line cannot carry that word.
        for (const action of ["toggle", "show", ""]) legend.request(action)
        verify(!legend.open)
        legend.request("hold")
        compare(legend.screenName, "DP-2")

        // The launcher or a panel takes the keyboard: the legend leaves and stays away.
        legend.blocked = true
        verify(!legend.open)
        verify(!legend.show())
        legend.blocked = false
        verify(legend.show())
        legend.enabled = false
        verify(!legend.open)
        verify(!legend.show())
    }

    function test_watchdog() {
        const legend = createTemporaryObject(stateComponent, test, { limit: 300 })
        legend.catalog = catalog
        verify(legend.show())
        tryCompare(legend, "open", false, 2000)
        // Each show starts the wait again.
        verify(legend.show())
        wait(200)
        verify(legend.show())
        wait(200)
        verify(legend.open)
        tryCompare(legend, "open", false, 2000)
    }

    function test_card() {
        const sections = Model.sections(catalog, [])
        const card = createTemporaryObject(cardComponent, test, { sections: sections, columns: 3 })
        verify(card.implicitWidth > 3 * card.columnWidth)
        verify(card.implicitHeight > 200)
        for (const id of ids(sections)) verify(findChild(card, "legendRow:" + id) !== null, id)
        compare(findChild(card, "legendRow:clipboard").keys, "Shift + V")
        verify(findChild(card, "legendSection:Workspaces") !== null)
        const wide = card.implicitWidth
        const tall = card.implicitHeight
        card.columns = 1
        // Positioners lay out on the next polish.
        tryVerify(() => card.implicitWidth < wide)
        tryVerify(() => card.implicitHeight > tall)
        // A larger text size widens the columns with it.
        shellTheme.textScale = 1.3
        compare(card.columnWidth, 390)
        shellTheme.textScale = 1
    }
}
