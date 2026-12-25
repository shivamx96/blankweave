import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "TooltipHints.js" as TooltipHints

Item {
    id: root

    required property var bar
    required property var theme

    property string icon: ""
    property string iconMark: ""
    // Icon-theme artwork for a specific application. Marks and glyphs are the
    // bar's own monochrome language; this is the exception, for showing which
    // app a widget is actually about.
    property url iconImage: ""
    // Sized so a full-bleed icon lands on the bar's optical target; artwork
    // that carries its own margin reads slightly smaller, as its author meant.
    property int iconImageSize: theme.barIconSize - 2
    property int iconVisualSize: theme.barIconSize + 1
    property int iconPixelSize: theme.barIconSize
    property string label: ""
    // A metric's reading as a fraction (0–1) shows the mark inside a ring
    // gauge in place of the label, which then belongs in the tooltip; a
    // negative gauge with gaugeEnabled keeps the empty ring, for a reading
    // that is unavailable.
    property bool gaugeEnabled: false
    property real gauge: -1
    readonly property bool gaugeShown: gaugeEnabled && iconMark !== ""
    property string tooltip: ""
    property var dataSources: []
    readonly property bool dataStale: dataSources.some(source => source.stale)
    readonly property string staleDetail: dataSources.filter(source => source.stale)
        .map(source => source.staleText).filter((line, index, lines) => lines.indexOf(line) === index).join("\n")
    property string rightClickHint: ""
    property string scrollHint: ""
    readonly property string tooltipText: TooltipHints.text(tooltip + (staleDetail ? "\n" + staleDetail : ""), rightClickHint, scrollHint)
    onTooltipTextChanged: {
        if (mouse.containsMouse && root.tooltipText)
            root.bar.showTooltip(root, root.tooltipText)
    }
    property bool active: false
    property bool attention: false
    // What the frame's live slot says for this widget while it has something to
    // report: {kind, text, progress}, or null. FrameModel.js owns the kinds.
    property var live: null
    property bool iconOnly: false
    property int labelWeight: Font.Medium
    property int labelWidth: 0
    property int horizontalPadding: theme.widgetPadding
    property color foreground: dataStale ? theme.textMuted : attention ? theme.critical : (active ? theme.accentBright : theme.text)
    // Vector marks carry an accent detail. Once the widget itself is accented
    // the detail would disappear into it, so the mark goes monochrome instead.
    readonly property color markAccent: dataStale || active || attention ? foreground : theme.accentBright

    signal pressed(int button)
    signal scrolled(int steps)

    readonly property bool barHitFrame: true
    readonly property var hitBounds: typeof bar.hitBounds === "function"
        ? bar.hitBounds(root) : Qt.rect(0, 0, width, height)
    property real wheelRemainder: 0

    function resetScroll() {
        wheelRemainder = 0
        scrollPause.stop()
    }
    function accumulateWheel(vertical, inverted) {
        if (!vertical) return
        wheelRemainder += inverted ? -vertical : vertical
        const steps = Math.trunc(wheelRemainder / 120)
        wheelRemainder -= steps * 120
        scrollPause.restart()
        if (steps) scrolled(steps)
    }
    Timer { id: scrollPause; interval: 250; onTriggered: root.resetScroll() }

    implicitWidth: content.implicitWidth + horizontalPadding * 2
    implicitHeight: theme.widgetHeight
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: root.label && !root.gaugeShown ? theme.widgetContentGap : 0

        IconImage {
            visible: root.iconImage.toString() !== ""
            Layout.preferredWidth: root.iconImageSize
            Layout.preferredHeight: root.iconImageSize
            source: root.iconImage
            mipmap: true
        }

        VectorMark {
            visible: root.iconMark !== "" && !root.gaugeShown
            mark: root.iconMark
            markColor: root.foreground
            accentColor: root.markAccent
            visualSize: root.iconVisualSize
        }

        // A metric draws its mark inside a ring that fills with the reading.
        // The ring takes the mark's accent detail as its fill, so it follows
        // active, attention, and stale exactly as the mark does.
        // Loaded only where a widget shows a gauge, so other entries carry no Shape.
        Loader {
            active: root.gaugeShown
            visible: active
            sourceComponent: RingGauge {
                theme: root.theme
                value: root.gauge
                size: root.theme.barIconSize + 6
                fillColor: root.markAccent

                VectorMark {
                    anchors.centerIn: parent
                    mark: root.iconMark
                    markColor: root.foreground
                    accentColor: root.markAccent
                    visualSize: root.theme.barIconSize - 5
                }
            }
        }

        Text {
            visible: root.iconImage.toString() === "" && root.iconMark === "" && root.icon !== ""
            text: root.icon
            color: root.foreground
            font.family: theme.iconFontFamily
            font.pixelSize: root.iconPixelSize
            renderType: Text.NativeRendering
        }

        Text {
            visible: !root.iconOnly && !root.gaugeShown && root.label !== ""
            Layout.preferredWidth: root.labelWidth > 0 ? root.labelWidth : implicitWidth
            text: root.label
            color: root.foreground
            horizontalAlignment: root.labelWidth > 0 ? Text.AlignRight : Text.AlignLeft
            font.family: theme.fontFamily
            font.pixelSize: theme.textSize
            font.weight: root.labelWeight
            font.letterSpacing: 0.1
            renderType: Text.NativeRendering
        }
    }

    // The state pill sits inside the island with concentric corners (the
    // island's radius less its vertical padding). Hover and press use the
    // palette's interaction surfaces and an open panel uses accentSurface, so
    // `active` keeps meaning open or transient, never a steady condition.
    Rectangle {
        z: -1
        anchors.fill: parent
        radius: Math.max(0, root.theme.barRadius - (root.theme.barHeight - root.theme.widgetHeight) / 2)
        color: mouse.pressed ? root.theme.surfacePressed
            : mouse.containsMouse ? root.theme.surfaceHover
            : root.active ? root.theme.accentSurface
            : root.theme.stateFillClear

        Behavior on color {
            ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing }
        }
    }

    MouseArea {
        id: mouse
        objectName: "barWidgetHitArea"
        x: root.hitBounds.x
        y: root.hitBounds.y
        width: root.hitBounds.width
        height: root.hitBounds.height
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onEntered: {
            if (root.tooltipText)
                root.bar.showTooltip(root, root.tooltipText)
        }
        onExited: {
            root.resetScroll()
            root.bar.hideTooltip(root)
        }
        onClicked: mouse => root.pressed(mouse.button)
        onWheel: wheel => {
            wheel.accepted = wheel.angleDelta.y !== 0
            root.accumulateWheel(wheel.angleDelta.y, wheel.inverted)
        }
    }

    Component.onDestruction: root.bar.hideTooltip(root)
}
