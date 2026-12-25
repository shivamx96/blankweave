import QtQuick
import "../Components"
import "../Components/BarHitGeometry.js" as HitGeometry
import "../Services/FrameModel.js" as Frame

// The frame: no bar, only the screen's margin. It says where you are, the time,
// and what is live. Every bar control is still here, at the end of the margin:
// it appears under the pointer or while one of its panels is open, which is
// also what the panel keys open against.
Item {
    id: root

    required property var bar
    required property var theme

    readonly property var leftSpan: ({"x": 0, "width": places.x + places.width})
    readonly property var centerSpan: ({"x": clock.x, "width": clock.width})
    readonly property var rightSpan: ({"x": tail.x, "width": tail.width})

    readonly property var entry: Frame.pick(widgets(controls))
    // The clock's panel and the workspace overview have nothing to do with the controls.
    readonly property bool panelOpen: bar.visibilityHolds.some(panel => !["clock", "contexts"].includes(panel.panelId))
    // The pointer is on the workspaces, which opens their overview.
    readonly property bool placesPointed: places.pointed
    property bool revealed: false
    readonly property bool pointed: tailHover.hovered || panelOpen
    // Set while the controls show, so news arriving then cannot move them.
    property var heldEntry: null
    readonly property var slotEntry: revealed ? heldEntry : entry

    onPointedChanged: {
        if (pointed) reveal()
        else conceal.restart()
    }
    function reveal() {
        conceal.stop()
        if (!revealed) heldEntry = entry
        revealed = true
    }
    function widgets(item) {
        const found = []
        HitGeometry.entries(item, found)
        return found.filter(widget => widget.barHitFrame === true)
    }
    function hitBounds(target) {
        const inControls = widgets(controls).includes(target)
        const group = inControls ? controls : clock
        return HitGeometry.bounds(group, target, root.bar.atBottom)
    }

    Timer {
        id: conceal
        interval: 400
        onTriggered: if (!root.pointed) root.revealed = false
    }

    // Behind windows the canvas continues into the margin. An empty workspace
    // shows the wallpaper, so there the margin is the bar's glass instead.
    Rectangle {
        objectName: "frameMargin"
        anchors.fill: parent
        color: root.bar.occupied ? root.theme.canvas : root.theme.barSurface
        Behavior on color { ColorAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }
    }

    FramePlaces {
        id: places
        bar: root.bar
        theme: root.theme
        x: root.theme.spacing("section")
        width: implicitWidth
        height: parent.height
    }

    Item {
        id: clock
        anchors.horizontalCenter: parent.horizontalCenter
        width: clockSection.width
        height: parent.height
        WidgetSection {
            id: clockSection
            bar: root.bar; theme: root.theme; group: "center"; included: ["clock"]
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Item {
        id: tail
        anchors.right: parent.right
        width: controls.width + slotArea.width
        height: parent.height

        HoverHandler { id: tailHover }

        Item {
            id: controls
            objectName: "frameControls"
            width: controlRow.width + root.theme.spacing("section")
            height: parent.height
            // Hidden, not absent: the widgets keep their readings, feed the
            // live slot, and anchor the panels that the keys open.
            opacity: root.revealed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing } }

            Row {
                id: controlRow
                x: root.theme.spacing("sm")
                anchors.verticalCenter: parent.verticalCenter
                WidgetSection { bar: root.bar; theme: root.theme; group: "left"; included: ["overview"] }
                WidgetSection { bar: root.bar; theme: root.theme; group: "center"; included: ["weather"] }
                WidgetSection { bar: root.bar; theme: root.theme; group: "right" }
            }
        }
        Item {
            id: slotArea
            anchors.right: parent.right
            width: slot.implicitWidth > 0 ? slot.implicitWidth + root.theme.spacing("section") : 0
            height: parent.height
            LiveSlot {
                id: slot
                theme: root.theme
                entry: root.slotEntry
                width: implicitWidth
                height: parent.height
                onActivated: if (root.slotEntry) root.slotEntry.source.pressed(Qt.LeftButton)
            }
        }
    }
}
