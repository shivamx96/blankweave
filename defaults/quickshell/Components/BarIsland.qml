import QtQuick

// A floating glass island behind a span of bar widgets. The widgets keep their
// own layout; the island hugs the span plus islandPadding, eases when the span
// changes (immediately under reduced motion), and disappears when it is empty.
GlassSurface {
    id: root

    property real contentX: 0
    property real contentWidth: 0
    readonly property bool hasContent: contentWidth > 0

    x: contentX - surfaceTheme.islandPadding
    width: hasContent ? contentWidth + surfaceTheme.islandPadding * 2 : 0
    height: surfaceTheme.barHeight
    visible: hasContent
    radius: surfaceTheme.barRadius
    color: surfaceTheme.barSurface
    border.width: surfaceTheme.borderWidth
    border.color: surfaceTheme.outline

    Behavior on x {
        NumberAnimation { duration: root.surfaceTheme.motionDuration; easing.type: root.surfaceTheme.motionEasing }
    }
    Behavior on width {
        NumberAnimation { duration: root.surfaceTheme.motionDuration; easing.type: root.surfaceTheme.motionEasing }
    }
}
