import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "Bar"
import "Launcher"
import "Services"

// The real bar and its widgets with injected services, in an ordinary window
// because there is no layer shell here. frame.sh drives it over IPC.
ShellRoot {
    id: root

    property Theme theme: Theme { }
    property ShellPreferences preferences: ShellPreferences { }
    property ActiveWindow activeWindow: ActiveWindow { }
    property WindowMap windowMap: WindowMap { enabled: root.preferences.ready }
    property Contexts contexts: Contexts { preferences: root.preferences; windowMap: root.windowMap }
    property PanelSession panels: PanelSession { screens: Quickshell.screens; focusedScreenName: "TEST-1" }
    property NotificationCenter notifications: NotificationCenter { ticking: false; activitiesElsewhere: root.preferences.bar.style === "frame" }
    property QtObject audio: QtObject {
        property bool available: true
        property bool muted: false
        property real volume: .5
        property string outputKey: "fixture"
        property string outputLabel: "Fixture"
        property var outputs: []
        property int generation: 0
        function setVolume(value) { volume = value }
        function setOutputMuted(value) { muted = value }
    }
    property OsdService osd: OsdService { audio: root.audio; focusedScreenName: "TEST-1" }
    property QtObject voxtype: QtObject {
        property bool featureEnabled: true
        property bool available: true
        property string daemonState: "idle"
        property string stateLabel: "Ready"
        property bool busy: false
        function record(action) {}
        function restart() {}
    }
    property QtObject power: QtObject {
        property var holds: []
        property bool ready: true
        property bool available: true
        property string profileName: "Balanced"
        property string profile: "balanced"
        property string error: ""
        property string explanation: ""
        property bool automaticEnabled: false
        property string automaticError: ""
        property string degradation: ""
        property QtObject lowBattery: QtObject { property int warningLevel: 0 }
        function canSelect(profile) { return true }
        function setActive(owner, active) {}
    }
    property QtObject bluetooth: QtObject {
        property var adapter: ({})
        property string error: ""
        property var prompt: null
        property var actionOwner: null
        property string actionName: ""
        property bool enabled: true
        property bool busy: false
        property var deviceRows: []
        property var connectedDevices: []
        function setScanRequest(owner, active) {}
        function cancelForOwner(owner) {}
    }
    property QtObject brightness: QtObject {
        function registerDisplay(display) { display.polling = false; display.active = false }
        function unregisterDisplay(display) {}
    }
    property QtObject agentUsage: QtObject {
        property bool available: false
        property bool low: false
        property var agents: []
        function expired(window) { return false }
        function stale(agent) { return false }
    }
    property NetworkWifi wifi: NetworkWifi { }
    property NetworkConnections connections: NetworkConnections { }
    // One hand-fed source per key instead of helpers reading this machine.
    property QtObject pollers: QtObject {
        property var sources: ({})
        function acquire(key, view) {
            if (!sources[key]) sources[key] = source.createObject(root)
            return sources[key]
        }
        function release(key, view) {}
        function configure(key) {}
    }
    Component {
        id: source
        QtObject {
            property bool ready: false
            property bool running: false
            property bool stale: false
            property string output: ""
            property string error: ""
            property double lastUpdated: 0
            property string staleText: ""
            property string command: ""
            signal updated(string payload)
            function refresh() {}
        }
    }

    Variants {
        id: bars
        model: Quickshell.screens
        delegate: Bar { theme: root.theme; shell: root }
    }

    TestEvent { id: pointer }

    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const child of item.children || []) {
            const found = find(child, name)
            if (found) return found
        }
        return null
    }

    IpcHandler {
        target: "blankweave"
        function dump(): string {
            const bar = bars.instances[0]
            const at = name => root.find(bar.contentItem, name)
            const controls = at("frameControls"), pill = at("frameLivePill"), map = at("frameMiniature"), margin = at("frameMargin")
            const layout = controls ? controls.parent.parent : null
            const buttons = at("frameWorkspaces")
            const numbers = buttons ? buttons.children.map(item => root.find(item, "frameNumber")).filter(Boolean) : []
            return JSON.stringify({
                "style": root.preferences.bar.style, "framed": bar.framed, "height": bar.implicitHeight,
                "zone": bar.exclusiveZone, "shown": bar.barShown, "occupied": bar.occupied,
                "margin": !margin ? "" : Qt.colorEqual(margin.color, root.theme.canvas) ? "canvas"
                    : Qt.colorEqual(margin.color, root.theme.barSurface) ? "glass" : "fading",
                "controls": controls ? controls.opacity : -1, "controlsX": controls ? controls.mapToItem(null, 0, 0).x : -1,
                "live": layout && layout.slotEntry ? layout.slotEntry.live.text : "",
                "level": layout && layout.slotEntry ? layout.slotEntry.level : "",
                "pill": pill ? pill.opacity : -1,
                "windows": map && map.visible ? map.children.length - 1 : 0,
                "numbers": numbers.map(item => item.text),
                "highlighted": numbers.filter(item => Qt.colorEqual(item.color, root.theme.canvas)).map(item => item.text),
                "mapX": map ? map.mapToItem(null, 0, 0).x : -1, "mapWidth": map ? map.width : -1,
                "positions": numbers.map(item => item.mapToItem(null, 0, 0).x),
                "leftEnd": bar.leftSpan.x + bar.leftSpan.width, "rightStart": bar.rightSpan.x, "rightEnd": bar.rightSpan.x + bar.rightSpan.width,
                "name": at("frameName") ? at("frameName").text : "", "nameKind": root.contexts.label(1).kind,
                "overview": bar.overviewCards, "peek": bar.peekShown,
                "cards": root.notifications.displayedCount,
                "panel": root.panels.open ? root.panels.mode : "", "width": bar.width
            })
        }
        function style(value: string): void { root.preferences.bar.style = value }
        function visibility(value: string): void { root.preferences.bar.visibilityMode = value }
        function mic(state: string): void { root.voxtype.daemonState = state }
        function poll(key: string, payload: string): void { root.pollers.acquire(key, null).updated(payload) }
        function stale(key: string, value: bool): void { root.pollers.acquire(key, null).stale = value }
        function activity(request: string): string { return JSON.stringify(root.notifications.activityRequest(request)) }
        function panel(id: string): void { root.panels.request(id) }
        function point(x: int, y: int): void { pointer.mouseMove(bars.instances[0].contentItem, x, y, 0, Qt.NoButton, Qt.NoModifier) }
        function tap(x: int, y: int): void { pointer.mouseClick(bars.instances[0].contentItem, x, y, Qt.LeftButton, Qt.NoModifier, 0) }
        function rename(id: int, text: string): void { root.contexts.rename(id, text) }
        function click(): void {
            const layout = root.find(bars.instances[0].contentItem, "frameControls").parent.parent
            layout.slotEntry.source.pressed(Qt.LeftButton)
        }
        function grab(path: string): void { root.find(bars.instances[0].contentItem, "barContent").grabToImage(result => result.saveToFile(path)) }
    }
}
