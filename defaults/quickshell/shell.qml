import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "Bar"
import "Launcher"
import "Modules"
import "Services"
import "Services/BarWidgets.js" as BarWidgets
import "Settings"

ShellRoot {
    id: root

    // Policy persists independently of the Settings window. A fresh process also
    // picks up clock and timezone changes for quiet hours.
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { if (!notificationPolicy.running) notificationPolicy.running = true } }
    Process {
        id: notificationPolicy
        command: ["python3", Quickshell.env("HOME") + "/.local/share/blankweave/shell/notification-settings.py", "tick"]
        onExited: root.reloadNotificationPolicy()
    }

    property NotificationService notifications: NotificationService {
        idle: idleMonitor.isIdle
        // The slot speaks through the notifications widget, so only while that is in the bar.
        activitiesElsewhere: root.framed && !BarWidgets.hidden(root.preferences.bar.hiddenWidgets).includes("notifications")
    }
    // Hold a notification the user has not had the chance to see.
    IdleMonitor { id: idleMonitor; timeout: 120; enabled: root.notifications.displayedCount > 0 }
    function reloadNotificationPolicy() { root.notifications.reloadPolicy() }
    Variants {
        model: Quickshell.screens
        delegate: NotificationToast { modelData: modelData; theme: root.theme; center: root.notifications; panels: root.panels }
    }
    property Theme theme: Theme { }
    property LauncherUsage launcherUsage: LauncherUsage { }
    property ShellPreferences preferences: ShellPreferences { }
    FileView {
        id: welcomeMarker
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/blankweave/welcome-eligible"
        printErrors: false
        onLoaded: root.welcome.eligible = text().trim() === "eligible"
    }
    property WelcomeState welcome: WelcomeState {
        preferences: root.preferences
        busy: Hyprland.activeToplevel !== null
        blocked: root.live.waits("welcome") || launcherSession.open || settingsWindow.visible || root.panels.open
    }
    Variants {
        model: Quickshell.screens
        delegate: WelcomeToast { modelData: modelData; theme: root.theme; welcome: root.welcome }
    }
    // One transient toast at the bottom centre at a time; LiveQueue owns the order.
    property LiveQueue live: LiveQueue {
        battery: root.power.lowBattery.warningLevel > 0
        welcome: root.welcome.visible
        dictation: root.osd.panels.some(panel => panel.kind === "dictation")
        osd: root.osd.open
    }
    property Voxtype voxtype: Voxtype { }
    property PowerService power: PowerService { }
    property AudioService audio: AudioService { }
    property OsdService osd: OsdService {
        audio: root.audio
        focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : (Quickshell.screens[0]?.name || "")
        blocked: root.live.waits("osd")
    }
    property BrightnessRouter brightness: BrightnessRouter {
        osd: root.osd
        screens: Quickshell.screens
        focusedScreenName: root.osd.focusedScreenName
    }
    Variants {
        model: Quickshell.screens
        delegate: OsdToast { modelData: modelData; theme: root.theme; feedback: root.osd; panels: root.panels }
    }
    // Held Super: hypr/legend.lua decides when, this shows what.
    property LegendService legend: LegendService {
        enabled: root.preferences.shortcutLegend
        blocked: launcherSession.open || root.panels.open
        focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : (Quickshell.screens[0]?.name || "")
    }
    Variants {
        model: Quickshell.screens
        delegate: LegendOverlay { modelData: modelData; theme: root.theme; legend: root.legend; panels: root.panels }
    }
    property ActiveWindow activeWindow: ActiveWindow { }
    // Window positions, for workspace names, the overview, and the miniatures.
    property WindowMap windowMap: WindowMap { enabled: root.preferences.ready }
    property Contexts contexts: Contexts { preferences: root.preferences; windowMap: root.windowMap }
    readonly property bool framed: preferences.ready && preferences.bar.style === "frame"
    Variants {
        model: root.framed ? Quickshell.screens : []
        delegate: FrameCanvas { theme: root.theme }
    }
    property WirelessControls wireless: WirelessControls { wifi: root.wifi; bluetooth: root.bluetooth; connections: root.connections }
    property NetworkConnections connections: NetworkConnections { }
    property NetworkWifi wifi: NetworkWifi { }
    property BluetoothService bluetooth: BluetoothService { }
    property PollerService pollers: PollerService { }
    property AgentUsage agentUsage: AgentUsage { }
    LauncherSession {
        id: launcherSession
        screens: Quickshell.screens
        focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }

    // Reuse the launcher's focused-output selection and hotplug fallback policy.
    property PanelSession panels: PanelSession {
        onOpenChanged: if (open) root.closeLauncher()
        screens: Quickshell.screens
        focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }

    readonly property var powerMenu: panels

    function togglePanel(id) {
        root.panels.request(id)
        if (root.panels.open) root.closeLauncher()
    }

    function togglePower() {
        root.closeLauncher()
        root.togglePanel("power")
    }

    function openSettings(target) {
        root.welcome.activity()
        root.closeLauncher()
        settingsWindow.openSettings(target || "")
    }

    SettingsWindow {
        id: settingsWindow
        theme: root.theme
        preferences: root.preferences
        power: root.power
        sound: root.audio
        voice: root.voxtype
        wireless: root.wireless
        connections: root.connections
        wifi: root.wifi
        bluetooth: root.bluetooth
    }

    function toggleLauncher(mode) {
        root.welcome.activity()
        root.panels.dismiss()
        launcherSession.toggle(mode || "applications")
    }

    function closeLauncher() {
        launcherSession.dismiss()
    }

    Variants {
        model: Quickshell.screens

        delegate: Bar {
            theme: root.theme
            shell: root
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: VoxtypeTranscriptToast {
            modelData: modelData
            theme: root.theme
            voice: root.voxtype
            osd: root.osd
            suppressed: root.live.waits("dictation")
            panels: root.panels
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: LowBatteryToast {
            modelData: modelData
            theme: root.theme
            power: root.power
            panels: root.panels
        }
    }

    ApplicationLauncher {
        contexts: root.contexts
        theme: root.theme
        usage: root.launcherUsage
        session: launcherSession
        onSettingRequested: target => root.openSettings(target)
        onDismissed: root.closeLauncher()
        onModeRequested: next => launcherSession.mode = next
    }

    IpcHandler {
        target: "blankweave"

        function volume(action: string): void { root.osd.volume(action) }
        function micMute(): void { root.osd.micMute() }
        function brightness(action: string): void { root.brightness.adjust(action) }

        // Read by notification-settings.py for the Settings mute list.
        function notificationApps(): string { return JSON.stringify(root.notifications.apps) }
        // `blankweave activity` posts work in progress; request and reply are JSON.
        function activity(request: string): string { return JSON.stringify(root.notifications.activityRequest(request)) }
        function notification(action: string): void {
            const newest = root.notifications.popups[0]
            if (action === "clear") root.notifications.dismissAll()
            else if (newest && action === "open") root.notifications.activate(newest.key)
            else if (newest && action === "dismiss") root.notifications.dismiss(newest.key)
        }

        // hypr/legend.lua reports "hold" once Super has been held alone, then "release".
        function legend(action: string): void { root.legend.request(action) }

        function welcome() { settingsWindow.visible = false; root.closeLauncher(); root.panels.dismiss(); root.welcome.reopen() }

        function reload() {
            Quickshell.reload(true)
        }

        function launcher() {
            root.toggleLauncher("applications")
        }

        function clipboard() {
            root.toggleLauncher("clipboard")
        }

        function panel(id: string): void { root.togglePanel(id) }

        function power() {
            root.togglePower()
        }

        // IpcHandler requires exact arity; preserve the legacy zero-argument method.
        function settingsTarget(target: string): void { root.openSettings(target) }

        function settings() {
            root.openSettings()
        }
    }
}
