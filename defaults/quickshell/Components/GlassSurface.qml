import QtQuick

// The shell's glass: a ThemeSurface (tint plus the theme's optional gradient
// material) with a sheen lighting its top few pixels. Hyprland blurs what
// shows through the tint (see the layer rules in windowrules.lua), and the tint
// is the palette colour as-is, so its alpha is the theme's translucency and an
// opaque palette, such as high contrast, is simply solid. High contrast also
// drops the sheen, as it drops the gradient material.
ThemeSurface {
    id: root

    // The sheen fades out over this many pixels, so a tall panel keeps the
    // same narrow lit edge as the bar.
    property int sheenReach: 28

    Rectangle {
        anchors.fill: parent
        anchors.margins: root.border.width
        radius: Math.max(0, root.radius - root.border.width)
        visible: root.sheenReach > 0 && height > 0 && root.surfaceTheme.highContrast !== true

        gradient: Gradient {
            GradientStop { position: 0; color: root.surfaceTheme.barHighlight }
            GradientStop {
                position: Math.min(1, root.sheenReach / Math.max(1, root.height))
                color: "transparent"
            }
        }
    }
}
