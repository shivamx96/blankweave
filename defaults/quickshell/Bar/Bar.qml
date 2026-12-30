import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Components"
import "../Modules"
import "../Services/FrameModel.js" as Frame
import "../Services/Workspaces.js" as Workspaces

PanelWindow {
    id: root

    required property var modelData
    required property var theme
    required property var shell

    property Item tooltipTarget: null
    property Item pendingTooltipTarget: null
    property string tooltipText: ""
    property string pendingTooltipText: ""
    property bool revealHeld: false
    property var visibilityHolds: []
    readonly property bool compact: width < 1700
    readonly property bool veryCompact: width < 1250
    readonly property var preferences: root.shell.preferences.bar
    readonly property string position: String(preferences.position) === "bottom" ? "bottom" : "top"
    readonly property bool atBottom: position === "bottom"
    // The frame replaces the islands with the screen's own margin; everything
    // about the surface, its visibility, and its panels stays the same.
    readonly property bool framed: String(preferences.style) === "frame"
    readonly property var leftSpan: layout.item ? layout.item.leftSpan : ({"x": 0, "width": 0})
    readonly property var centerSpan: layout.item ? layout.item.centerSpan : ({"x": 0, "width": 0})
    readonly property var rightSpan: layout.item ? layout.item.rightSpan : ({"x": 0, "width": 0})
    readonly property string visibilityMode: {
        const requested = String(preferences.visibilityMode)
        return requested === "auto-hide" || requested === "fullscreen"
            ? requested
            : "always"
    }
    readonly property var hyprlandMonitor: Hyprland.monitorFor(root.modelData)
    readonly property var workspaceIds: Workspaces.ids(Hyprland.workspaces ? Hyprland.workspaces.values : [],
        (root.screen && root.screen.name) || "")
    readonly property bool fullscreenHere: Boolean(hyprlandMonitor
        && hyprlandMonitor.activeWorkspace
        && hyprlandMonitor.activeWorkspace.hasFullscreen)
    // A workspace with windows, floating ones included, is a working view.
    readonly property bool occupied: Frame.occupied(hyprlandMonitor ? hyprlandMonitor.activeWorkspace : null)
    readonly property bool concealable: visibilityMode === "auto-hide"
        || (visibilityMode === "fullscreen" && fullscreenHere)
    readonly property bool popupHeld: visibilityHolds.length > 0
    readonly property bool barShown: !concealable || revealHeld || popupHeld || pointed
    // A widget that slides under the pointer takes it from the strip beneath,
    // so the content's own handler, which its children cannot shadow, counts too.
    readonly property bool pointed: stripHover.hovered || contentHover.hovered
    readonly property int revealThickness: 2
    // Distance from a widget's edge to the screen edge, across the island
    // padding and inset. WidgetFrame reaches it through BarHitGeometry; widgets
    // with their own mouse handling extend their hit areas by it instead.
    readonly property int edgeReach: framed ? Math.ceil((theme.frameHeight - theme.widgetHeight) / 2)
        : theme.barInset + Math.ceil((theme.barHeight - theme.widgetHeight) / 2)

    screen: modelData
    color: "transparent"
    // The surface spans the edge band: the inset gap plus the islands in it.
    // The frame's margin reaches the edge itself.
    implicitHeight: framed ? theme.frameHeight : theme.barInset + theme.barHeight
    exclusiveZone: visibilityMode === "auto-hide"
        || (visibilityMode === "fullscreen" && fullscreenHere)
        ? 0
        : implicitHeight
    // Input is the edge strip plus each group's column of the band, from the
    // screen edge to the group's far side, so the gaps between them pass
    // clicks through while the edge above a group still reaches its widgets
    // (see BarHitGeometry). The columns share barInput's vertical extent,
    // which follows the slide.
    mask: Region {
        x: 0
        y: barInput.y
        width: root.width
        height: root.revealThickness

        Region { x: root.leftSpan.x; y: barInput.y; width: root.leftSpan.width; height: barInput.height }
        Region { x: root.centerSpan.x; y: barInput.y; width: root.centerSpan.width; height: barInput.height }
        Region { x: root.rightSpan.x; y: barInput.y; width: root.rightSpan.width; height: barInput.height }
    }
    surfaceFormat.opaque: false

    anchors {
        top: !root.atBottom
        bottom: root.atBottom
        left: true
        right: true
    }

    WlrLayershell.namespace: "blankweave-bar"
    // Hyprland suppresses Top layers behind fullscreen clients. Overlay keeps
    // "always" honest and makes the concealed edge reachable in hide modes. It
    // is not switched on demand: a layer change waits for the surface's next
    // frame, and a suppressed surface may never get one.
    WlrLayershell.layer: WlrLayer.Overlay

    function setVisibilityHold(owner, held) {
        const next = []
        for (let index = 0; index < root.visibilityHolds.length; index++) {
            if (root.visibilityHolds[index] !== owner)
                next.push(root.visibilityHolds[index])
        }
        if (held)
            next.push(owner)
        root.visibilityHolds = next

        if (held)
            concealTimer.stop()
        else
            root.scheduleConceal()
    }

    function scheduleConceal() {
        if (!root.concealable) {
            root.revealHeld = false
            concealTimer.stop()
        }
        else if (!root.pointed && !root.popupHeld)
            concealTimer.restart()
    }

    onConcealableChanged: scheduleConceal()
    onPointedChanged: {
        if (pointed) {
            revealHeld = true
            concealTimer.stop()
        }
        else {
            scheduleConceal()
        }
    }

    function hitBounds(target) {
        return layout.item ? layout.item.hitBounds(target) : Qt.rect(0, 0, target.width, target.height)
    }

    function run(command) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/share/blankweave/shell/open-default.sh", "command"].concat(command))
    }

    function showTooltip(target, text) {
        pendingTooltipTarget = target
        pendingTooltipText = String(text || "")
        tooltipTimer.restart()
    }

    function hideTooltip(target) {
        if (pendingTooltipTarget === target) {
            pendingTooltipTarget = null
            pendingTooltipText = ""
            tooltipTimer.stop()
        }
        if (tooltipTarget === target) {
            tooltipTarget = null
            tooltipText = ""
        }
    }

    Timer {
        id: concealTimer
        interval: 650
        onTriggered: {
            if (!root.pointed && !root.popupHeld)
                root.revealHeld = false
        }
    }

    // Keep edge input separate from the painted bar so concealment leaves
    // no visible border over fullscreen content. Follow the slide animation.
    Item {
        id: barInput

        x: 0
        y: root.atBottom ? parent.height - height : 0
        width: parent.width
        height: Math.max(root.revealThickness, barContent.height - Math.abs(barContent.y))

        HoverHandler { id: stripHover }
    }

    Item {
        id: barContent
        objectName: "barContent"

        x: 0
        y: root.barShown
            ? 0
            : (root.atBottom ? root.implicitHeight : -root.implicitHeight)
        width: parent.width
        height: parent.height

        // Fade with the visible portion so the accent border cannot linger
        // on its own in the final frames. Input remains on barInput.
        opacity: Math.max(0, Math.min(1, (height - Math.abs(y)) / Math.max(1, height)))

        Behavior on y {
            NumberAnimation {
                duration: Math.round(root.theme.motionDuration * 190 / 150)
                easing.type: root.barShown ? Easing.OutCubic : Easing.InCubic
            }
        }

        HoverHandler { id: contentHover }

        Loader {
            id: layout
            anchors.fill: parent
            // Wait for the saved style, so the other one never flashes at sign-in.
            active: root.shell.preferences.ready
            sourceComponent: root.framed ? frameLayout : islandsLayout
        }
        // Where the workspace overview hangs from, in either style.
        Item { id: contextsAnchor; x: root.leftSpan.x; width: 1; height: parent.height }

        Component { id: islandsLayout; IslandsLayout { bar: root; theme: root.theme } }
        Component { id: frameLayout; FrameLayout { bar: root; theme: root.theme } }

        Timer {
            id: tooltipTimer
            interval: 420
            onTriggered: {
                root.tooltipTarget = root.pendingTooltipTarget
                root.tooltipText = root.pendingTooltipText
            }
        }
    }

    function toggleContexts() { contextsPanel.open = !contextsPanel.open }
    ContextsPanel {
        id: contextsPanel
        bar: root
        theme: root.theme
        anchorItem: contextsAnchor
    }
    // For the tests: how many workspaces the open overview shows.
    readonly property int overviewCards: contextsPanel.cardCount + contextsPeek.cardCount
    readonly property bool peekShown: contextsPeek.shown
    ContextsPeek {
        id: contextsPeek
        bar: root
        theme: root.theme
        anchorItem: contextsAnchor
        pointed: Boolean(layout.item && layout.item.placesPointed)
    }

    PopupWindow {
        id: tooltipWindow

        visible: root.tooltipTarget !== null && root.tooltipText !== ""
        color: "transparent"
        // Placed like ControlPopup: popupGap from the islands, kept as a
        // transparent margin on the bar side when the bar is at the bottom.
        readonly property int barClearance: root.atBottom ? root.theme.popupGap : 0

        implicitWidth: Math.min(420, tooltipLabel.implicitWidth + 24)
        implicitHeight: tooltipLabel.implicitHeight + 18 + barClearance

        anchor {
            id: tooltipAnchor
            window: root
            adjustment: PopupAdjustment.Slide
            edges: root.atBottom
                ? (Edges.Bottom | Edges.Left)
                : (Edges.Top | Edges.Left)
            gravity: root.atBottom
                ? (Edges.Top | Edges.Right)
                : (Edges.Bottom | Edges.Right)
            rect.width: 1
            rect.height: 1

            onAnchoring: {
                const target = root.tooltipTarget
                if (!target)
                    return

                const point = root.contentItem.mapFromItem(
                    target,
                    target.width / 2 - tooltipWindow.implicitWidth / 2,
                    0
                )
                const inset = root.theme.barInset
                tooltipAnchor.rect.x = Math.round(Math.max(inset, Math.min(point.x, root.width - tooltipWindow.implicitWidth - inset)))
                tooltipAnchor.rect.y = root.atBottom ? 0 : root.height + root.theme.popupGap
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.bottomMargin: tooltipWindow.barClearance
            radius: root.theme.widgetRadius
            color: root.theme.surfaceRaised
            border.width: 1
            border.color: root.theme.outlineStrong

            Text {
                id: tooltipLabel
                anchors.centerIn: parent
                width: Math.min(396, implicitWidth)
                text: root.tooltipText
                color: root.theme.text
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.smallTextSize
                lineHeight: 1.2
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                renderType: Text.NativeRendering
            }
        }
    }
}
