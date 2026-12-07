import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Components"
import "../Components/BarHitGeometry.js" as HitGeometry
import "../Modules"
import "../Services/BarWidgets.js" as Widgets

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
    readonly property string visibilityMode: {
        const requested = String(preferences.visibilityMode)
        return requested === "auto-hide" || requested === "fullscreen"
            ? requested
            : "always"
    }
    readonly property var hyprlandMonitor: Hyprland.monitorFor(root.modelData)
    readonly property bool fullscreenHere: Boolean(hyprlandMonitor
        && hyprlandMonitor.activeWorkspace
        && hyprlandMonitor.activeWorkspace.hasFullscreen)
    readonly property bool concealable: visibilityMode === "auto-hide"
        || (visibilityMode === "fullscreen" && fullscreenHere)
    readonly property bool popupHeld: visibilityHolds.length > 0
    readonly property bool barShown: !concealable || revealHeld || popupHeld || barHover.hovered
    readonly property int revealThickness: 2
    // Distance from a widget's edge to the screen edge, across the island
    // padding and inset. WidgetFrame reaches it through BarHitGeometry; widgets
    // with their own mouse handling extend their hit areas by it instead.
    readonly property int edgeReach: theme.barInset + Math.ceil((theme.barHeight - theme.widgetHeight) / 2)

    screen: modelData
    color: "transparent"
    // The surface spans the edge band: the inset gap plus the islands in it.
    implicitHeight: theme.barInset + theme.barHeight
    exclusiveZone: visibilityMode === "auto-hide"
        || (visibilityMode === "fullscreen" && fullscreenHere)
        ? 0
        : implicitHeight
    // Input is the edge strip plus each island's column of the band, from the
    // screen edge to the island's far side, so the gaps between islands pass
    // clicks through while the edge above an island still reaches its widgets
    // (see BarHitGeometry). The columns share barInput's vertical extent,
    // which follows the slide.
    mask: Region {
        x: 0
        y: barInput.y
        width: root.width
        height: root.revealThickness

        Region { x: leftGlass.x; y: barInput.y; width: leftGlass.width; height: barInput.height }
        Region { x: centerGlass.x; y: barInput.y; width: centerGlass.width; height: barInput.height }
        Region { x: rightGlass.x; y: barInput.y; width: rightGlass.width; height: barInput.height }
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
    // "always" honest and makes the concealed edge reachable in hide modes.
    WlrLayershell.layer: root.fullscreenHere ? WlrLayer.Overlay : WlrLayer.Top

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
        else if (!barHover.hovered && !root.popupHeld)
            concealTimer.restart()
    }

    onConcealableChanged: scheduleConceal()

    function hitBounds(target) {
        return HitGeometry.bounds(barContent, target, root.atBottom)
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
            if (!barHover.hovered && !root.popupHeld)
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

        HoverHandler {
            id: barHover

            onHoveredChanged: {
                if (hovered) {
                    root.revealHeld = true
                    concealTimer.stop()
                }
                else {
                    root.scheduleConceal()
                }
            }
        }
    }

    Item {
        id: barContent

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

        // Islands sit in the band at the inset from the screen edge; the band's
        // other side borders the desktop. Each is drawn behind its section.
        readonly property real islandY: root.atBottom ? 0 : root.theme.barInset

        BarIsland {
            id: leftGlass
            surfaceTheme: root.theme
            y: barContent.islandY
            contentX: leftIsland.x
            contentWidth: leftIsland.width
        }
        BarIsland {
            id: centerGlass
            surfaceTheme: root.theme
            y: barContent.islandY
            z: 1
            contentX: centerIsland.x + centerIsland.contentLeft
            contentWidth: Math.max(0, centerIsland.contentRight - centerIsland.contentLeft)
        }
        BarIsland {
            id: rightGlass
            surfaceTheme: root.theme
            y: barContent.islandY
            contentX: rightIsland.x
            contentWidth: rightIsland.width
        }

        Timer {
            id: tooltipTimer
            interval: 420
            onTriggered: {
                root.tooltipTarget = root.pendingTooltipTarget
                root.tooltipText = root.pendingTooltipText
            }
        }

        WidgetSection {
            id: leftIsland
            bar: root; theme: root.theme; group: "left"
            anchors.left: parent.left; anchors.leftMargin: root.theme.barInset + root.theme.islandPadding
            y: barContent.islandY
        }
        ClockCenteredLayout {
            id: centerIsland
            anchors.horizontalCenter: parent.horizontalCenter
            y: barContent.islandY; z: 2
            clockVisible: centerClock.visibleIds.includes("clock")
            weatherFirst: Widgets.order("center", root.preferences.centerOrder)[0] === "weather"
            clockContent: WidgetSection {
                id: centerClock
                bar: root; theme: root.theme; group: "center"; included: ["clock"]
            }
            weatherContent: WidgetSection {
                bar: root; theme: root.theme; group: "center"; included: ["weather"]
            }
        }
        WidgetSection {
            id: rightIsland
            bar: root; theme: root.theme; group: "right"
            anchors.right: parent.right; anchors.rightMargin: root.theme.barInset + root.theme.islandPadding
            y: barContent.islandY
        }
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
