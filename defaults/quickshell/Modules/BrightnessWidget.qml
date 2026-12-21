import QtQuick
import "../Services/PowerActions.js" as PowerActions
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../Components"
import "../Services"

WidgetFrame {
    id: root
    dataSources: [placementPoller, themePoller, themeStatusPoller]

    readonly property string shellDir: Quickshell.env("HOME") + "/.local/share/blankweave/shell"

    // The bar entry is about the screen it is drawn on; the panel covers
    // every screen, this one first.
    readonly property DisplayBrightness display: ownDisplay
    readonly property var otherScreens: {
        // The bar's screen is cleared before the bar itself is torn down.
        const own = root.bar.screen
        if (!own)
            return []
        const screens = Quickshell.screens
        const others = []
        for (let index = 0; index < screens.length; index++) {
            if (screens[index] !== own && screens[index].name !== own.name)
                others.push(screens[index])
        }
        return others
    }
    property var displays: [ownDisplay]

    // Arrangement, keyed by connector, from monitor-layout.sh. Read when the
    // panel opens and after every change; the script owns the persisted file.
    property var placements: ({})
    property string pendingPlacementConnector: ""
    property string pendingPlacementPosition: ""
    property string pendingScaleConnector: ""
    property string pendingScaleValue: ""
    readonly property var positionChoices: [
        { "id": "left", "label": "Left" },
        { "id": "right", "label": "Right" },
        { "id": "above", "label": "Above" },
        { "id": "below", "label": "Below" },
        { "id": "auto", "label": "Auto" }
    ]

    // What an external display's position is relative to: the built-in panel
    // when there is one, otherwise whatever else is already laid out.
    readonly property string placementAnchor: {
        for (let index = 0; index < root.displays.length; index++) {
            if (root.displays[index].internal)
                return root.displays[index].displayName
        }
        return "other displays"
    }

    // Themes come from theme-apply.sh, the one writer of the selection; the
    // rows are primitive snapshots of its `list` output. `status` says whether
    // the root-only parts (folder colours, boot splash) still need a sync.
    property var themes: []
    property string pendingThemeId: ""
    property bool systemPending: false

    function themeSwatch(row) {
        const modes = Array.isArray(row.modes) ? row.modes : []
        const wanted = root.theme.mode
        for (let index = 0; index < modes.length; index++) {
            if (String(modes[index].mode) === wanted && modes[index].accent)
                return root.theme.cssColor(String(modes[index].accent))
        }
        return null
    }

    function setTheme(themeId) {
        if (themeProcess.running || themeId === root.theme.themeId)
            return

        root.pendingThemeId = themeId
        brightnessPanel.preserveNextClose = true
        themeCloseGuard.restart()
        themeProcess.command = [root.shellDir + "/theme-apply.sh", "set", themeId]
        themeProcess.running = true
    }

    function placementFor(connector) {
        return root.placements[connector] || null
    }

    function setPlacement(connector, position) {
        if (placementProcess.running)
            return

        root.pendingPlacementConnector = connector
        root.pendingPlacementPosition = position
        placementProcess.command = [root.shellDir + "/monitor-layout.sh", "set", connector, position]
        placementProcess.running = true
    }

    // Thirds are stored to six decimals; two are enough to tell choices apart.
    function scaleLabel(scale) { return Math.round(Number(scale) * 100) / 100 + "×" }

    function setScale(connector, scale) {
        if (placementProcess.running)
            return

        root.pendingScaleConnector = connector
        root.pendingScaleValue = String(scale)
        placementProcess.command = [root.shellDir + "/monitor-layout.sh", "set-scale", connector, String(scale)]
        placementProcess.running = true
    }

    function syncDisplays() {
        const list = [ownDisplay]
        for (let index = 0; index < otherDisplays.count; index++)
            list.push(otherDisplays.objectAt(index))
        root.displays = list
    }

    Component.onDestruction: bar.shell.osd.panel(root, "brightness", false)

    visible: true
    iconMark: !display.available ? "display" : "brightness-" + (display.percentage < 34 ? 0 : display.percentage < 67 ? 1 : 2)
    icon: !display.available ? "󰍹" : display.percentage < 34 ? "󰃞" : (display.percentage < 67 ? "󰃟" : "󰃠")
    iconPixelSize: theme.barIconSize - 2
    label: display.available ? display.percentage + "%" : ""
    scrollHint: display.available ? "adjust brightness" : ""
    tooltip: display.available
        ? display.displayName + ": " + display.percentage + "%\nClick for controls"
        : display.displayName + "\nClick for display controls"

    DisplayBrightness {
        id: ownDisplay
        screen: root.bar.screen
        Component.onCompleted: root.bar.shell.brightness.registerDisplay(ownDisplay)
        Component.onDestruction: root.bar.shell.brightness.unregisterDisplay(ownDisplay)
        onStepRequested: value => root.bar.shell.osd.show("brightness", "Brightness · " + value + "%", "󰃟", value / 100)
    }

    Instantiator {
        id: otherDisplays
        model: root.otherScreens
        delegate: DisplayBrightness {
            required property var modelData
            screen: modelData
            active: brightnessPanel.open
        }
        onObjectAdded: (index, object) => root.syncDisplays()
        onObjectRemoved: (index, object) => root.syncDisplays()
    }

    SharedPoller {
        id: placementPoller
        service: root.bar.shell.pollers
        key: "BrightnessWidget:placementPoller"
        command: root.shellDir + "/monitor-layout.sh status"
        interval: 0
        onUpdated: payload => {
            const next = {}
            try {
                const status = JSON.parse(payload)
                const monitors = Array.isArray(status.monitors) ? status.monitors : []
                for (let index = 0; index < monitors.length; index++)
                    next[String(monitors[index].name || "")] = monitors[index]
            } catch (error) {
            }
            root.placements = next
        }
    }

    Process {
        id: placementProcess

        onExited: {
            root.pendingPlacementConnector = ""
            root.pendingPlacementPosition = ""
            root.pendingScaleConnector = ""
            root.pendingScaleValue = ""
            placementPoller.refresh()
        }
    }

    SharedPoller {
        id: themePoller
        service: root.bar.shell.pollers
        key: "BrightnessWidget:themePoller"
        command: root.shellDir + "/theme-apply.sh list"
        interval: 0
        onUpdated: payload => {
            const rows = []
            try {
                const listing = JSON.parse(payload)
                const entries = Array.isArray(listing) ? listing : []
                for (let index = 0; index < entries.length; index++) {
                    rows.push({
                        "invalid": Boolean(entries[index].invalid),
                        "reason": String(entries[index].reason || ""),
                        "id": String(entries[index].id || ""),
                        "name": String(entries[index].name || entries[index].id || ""),
                        "modes": Array.isArray(entries[index].modes) ? entries[index].modes : []
                    })
                }
            } catch (error) {
            }
            root.themes = rows
        }
    }

    SharedPoller {
        id: themeStatusPoller
        service: root.bar.shell.pollers
        key: "BrightnessWidget:themeStatusPoller"
        command: root.shellDir + "/theme-apply.sh status"
        interval: 0
        onUpdated: payload => {
            let pending = false
            try {
                const status = JSON.parse(payload)
                pending = Boolean(status.system && status.system.pending)
            } catch (error) {
            }
            root.systemPending = pending
        }
    }

    Process {
        id: themeProcess

        onExited: {
            root.pendingThemeId = ""
            themeStatusPoller.refresh()
        }
    }

    onPressed: button => {
        if (button === Qt.LeftButton) {
            root.bar.hideTooltip(root)
            brightnessPanel.open = !brightnessPanel.open
        }
    }

    active: brightnessPanel.open

    onScrolled: steps => {
        if (display.available)
            display.step(steps * 2)
    }

    ControlPopup {
        panelId: "display"
        id: brightnessPanel
        bar: root.bar
        theme: root.theme
        anchorItem: root

        onOpenChanged: {
            root.bar.shell.osd.panel(root, "brightness", open)
            if (open) {
                placementPoller.refresh()
                themePoller.refresh()
                themeStatusPoller.refresh()
            }
        }

        ControlPanelHeader {
            theme: root.theme
            atBottom: root.bar.atBottom
            icon: "󰃠"
            title: "Display"
            subtitle: root.displays.length > 1
                ? root.displays.length + " displays"
                : root.display.displayName + (root.display.available ? " · " + root.display.backendName : "")
            actions: [
                { "id": "theme", "label": "Switch color theme", "icon": root.theme.dark ? "󰖙" : "󰖔" }
            ]
            onActionPressed: actionId => {
                if (actionId === "theme") {
                    brightnessPanel.preserveNextClose = true
                    themeCloseGuard.restart()
                    root.bar.run(PowerActions.themeCommand(root.shellDir))
                }
            }
        }

        Repeater {
            model: root.displays

            delegate: ColumnLayout {
                id: displayRow

                required property var modelData
                readonly property var placement: root.placementFor(displayRow.modelData.connector)
                // Only an external display is placed; the internal panel is
                // what it is placed against, and a lone display has nowhere
                // to go.
                readonly property bool placeable: root.displays.length > 1
                    && placement !== null
                    && !placement.internal
                readonly property bool placing: root.pendingPlacementConnector === displayRow.modelData.connector
                readonly property string currentPosition: placing
                    ? root.pendingPlacementPosition
                    : String((placement && placement.position) || "auto")
                readonly property bool scaling: root.pendingScaleConnector === displayRow.modelData.connector
                readonly property string currentScale: scaling
                    ? root.pendingScaleValue
                    : String((placement && placement.scale) || "")
                readonly property real effectiveScale: Number((placement && placement.effectiveScale) || 1)
                readonly property var scaleOptions: placement && Array.isArray(placement.scaleOptions)
                    ? placement.scaleOptions
                    : []

                Layout.fillWidth: true
                spacing: 10
                visible: true

                ControlSectionLabel {
                    theme: root.theme
                    text: root.displays.length > 1
                        ? displayRow.modelData.displayName
                            + (displayRow.modelData.available ? " · " + displayRow.modelData.backendName : "")
                        : displayRow.modelData.displayName
                }

                ControlValueRow {
                    accessibleName: "Brightness for " + displayRow.modelData.displayName
                    id: brightnessControl
                    visible: displayRow.modelData.available
                    theme: root.theme
                    from: 5
                    to: 100
                    value: displayRow.modelData.percentage
                    stepSize: 1
                    valueText: displayRow.modelData.percentage + "%"
                    onValueMoved: value => displayRow.modelData.queuePercentage(value)
                    onValueCommitted: value => displayRow.modelData.commitPercentage(value)
                }

                Text {
                    visible: !displayRow.modelData.available
                    Layout.fillWidth: true
                    text: "Brightness is not available for this display"
                    color: root.theme.textMuted
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.smallTextSize
                    wrapMode: Text.WordWrap
                }

                Binding {
                    target: displayRow.modelData
                    property: "held"
                    value: brightnessControl.pressed
                }

                ControlSectionLabel {
                    visible: displayRow.placement !== null
                    theme: root.theme
                    text: "Scaling · active " + root.scaleLabel(displayRow.effectiveScale)
                }

                Flow {
                    visible: displayRow.placement !== null
                    Layout.fillWidth: true
                    spacing: 5

                    ControlChoice {
                        theme: root.theme
                        text: "Auto · Recommended"
                        selected: displayRow.currentScale === "auto"
                        busy: displayRow.scaling && displayRow.currentScale === "auto"
                        enabled: !placementProcess.running
                        onPressed: root.setScale(displayRow.modelData.connector, "auto")
                    }

                    Repeater {
                        model: displayRow.scaleOptions

                        delegate: ControlChoice {
                            required property var modelData

                            theme: root.theme
                            text: root.scaleLabel(modelData)
                            selected: displayRow.currentScale !== "auto"
                                && Number(displayRow.currentScale) === Number(modelData)
                            busy: displayRow.scaling
                                && Number(displayRow.currentScale) === Number(modelData)
                            enabled: !placementProcess.running
                            onPressed: root.setScale(displayRow.modelData.connector, Number(modelData))
                        }
                    }
                }

                Text {
                    visible: displayRow.placement !== null
                    Layout.fillWidth: true
                    text: displayRow.currentScale === "auto"
                        ? "Hyprland chooses from display density · currently " + root.scaleLabel(displayRow.effectiveScale)
                        : "Logical desktop · "
                            + Math.round(Number((displayRow.placement && displayRow.placement.width) || 0) / displayRow.effectiveScale)
                            + " × "
                            + Math.round(Number((displayRow.placement && displayRow.placement.height) || 0) / displayRow.effectiveScale)
                    color: root.theme.textMuted
                    wrapMode: Text.WordWrap
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.microTextSize
                    renderType: Text.NativeRendering
                }

                ControlSectionLabel {
                    visible: displayRow.placeable
                    theme: root.theme
                    text: "Position relative to " + root.placementAnchor
                }

                RowLayout {
                    visible: displayRow.placeable
                    Layout.fillWidth: true
                    spacing: 5

                    Repeater {
                        model: root.positionChoices

                        delegate: ControlChoice {
                            required property var modelData

                            Layout.fillWidth: true
                            theme: root.theme
                            text: String(modelData.label)
                            selected: displayRow.currentPosition === String(modelData.id)
                            busy: displayRow.placing && displayRow.currentPosition === String(modelData.id)
                            enabled: !placementProcess.running
                            onPressed: root.setPlacement(displayRow.modelData.connector, String(modelData.id))
                        }
                    }
                }
            }
        }

        ControlSectionLabel {
            visible: root.themes.length > 0
            theme: root.theme
            text: "Theme · " + root.theme.mode
        }

        Flow {
            visible: root.themes.length > 0
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: root.themes

                delegate: ControlChoice {
                    required property var modelData

                    theme: root.theme
                    text: String(modelData.name) + (modelData.invalid ? " — " + modelData.reason : "")
                    swatch: root.themeSwatch(modelData)
                    selected: root.theme.themeId === String(modelData.id)
                    busy: root.pendingThemeId === String(modelData.id)
                    enabled: !themeProcess.running && !modelData.invalid
                    onPressed: root.setTheme(String(modelData.id))
                }
            }
        }

        Text {
            visible: root.systemPending
            Layout.fillWidth: true
            text: "Folder colours and boot splash follow on blankweave theme sync"
            color: root.theme.textMuted
            wrapMode: Text.WordWrap
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.microTextSize
            renderType: Text.NativeRendering
        }
        PanelSettingsAction {
            theme: root.theme
            panelKey: "BrightnessWidget"
            bar: root.bar
            panel: brightnessPanel
        }
    }

    Timer {
        id: themeCloseGuard
        interval: 1800
        onTriggered: brightnessPanel.preserveNextClose = false
    }
}
