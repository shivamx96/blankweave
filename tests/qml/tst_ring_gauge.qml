import QtQuick
import QtTest
import "../../defaults/quickshell/Components"

TestCase {
    id: test
    name: "RingGauge"
    when: windowShown
    width: 100; height: 100

    QtObject {
        id: theme
        property color outline: "#808080"
        property color accent: "#3b82f6"
        property bool reducedMotion: true
        property int motionDuration: reducedMotion ? 0 : 120
        property int motionEasing: Easing.OutCubic
    }

    RingGauge {
        id: gauge
        theme: theme
        value: -1
        Rectangle { objectName: "inside"; anchors.centerIn: parent; width: 8; height: 8 }
    }

    function test_reading() {
        // Unavailable draws the track alone, never an empty-looking zero.
        compare(gauge.sweep, 0)
        gauge.value = 0.25
        tryCompare(gauge, "sweep", 90)
        gauge.value = 0
        tryCompare(gauge, "sweep", 0)
        // Out-of-range readings clamp to the ring.
        gauge.value = 1.4
        tryCompare(gauge, "sweep", 360)
        gauge.value = -1
        tryCompare(gauge, "sweep", 0)
    }

    function test_content() {
        // The caller's mark sits inside the ring, centred on it.
        const inside = gauge.children[1].children[0]
        compare(inside.objectName, "inside")
        compare(inside.x + inside.width / 2, gauge.width / 2)
    }
}
