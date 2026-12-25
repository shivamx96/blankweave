import QtQuick
import "../Components"
import "../Components/BarHitGeometry.js" as HitGeometry
import "../Services/BarWidgets.js" as Widgets

// The default bar: three floating glass islands. Bar.qml owns the surface and
// loads this or FrameLayout into its band.
Item {
    id: root

    required property var bar
    required property var theme

    // The columns of the band that take input, as {x, width}.
    readonly property var leftSpan: ({"x": leftGlass.x, "width": leftGlass.width})
    readonly property var centerSpan: ({"x": centerGlass.x, "width": centerGlass.width})
    readonly property var rightSpan: ({"x": rightGlass.x, "width": rightGlass.width})

    function hitBounds(target) {
        return HitGeometry.bounds(root, target, root.bar.atBottom)
    }

    // Islands sit in the band at the inset from the screen edge; the band's
    // other side borders the desktop. Each is drawn behind its section.
    readonly property real islandY: root.bar.atBottom ? 0 : root.theme.barInset

    BarIsland {
        id: leftGlass
        surfaceTheme: root.theme
        y: root.islandY
        contentX: leftIsland.x
        contentWidth: leftIsland.width
    }
    BarIsland {
        id: centerGlass
        surfaceTheme: root.theme
        y: root.islandY
        z: 1
        contentX: centerIsland.x + centerIsland.contentLeft
        contentWidth: Math.max(0, centerIsland.contentRight - centerIsland.contentLeft)
    }
    BarIsland {
        id: rightGlass
        surfaceTheme: root.theme
        y: root.islandY
        contentX: rightIsland.x
        contentWidth: rightIsland.width
    }

    WidgetSection {
        id: leftIsland
        bar: root.bar; theme: root.theme; group: "left"
        anchors.left: parent.left; anchors.leftMargin: root.theme.barInset + root.theme.islandPadding
        y: root.islandY
    }
    ClockCenteredLayout {
        id: centerIsland
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.islandY; z: 2
        clockVisible: centerClock.visibleIds.includes("clock")
        weatherFirst: Widgets.order("center", root.bar.preferences.centerOrder)[0] === "weather"
        clockContent: WidgetSection {
            id: centerClock
            bar: root.bar; theme: root.theme; group: "center"; included: ["clock"]
        }
        weatherContent: WidgetSection {
            bar: root.bar; theme: root.theme; group: "center"; included: ["weather"]
        }
    }
    WidgetSection {
        id: rightIsland
        bar: root.bar; theme: root.theme; group: "right"
        anchors.right: parent.right; anchors.rightMargin: root.theme.barInset + root.theme.islandPadding
        y: root.islandY
    }
}
