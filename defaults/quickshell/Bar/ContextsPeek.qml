import QtQuick
import Quickshell
import "../Components"

// The overview under the pointer: it opens after a short rest on the name,
// stays while the pointer is on either, and never takes the keyboard.
PopupWindow {
    id: root

    required property var bar
    required property var theme
    required property Item anchorItem
    // The pointer is on what this belongs to.
    property bool pointed: false
    readonly property bool blocked: Boolean(bar.shell.panels && bar.shell.panels.open)
    readonly property bool wanted: !blocked && (pointed || (shown && surfaceHover.hovered))
    // Holds a concealed bar out, like an open panel does.
    readonly property string panelId: "contexts"
    property bool shown: false
    readonly property int cardCount: map.item ? map.item.cards.length : 0

    function close() { shown = false; opening.stop() }

    visible: shown
    color: "transparent"
    readonly property int barClearance: bar.atBottom ? theme.popupGap : 0
    implicitWidth: Math.max(1, (map.item ? map.item.implicitWidth : 0) + theme.spacing("section") * 2)
    implicitHeight: Math.max(1, (map.item ? map.item.implicitHeight : 0) + theme.spacing("section") * 2 + barClearance)
    mask: Region { item: surface }

    onWantedChanged: {
        if (wanted) { closing.stop(); if (!shown) opening.restart() }
        else { opening.stop(); if (shown) closing.restart() }
    }
    onBlockedChanged: if (blocked) close()
    onShownChanged: bar.setVisibilityHold(root, shown)
    Component.onDestruction: bar.setVisibilityHold(root, false)

    // Long enough that crossing the corner shows nothing, and to reach the
    // popup over the gap beside the bar.
    Timer { id: opening; interval: 350; onTriggered: if (root.wanted) root.shown = true }
    Timer { id: closing; interval: 250; onTriggered: if (!root.wanted) root.shown = false }

    anchor {
        id: popupAnchor
        window: root.bar
        adjustment: PopupAdjustment.Slide
        edges: root.bar.atBottom ? (Edges.Bottom | Edges.Left) : (Edges.Top | Edges.Left)
        gravity: root.bar.atBottom ? (Edges.Top | Edges.Right) : (Edges.Bottom | Edges.Right)
        rect.width: 1
        rect.height: 1
        onAnchoring: {
            popupAnchor.rect.x = root.theme.barInset
            popupAnchor.rect.y = root.bar.atBottom ? 0 : root.bar.height + root.theme.popupGap
        }
    }

    Item {
        id: surface
        anchors.fill: parent
        anchors.bottomMargin: root.barClearance

        HoverHandler { id: surfaceHover }
        GlassSurface {
            surfaceTheme: root.theme
            anchors.fill: parent
            radius: root.theme.panelRadius
            color: root.theme.panelSurface
            border.width: root.theme.borderWidth
            border.color: root.theme.outlineStrong
        }
        Loader {
            id: map
            active: root.shown
            anchors.centerIn: parent
            sourceComponent: ContextMap { bar: root.bar; theme: root.theme; onActivated: root.close() }
        }
    }
}
