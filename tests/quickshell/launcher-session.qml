import QtQuick
import Quickshell
import "Launcher"
import "Launcher/Launch.js" as Launch

ShellRoot {
    id: test
    property int step: 0
    property real armedAt: 0
    property var displayA: ({name: "A"})
    property var displayB: ({name: "B"})
    property int refreshes: 0
    LauncherSession {
        id: session
        onRefreshRequested: test.refreshes++
    }
    Theme { id: theme }
    LauncherSession { id: searchSession }
    property var commands: []
    property string destination: ""
    property var launched: []
    property var recorded: []
    property var dispatched: []
    property var usage: ({history: {}, referenceTime: 0, record: id => test.recorded.push(id)})
    ApplicationLauncher {
        id: launcher
        theme: theme
        session: searchSession
        usage: test.usage
        executeCommand: argv => test.commands.push(argv)
        onSettingRequested: target => test.destination = target
        onDismissed: searchSession.dismiss()
    }
    function rows(query) {
        return launcher.collect(launcher.providersFor("applications"), query)
    }
    function checkClipboard() {
        searchSession.mode = "clipboard"
        searchSession.searchText = ""
        launcher.clipboard.completeLoad("12\tfirst\n13\tsecond\n14\tthird")
        check(launcher.results.every(row => row.provider === "clipboard" && row.mono && row.hint === "Copy"),
            "Clipboard view lists only clipboard rows")
        check(launcher.results.map(row => row.clipboardId).join() === "12,13,14", "Clipboard keeps recency order")
        searchSession.searchText = "SEC"
        check(launcher.results.length === 1 && launcher.results[0].clipboardId === "13", "Query narrows the history")
        searchSession.searchText = ""
        searchSession.selectedIndex = 1
        let mutation = null
        launcher.clipboard.runMutation = argv => mutation = argv
        launcher.deleteClipboard()
        check(mutation[4] === "13" && mutation[2] === 'cliphist delete "$1"'
            && !mutation[2].includes("13"), "Delete id is an argument")
        check(launcher.clipboard.entries.length === 3, "No optimistic deletion")
        launcher.clipboard.completeLoad("12\tfirst\n14\tthird")
        check(searchSession.selectedIndex === 1 && launcher.results[1].clipboardId === "14", "Select next row")
        launcher.deleteClipboard()
        launcher.clipboard.completeLoad("12\tfirst")
        check(searchSession.selectedIndex === 0, "Last deletion selects previous row")
        searchSession.open = true
        const copies = test.commands.length
        launcher.activate(launcher.results[0])
        const copy = test.commands[test.commands.length - 1]
        check(test.commands.length === copies + 1 && !searchSession.open, "Copy runs once and closes")
        check(copy[4] === "12" && copy[2] === 'cliphist decode "$1" | wl-copy' && !copy[2].includes("12"),
            "Copy id is an argument")
        check(launcher.canDeleteClipboard(3, 3, 3, 3), "Delete at query end")
        check(!launcher.canDeleteClipboard(2, 3, 2, 2), "Delete in query edits text")
        check(!launcher.canDeleteClipboard(3, 3, 0, 3), "Selection edits text")
        launcher.clearClipboard()
        check(launcher.armedAction === "clipboard-clear", "Clear arms")
        launcher.clearClipboard()
        check(JSON.stringify(mutation) === '["cliphist","wipe"]' && launcher.armedAction === "", "Clear confirms")
        launcher.clearClipboard()
        searchSession.searchText = "x"
        check(launcher.armedAction === "", "Clear query disarm")
        searchSession.searchText = ""
        launcher.clearClipboard()
        launcher.closeLauncher()
        check(launcher.armedAction === "", "Escape/close disarms")
        searchSession.mode = "applications"
        check(launcher.armedAction === "", "View disarms")
        searchSession.mode = "clipboard"
        launcher.refresh()
        check(launcher.clipboard.entries.length === 1 && !launcher.showEmpty, "Reload retains previous list")
        searchSession.mode = "applications"
    }
    function checkSearch() {
        launcher.lastPointer = Qt.point(-1, -1)
        check(!launcher.pointerMoved(100, 100), "Surface under stationary pointer only establishes baseline")
        searchSession.selectedIndex = 1
        check(!launcher.pointerMoved(100, 100), "Stationary pointer preserves keyboard choice")
        check(searchSession.selectedIndex === 1, "Keyboard choice unchanged")
        launcher.pointerRow(100, 100, 0)
        check(searchSession.selectedIndex === 1, "Rerank beneath stationary pointer preserves selection")
        launcher.pointerRow(101, 100, 0)
        check(searchSession.selectedIndex === 0, "Pointer movement selects row")
        for (const mode of ["applications", "clipboard"]) {
            searchSession.mode = mode
            searchSession.selectedIndex = 1
            launcher.pointerRow(101, 100, 0)
            check(searchSession.selectedIndex === 1, "Stationary pointer in " + mode)
            launcher.pointerRow(102, 100, 0)
            check(searchSession.selectedIndex === 0, "Moving pointer in " + mode)
            launcher.lastPointer = Qt.point(101, 100)
        }
        searchSession.mode = "applications"

        check(rows("").length > 0 && rows("").every(row => row.provider === "applications"),
            "Empty query contains only apps")
        let found = rows("keyboard shortcuts")
        let setting = found.find(row => row.provider === "settings" && row.id === "shortcuts")
        check(Boolean(setting) && setting.subtitle === "Input & Accessibility", "Settings row and page subtitle")
        launcher.activate(setting)
        check(test.destination === "input/shortcuts", "Settings activation deep links")
        found = rows("Desktop theme")
        check(found[0].title === "Desktop theme" && found[0].provider === "applications", "Application wins equal Settings match")
        check(found.some(row => row.provider === "settings" && row.id === "theme"), "Matching Settings still appears")
        check(launcher.system.actions.length === 7, "Only seven system actions")
        for (const action of launcher.system.actions) {
            const row = rows(action.name).find(row => row.provider === "system" && row.id === action.id)
            check(Boolean(row), "System action searchable: " + action.id)
            searchSession.open = true
            const before = test.commands.length
            launcher.activate(row)
            if (action.guarded) {
                check(test.commands.length === before && searchSession.open, "First Enter only arms")
                check(launcher.rowSubtitle(row).indexOf("Press Enter again") === 0, "Visible confirmation")
                launcher.activate(row)
            }
            check(test.commands.length === before + 1 && !searchSession.open, "Confirmed action executes once and closes")
            check(JSON.stringify(test.commands[test.commands.length - 1]) === JSON.stringify(action.command), "Shared command")
        }
        const restart = rows("restart").find(row => row.provider === "system" && row.id === "restart")
        searchSession.open = true
        launcher.activate(restart)
        searchSession.searchText = "changed"
        check(launcher.armedAction === "", "Query change disarms")
        launcher.activate(restart)
        searchSession.selectedIndex++
        check(launcher.armedAction === "", "Selection change disarms")
        launcher.activate(restart)
        searchSession.dismiss()
        check(launcher.armedAction === "", "Close disarms")
        launcher.system.automaticSignIn = false
        check(launcher.system.actions.find(e => e.id === "logout").name === "Log out", "Password sign-in label")
        check(rows("dnd").find(row => row.id === "dnd-toggle").subtitle === "Critical alerts still appear",
            "Do Not Disturb row states its exception")
    }
    // Windows come from one compositor read per open, are listed only for a
    // query, and sit between applications and Settings rows.
    function checkWindows() {
        launcher.workspaces.lua = true
        launcher.workspaces.contexts = ({ label: id => id === 2 ? ({ text: "Chess", kind: "own" }) : ({ text: "Workspace " + id, kind: "number" }) })
        check(launcher.workspaces.results("").length === 0, "Named workspaces wait for a query")
        const named = launcher.workspaces.results("chess")
        check(named.length === 1 && named[0].title === "Chess" && named[0].subtitle === "Workspace 2", "A named workspace is found by its name")
        const summoned = []
        launcher.workspaces.dispatch = request => summoned.push(request)
        launcher.workspaces.action(named[0]).run()
        check(summoned[0] === "hl.dsp.focus({ workspace = 2, on_current_monitor = true })", "A named workspace is summoned")
        launcher.workspaces.contexts = null
        launcher.windows.lua = true
        launcher.windows.dispatch = request => test.dispatched.push(request)
        launcher.windows.lookup = id => id === "theme-app" ? ({name: "Theme studio", icon: "preferences-desktop-theme"}) : null
        launcher.windows.completeLoad(JSON.stringify([
            {address: "0x55aa01", mapped: true, title: "Desktop theme notes", class: "theme-app",
                workspace: {id: 3, name: "3"}, focusHistoryID: 2},
            {address: "0x55aa02", mapped: true, title: "Desktop theme draft", class: "unknown-client",
                workspace: {id: -98, name: "special:scratch"}, focusHistoryID: 1},
            {address: "0x55aa03", mapped: false, title: "Desktop theme hidden", class: "theme-app",
                workspace: {id: 1, name: "1"}, focusHistoryID: 3},
            {address: "0x55aa04; rm -rf", mapped: true, title: "Desktop theme hostile", class: "theme-app",
                workspace: {id: 1, name: "1"}, focusHistoryID: 4}
        ]))
        check(launcher.windows.windows.length === 2, "Unmapped and unaddressable windows are left out")
        check(rows("").every(row => row.provider !== "windows"), "Empty query lists no windows")
        const found = rows("desktop theme")
        const order = found.map(row => row.provider)
        check(order.indexOf("applications") === 0 && order.lastIndexOf("applications") < order.indexOf("windows")
            && order.lastIndexOf("windows") < order.indexOf("settings"), "Windows rank between applications and Settings")
        const windows = found.filter(row => row.provider === "windows")
        check(windows.length === 2 && windows[0].id === "0x55aa02" && windows[1].id === "0x55aa01",
            "Equal matches order by recent use")
        check(windows[1].subtitle === "Window on workspace 3 · Theme studio" && windows[1].iconName === "preferences-desktop-theme"
            && windows[1].hint === "Switch", "Window row names its workspace and application")
        check(windows[0].subtitle === "Window on a special workspace · unknown-client" && windows[0].iconName === ""
            && windows[0].glyph !== "", "Unknown application falls back to its class and a glyph")
        check(rows("theme studio").some(row => row.id === "0x55aa01"), "Window is found by application name")
        check(rows("unknown-client").some(row => row.id === "0x55aa02"), "Window is found by class")
        searchSession.open = true
        launcher.activate(windows[1])
        check(!searchSession.open && test.dispatched.length === 0, "Switching closes first and focuses afterwards")
        check(JSON.stringify(launcher.windows.action({id: "0x55; exit"})) === "{}", "Malformed address has no action")
        const application = rows("Desktop theme")[0]
        launcher.applications.launch = entry => test.launched.push(String(entry.id))
        searchSession.open = true
        launcher.activate(application)
        check(!searchSession.open && test.launched.length === 0, "Launching closes first")
    }
    function checkDeferred() {
        check(JSON.stringify(test.dispatched) === JSON.stringify(['hl.dsp.focus({ window = "address:0x55aa01" })']),
            "Switching focuses exactly the chosen window")
        check(test.launched.join() === "blankweave-test-theme" && test.recorded.join() === "blankweave-test-theme",
            "Launch runs once and is recorded")
        launcher.windows.lua = false
        let request = ""
        launcher.windows.dispatch = value => request = value
        launcher.windows.action({id: "0x55aa01"}).run()
        check(request === "focuswindow address:0x55aa01", "Legacy configuration uses its own dispatcher")
        launcher.windows.dispatch = value => test.dispatched.push(value)
        launcher.windows.lua = true
    }
    function check(condition, message) {
        if (!condition) throw new Error(message)
    }
    Timer {
        interval: 50; running: true; repeat: true
        onTriggered: {
            try {
                switch (test.step) {
                case 0:
                    const entry = DesktopEntries.applications.values.find(e => e.name === "Blankweave fake terminal")
                    if (!entry) return
                    check(entry.runInTerminal, "DesktopEntry exposes terminal flag")
                    check(entry.command.length === 2 && entry.command[1] === "two words", "Parsed argv drops file field codes")
                    let captured = null
                    Launch.activate(entry, argv => captured = argv)
                    check(JSON.stringify(captured) === JSON.stringify(["ghostty", "--working-directory=/tmp", "-e", "never-launch-this", "two words"]), "Detached launch uses parsed arguments and working directory")
                    test.checkClipboard()
                    test.checkSearch()
                    test.checkWindows()
                    session.screens = [test.displayA, test.displayB]
                    session.focusedScreenName = "A"
                    session.toggle("applications")
                    break
                case 1:
                    test.checkDeferred()
                    check(session.targetName === "A", "Invocation should use focused output")
                    session.searchText = "needle"
                    session.selectedIndex = 3
                    session.focusedScreenName = "B"
                    break
                case 2:
                    check(session.targetName === "A", "Pointer focus moved the open launcher")
                    check(session.searchText === "needle" && session.selectedIndex === 3, "Focus change lost query")
                    session.screens = [test.displayB]
                    break
                case 3:
                    check(session.targetName === "B", "Disconnected output did not fall back")
                    check(session.searchText === "needle" && session.selectedIndex === 3, "Fallback lost query")
                    session.screens = [test.displayA, test.displayB]
                    break
                case 4:
                    check(session.targetName === "B", "Reconnect stole the launcher back")
                    session.screens = []
                    break
                case 5:
                    check(session.open && session.targetScreen === null, "Zero outputs must hide without ending invocation")
                    check(session.searchText === "needle", "Zero outputs lost query")
                    session.screens = [test.displayA, test.displayB]
                    break
                case 6:
                    check(session.targetName === "B" && session.searchText === "needle", "Restore did not preserve invocation")
                    session.toggle("applications")
                    check(!session.open, "Same shortcut should dismiss")
                    break
                case 7:
                    session.focusedScreenName = "A"
                    session.toggle("clipboard")
                    break
                case 8:
                    check(session.targetName === "A", "New invocation did not choose new output")
                    check(test.refreshes === 2, "Only new invocations should refresh results")
                    session.searchText = "saved"
                    session.selectedIndex = 1
                    session.screens = [test.displayB]
                    break
                case 9:
                    check(session.targetName === "B" && session.searchText === "saved" && session.selectedIndex === 1,
                          "Clipboard fallback lost selection or query")
                    check(test.refreshes === 2, "Fallback must not refresh clipboard results")
                    session.toggle("applications")
                    break
                case 10:
                    check(session.open && session.targetName === "B", "Switching mode should stay on the same output")
                    check(session.searchText === "" && session.selectedIndex === 0, "Mode switch should reset its search")
                    session.dismiss()
                    session.screens = [test.displayA, test.displayB]
                    session.focusedScreenName = "missing"
                    session.toggle("applications")
                    break
                case 11:
                    check(session.targetName === "A", "Missing focused monitor should use first connected output")
                    check(test.refreshes === 4, "Mode switch and new invocation should each refresh once")
                    launcher.windows.lookup = id => null
                    searchSession.mode = "applications"
                    searchSession.open = true
                    check(launcher.windows.windows.length === 0, "A new open starts without the previous window list")
                    break
                case 12:
                    // The stub hyprctl answers the provider's one read for this open.
                    if (launcher.windows.windows.length === 0) return
                    check(launcher.windows.windows.map(row => row.address).join() === "0xfeed01,0xfeed02",
                        "Open reads the compositor's window list")
                    searchSession.searchText = "stub"
                    check(launcher.results.filter(row => row.provider === "windows").length === 2, "Read windows are searchable")
                    searchSession.dismiss()
                    check(launcher.windows.windows.length === 0, "Closing drops the window list")
                    searchSession.mode = "clipboard"
                    launcher.clipboard.completeLoad("1\tentry")
                    launcher.clearClipboard()
                    test.armedAt = Date.now()
                    check(launcher.armedAction === "clipboard-clear", "Timeout test arms")
                    break
                case 13:
                    if (Date.now() - test.armedAt < 5200) return
                    check(launcher.armedAction === "", "Clear expires after five seconds")
                    console.log("LAUNCHER_SESSION_PASSED")
                    Qt.quit()
                }
                test.step++
            } catch (error) {
                console.error(String(error))
                Qt.quit()
            }
        }
    }
}
