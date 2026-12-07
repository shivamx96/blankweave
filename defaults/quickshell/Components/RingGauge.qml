import QtQuick
import QtQuick.Shapes

// A ring that fills clockwise from twelve o'clock with a fraction (0–1), drawn
// around whatever the caller places inside it. The fill carries the reading in
// the caller's colour, which must hold 3:1 on its surface on its own (in the
// bar, the mark's accent detail); the track is the quieter outline, there only
// to show the ring's extent, so a small reading never blends into it. A
// negative value draws the track alone, for a reading that is unavailable
// rather than zero.
Item {
    id: root

    required property var theme
    property real value: -1
    property color fillColor: theme.accent
    property int size: 24
    property real thickness: 2.5
    default property alias content: inner.data

    readonly property real clamped: Math.max(0, Math.min(1, value))
    readonly property real radius: (size - thickness) / 2

    implicitWidth: size
    implicitHeight: size

    property real sweep: value < 0 ? 0 : 360 * clamped
    Behavior on sweep {
        NumberAnimation { duration: root.theme.motionDuration; easing.type: root.theme.motionEasing }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.theme.outline
            strokeWidth: root.thickness
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2
                radiusX: root.radius; radiusY: root.radius
                startAngle: 0; sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.sweep > 0 ? root.fillColor : "transparent"
            strokeWidth: root.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2
                radiusX: root.radius; radiusY: root.radius
                startAngle: -90; sweepAngle: root.sweep
            }
        }
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}
