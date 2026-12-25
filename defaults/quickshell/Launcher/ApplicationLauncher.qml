import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "../Components"
import "Clipboard.js" as Clipboard
import "Match.js" as Match

PanelWindow {
    id: root

    required property LauncherSession session
    readonly property var targetScreen: session.targetScreen
    required property var theme
    readonly property bool open: session.open
    // "applications" or "clipboard". The two views are peers: the first is
    // everything that can be searched for and acted on, the second is history
    // read from cliphist once per open, so they refresh independently.
    readonly property string mode: session.mode
    readonly property bool clipboardMode: root.mode === "clipboard"
    readonly property var modes: [
        { "id": "applications", "label": "Applications" },
        { "id": "clipboard", "label": "Clipboard" }
    ]

    // Every row comes from a provider. A view is an ordered list of them, and
    // that order is the ranking between sources: a provider's rows sort ahead
    // of the next one's, whatever their scores.
    property var usage: null
    readonly property var applicationEntries: DesktopEntries.applications
        ? DesktopEntries.applications.values
        : []
    readonly property ApplicationsProvider applications: ApplicationsProvider {
        entries: root.applicationEntries
        usage: root.usage
    }
    property var contexts: null
    readonly property ContextsProvider workspaces: ContextsProvider { contexts: root.contexts }
    readonly property WindowsProvider windows: WindowsProvider { }
    readonly property SettingsProvider settings: SettingsProvider { }
    readonly property SystemActionsProvider system: SystemActionsProvider { }
    readonly property ClipboardProvider clipboard: ClipboardProvider {
        onReloaded: index => root.session.selectedIndex = root.clampSelection(
            index >= 0 ? index : root.session.selectedIndex)
    }
    readonly property var views: ({
        "applications": [root.applications, root.workspaces, root.windows, root.settings, root.system],
        "clipboard": [root.clipboard]
    })
    function providersFor(mode) {
        return root.views[mode] || []
    }
    readonly property var results: root.collect(root.providersFor(root.mode), root.session.searchText)
    readonly property bool showEmpty: Clipboard.showEmpty(root.results.length,
        root.clipboardMode, root.clipboard.loaded, root.clipboard.loading)

    // Injectable executor keeps isolated tests from running desktop actions.
    property var executeCommand: command => Quickshell.execDetached(command)
    property string armedAction: ""
    onOpenChanged: {
        armedAction = ""
        lastPointer = Qt.point(-1, -1)
        if (!open) {
            for (const mode in root.views)
                root.views[mode].forEach(provider => provider.reset())
        }
    }
    onArmedActionChanged: {
        if (armedAction === "clipboard-clear") clearTimeout.restart()
        else clearTimeout.stop()
    }
    Timer { id: clearTimeout; interval: 5000; onTriggered: root.armedAction = "" }
    signal settingRequested(string target)
    signal dismissed
    signal modeRequested(string mode)

    screen: targetScreen
    visible: open && targetScreen !== null
    color: "transparent"
    exclusiveZone: 0
    surfaceFormat.opaque: false

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "blankweave-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property point lastPointer: Qt.point(-1, -1)
    function pointerMoved(x, y) {
        const moved = lastPointer.x >= 0 && (lastPointer.x !== x || lastPointer.y !== y)
        lastPointer = Qt.point(x, y)
        return moved
    }
    function pointerRow(x, y, index) {
        if (pointerMoved(x, y) && index >= 0) root.session.selectedIndex = index
    }
    HoverHandler {
        onPointChanged: {
            // Scene coordinates: the handler's parent is the window's content
            // item, and the window itself is not an Item to map from.
            const p = point.scenePosition
            const local = resultList.mapFromItem(null, p.x, p.y)
            if (local.x < 0 || local.x >= resultList.width || local.y < 0 || local.y >= resultList.height) { root.pointerRow(p.x, p.y, -1); return }
            const index = resultList.indexAt(local.x + resultList.contentX, local.y + resultList.contentY)
            root.pointerRow(p.x, p.y, index)
        }
    }

    function collect(providers, value) {
        const query = Match.normalized(value)
        const ranked = []
        providers.forEach((provider, band) => {
            if (!query && !provider.listsWhenEmpty)
                return
            provider.results(query).forEach(row => {
                row.provider = provider.providerId
                row.band = band
                ranked.push(row)
            })
        })
        ranked.sort((left, right) => {
            if (left.band !== right.band)
                return left.band - right.band
            if (left.score !== right.score)
                return left.score - right.score
            return String(left.title).localeCompare(String(right.title))
                || String(left.id).localeCompare(String(right.id))
        })
        return ranked
    }

    function providerOf(row) {
        const providers = root.providersFor(root.mode)
        for (let index = 0; index < providers.length; index++) {
            if (providers[index].providerId === row.provider)
                return providers[index]
        }
        return null
    }

    function rowSubtitle(row) {
        if (!row)
            return ""
        if (row.guarded && root.armedAction === row.id)
            return "Press Enter again to " + String(row.title).toLowerCase()
        return String(row.subtitle || "")
    }

    function clampSelection(value) {
        if (root.results.length === 0)
            return 0
        return Math.max(0, Math.min(root.results.length - 1, value))
    }

    function moveSelection(offset) {
        root.session.selectedIndex = root.clampSelection(root.session.selectedIndex + offset)
        Qt.callLater(() => resultList.positionViewAtIndex(
            root.session.selectedIndex,
            ListView.Contain
        ))
    }

    function activate(row) {
        const provider = row ? root.providerOf(row) : null
        if (!provider)
            return
        if (row.guarded && root.armedAction !== row.id) {
            root.armedAction = row.id
            return
        }
        root.armedAction = ""
        const action = provider.action(row) || {}
        if (action.setting) {
            root.settingRequested(action.setting)
            return
        }
        root.dismissed()
        if (action.command)
            root.executeCommand(action.command)
        if (action.run)
            Qt.callLater(action.run)
    }

    function closeLauncher() {
        root.armedAction = ""
        root.dismissed()
    }

    function selectMode(next) {
        if (next === root.mode)
            return
        root.modeRequested(next)
    }

    function cycleMode(offset) {
        const index = root.modes.findIndex(item => item.id === root.mode)
        const count = root.modes.length
        root.selectMode(root.modes[(index + offset + count) % count].id)
    }

    // The session signal can precede re-evaluation of this window's bindings.
    // Read the authoritative mode directly when asking providers to refresh.
    function refresh() {
        root.providersFor(root.session.mode).forEach(provider => provider.refresh())
        Qt.callLater(() => searchField.forceActiveFocus())
    }

    function canDeleteClipboard(cursor, length, selectionStart, selectionEnd) {
        return root.clipboardMode && Clipboard.canDelete(cursor, length, selectionStart, selectionEnd)
    }

    function deleteClipboard() {
        if (!root.clipboardMode) return
        const index = root.session.selectedIndex
        if (root.clipboard.remove(root.results[index], index)) root.armedAction = ""
    }

    function clearClipboard() {
        if (!root.clipboardMode || root.clipboard.busy || !root.clipboard.entries.length) return
        if (root.armedAction !== "clipboard-clear") {
            root.armedAction = "clipboard-clear"
            return
        }
        root.armedAction = ""
        root.clipboard.wipe()
    }

    Connections {
        target: root.session
        function onRefreshRequested() { root.refresh() }
        function onSearchTextChanged() { root.armedAction = "" }
        function onSelectedIndexChanged() { root.armedAction = "" }
        function onModeChanged() { root.armedAction = "" }
    }
    // Changing a PanelWindow's screen can recreate its native surface. Keep
    // the QML search state and restore focus without starting a new query.
    onTargetScreenChanged: if (open && targetScreen !== null) Qt.callLater(() => searchField.forceActiveFocus())

    Rectangle {
        anchors.fill: parent
        color: root.theme.scrim

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeLauncher()
        }
    }

    // Glass over the scrim, which the launcher's layer rule frosts.
    GlassSurface {
        surfaceTheme: root.theme
        id: launcherSurface

        anchors.centerIn: parent
        width: Math.min(620, root.width - 48)
        height: Math.min(680, root.height - 64)
        color: root.theme.panelSurface
        radius: root.theme.panelRadius
        border.width: 1
        border.color: root.theme.outlineStrong

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Item {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30

                    GridLayout {
                        anchors.centerIn: parent
                        columns: 2
                        columnSpacing: 3
                        rowSpacing: 3

                        Repeater {
                            model: 4

                            Rectangle {
                                required property int index
                                Layout.preferredWidth: 8
                                Layout.preferredHeight: 8
                                radius: 2
                                color: index === 0 || index === 3
                                    ? root.theme.accentBright
                                    : root.theme.divider
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Launcher"
                        color: root.theme.text
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.textSize + 2
                        font.weight: Font.Bold
                        font.letterSpacing: 0.2
                        renderType: Text.NativeRendering
                    }

                    Text {
                        text: {
                            if (root.session.searchText.trim() !== "")
                                return root.results.length + (root.clipboardMode
                                    ? " matching entries"
                                    : " matching results")
                            if (root.clipboardMode)
                                return "Recent first · " + root.clipboard.entries.length + " entries"
                            return "Quick launch · " + root.applicationEntries.length + " installed"
                        }
                        color: root.theme.textMuted
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.microTextSize
                        renderType: Text.NativeRendering
                    }
                }

                Item { Layout.fillWidth: true }

                // The only two keys here that are not already obvious from a
                // search list, kept as legends rather than a hint row.
                Text {
                    text: "Ctrl+Tab   Esc"
                    color: root.theme.textMuted
                    font.family: root.theme.monoFontFamily
                    font.pixelSize: root.theme.microTextSize
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }
            }

            ControlTabs {
                theme: root.theme
                currentId: root.mode
                tabs: root.modes
                onSelected: tabId => root.selectMode(tabId)
            }

            TextField {
                id: searchField

                Layout.fillWidth: true
                Layout.preferredHeight: 46
                leftPadding: 42
                rightPadding: 14
                placeholderText: root.clipboardMode
                    ? "Search clipboard history"
                    : "Search applications, windows, settings, and actions"
                text: root.session.searchText
                color: root.theme.text
                placeholderTextColor: root.theme.textMuted
                selectionColor: root.theme.accentBright
                selectedTextColor: root.theme.surfaceRaised
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.textSize + 1
                renderType: Text.NativeRendering

                onTextEdited: {
                    root.session.searchText = text
                    root.session.selectedIndex = 0
                }

                onAccepted: {
                    if (root.results.length > 0)
                        root.activate(root.results[root.session.selectedIndex])
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.closeLauncher()
                        event.accepted = true
                    }
                    else if (event.key === Qt.Key_Delete
                        && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                        && root.canDeleteClipboard(
                        searchField.cursorPosition, searchField.length,
                        searchField.selectionStart, searchField.selectionEnd)) {
                        root.deleteClipboard()
                        event.accepted = true
                    }
                    else if (event.key === Qt.Key_Down) {
                        root.moveSelection(1)
                        event.accepted = true
                    }
                    else if (event.key === Qt.Key_Up) {
                        root.moveSelection(-1)
                        event.accepted = true
                    }
                    // Qt delivers Shift+Tab as Key_Backtab, so both keys have
                    // to be recognised for the reverse direction to work.
                    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        const reverse = event.key === Qt.Key_Backtab
                            || (event.modifiers & Qt.ShiftModifier)
                        const direction = reverse ? -1 : 1
                        if (event.modifiers & Qt.ControlModifier)
                            root.cycleMode(direction)
                        else
                            root.moveSelection(direction)
                        event.accepted = true
                    }
                }

                background: Rectangle {
                    color: searchField.activeFocus
                        ? root.theme.accentSurface
                        : "transparent"
                    radius: root.theme.widgetRadius
                    border.width: 1
                    border.color: searchField.activeFocus
                        ? root.theme.accentBright
                        : root.theme.outlineStrong
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰍉"
                    color: root.theme.accentBright
                    font.family: root.theme.iconFontFamily
                    font.pixelSize: root.theme.controlIconSize
                    renderType: Text.NativeRendering
                }
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (root.session.searchText.trim() !== "")
                        return root.results.length + (root.results.length === 1 ? " result" : " results")
                    return root.clipboardMode
                        ? "Clipboard history · newest first"
                        : "All applications · recently used first"
                }
                color: root.theme.textMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.microTextSize
                font.weight: Font.DemiBold
                font.letterSpacing: 0.2
                renderType: Text.NativeRendering
            }

            RowLayout {
                visible: root.clipboardMode
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "ENTER copy · DEL / SHIFT+DEL delete at query end"
                    color: root.theme.textMuted
                    font.family: root.theme.monoFontFamily
                    font.pixelSize: root.theme.microTextSize
                }
                Button {
                    text: root.armedAction === "clipboard-clear"
                        ? "Confirm clear " + root.clipboard.entries.length + " entries" : "Clear history"
                    enabled: root.clipboard.entries.length > 0 && !root.clipboard.busy
                    onClicked: root.clearClipboard()
                    onActiveFocusChanged: if (!activeFocus && root.armedAction === "clipboard-clear") root.armedAction = ""
                }
            }

            ListView {
                id: resultList

                visible: root.results.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: root.results
                currentIndex: root.session.selectedIndex
                clip: true
                spacing: 5
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                highlightMoveDuration: 0

                ScrollBar.vertical: ScrollBar {
                    background: Rectangle { color: "transparent" }
                    policy: ScrollBar.AsNeeded
                    width: 4

                    contentItem: Rectangle {
                        implicitWidth: 2
                        radius: width / 2
                        color: root.theme.accentBright
                        opacity: 0.72
                    }
                }

                delegate: Item {
                        id: resultCard

                        required property int index
                        required property var modelData
                        readonly property bool selected: index === root.session.selectedIndex

                        width: resultList.width - 10
                        height: 50

                        Rectangle {
                            anchors.fill: parent
                            radius: root.theme.widgetRadius
                            color: resultCard.selected
                                ? root.theme.accentSurface
                                : (resultMouse.containsMouse ? root.theme.surfaceHover : "transparent")
                            border.width: resultCard.selected || resultMouse.containsMouse ? 1 : 0
                            border.color: resultCard.selected
                                ? root.theme.accentBright
                                : root.theme.outline
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: resultCard.selected ? 30 : 14
                            radius: 1
                            color: resultCard.selected
                                ? root.theme.accentBright
                                : root.theme.divider

                            Behavior on height { NumberAnimation { duration: Math.round(root.theme.motionDuration * 130 / 150) } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 11

                            IconImage {
                                visible: Boolean(resultCard.modelData.iconName)
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                source: resultCard.modelData.iconName
                                    ? Quickshell.iconPath(
                                        String(resultCard.modelData.iconName),
                                        "application-x-executable"
                                    )
                                    : ""
                                mipmap: true
                            }

                            Text {
                                visible: !resultCard.modelData.iconName
                                Layout.preferredWidth: 30
                                horizontalAlignment: Text.AlignHCenter
                                text: String(resultCard.modelData.glyph || "")
                                color: resultCard.selected
                                    ? root.theme.accentBright
                                    : root.theme.textMuted
                                font.family: root.theme.iconFontFamily
                                font.pixelSize: root.theme.controlIconSize
                                renderType: Text.NativeRendering
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: String(resultCard.modelData.title || "")
                                    color: resultCard.selected
                                        ? root.theme.accentBright
                                        : root.theme.text
                                    elide: Text.ElideRight
                                    font.family: resultCard.modelData.mono
                                        ? root.theme.monoFontFamily
                                        : root.theme.fontFamily
                                    font.pixelSize: root.theme.smallTextSize
                                    font.weight: resultCard.modelData.mono ? Font.Normal : Font.DemiBold
                                    renderType: Text.NativeRendering
                                }

                                Text {
                                    visible: text !== ""
                                    Layout.fillWidth: true
                                    text: root.rowSubtitle(resultCard.modelData)
                                    color: root.theme.textMuted
                                    elide: Text.ElideRight
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: root.theme.microTextSize
                                    renderType: Text.NativeRendering
                                }
                            }

                            Text {
                                visible: resultCard.selected
                                text: String(resultCard.modelData.hint || "Enter")
                                color: root.theme.accentBright
                                font.family: root.theme.monoFontFamily
                                font.pixelSize: root.theme.microTextSize
                                font.weight: Font.DemiBold
                                renderType: Text.NativeRendering
                            }
                        }

                        MouseArea {
                            id: resultMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Selection follows the root pointer tracker, never hover entry.
                            onClicked: root.activate(resultCard.modelData)
                        }
                }
            }

            ColumnLayout {
                visible: root.showEmpty
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Item { Layout.fillHeight: true }

                Text {
                    Layout.fillWidth: true
                    text: root.clipboardMode ? "󰅌" : "󰍉"
                    color: root.theme.textMuted
                    horizontalAlignment: Text.AlignHCenter
                    font.family: root.theme.iconFontFamily
                    font.pixelSize: root.theme.heroIconSize + 4
                    renderType: Text.NativeRendering
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!root.clipboardMode)
                            return "No matching results"
                        if (!root.clipboard.available)
                            return "Clipboard history unavailable"
                        return root.session.searchText.trim() === ""
                            ? "Clipboard history is empty"
                            : "No matching entries"
                    }
                    color: root.theme.text
                    horizontalAlignment: Text.AlignHCenter
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.smallTextSize
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!root.clipboardMode)
                            return "Try another name, window title, or keyword."
                        if (!root.clipboard.available)
                            return "cliphist is not running or returned an error."
                        return "Copy something and it will appear here."
                    }
                    color: root.theme.textMuted
                    horizontalAlignment: Text.AlignHCenter
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.microTextSize
                    renderType: Text.NativeRendering
                }

                Item { Layout.fillHeight: true }
            }
        }
    }
}
