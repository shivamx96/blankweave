import QtQuick

// Center the clock itself. The neighboring weather widget must not shift it.
Item {
    id: root
    property alias clockContent: clockSlot.data
    property alias weatherContent: weatherSlot.data
    property bool clockVisible: true
    property bool weatherFirst: true
    implicitWidth: clockVisible ? clockSlot.width : weatherSlot.width
    implicitHeight: Math.max(clockSlot.height, weatherSlot.height)
    // The span both widgets cover, in this item's coordinates. The weather
    // sits outside the item's own width so the clock stays centred, so a
    // background around both must use this rather than the item's bounds.
    readonly property bool weatherShown: weatherSlot.width > 0
    readonly property real contentLeft: clockVisible && weatherShown ? Math.min(clockSlot.x, weatherSlot.x)
        : clockVisible ? clockSlot.x : weatherSlot.x
    readonly property real contentRight: clockVisible && weatherShown
        ? Math.max(clockSlot.x + clockSlot.width, weatherSlot.x + weatherSlot.width)
        : clockVisible ? clockSlot.x + clockSlot.width : weatherSlot.x + weatherSlot.width
    Item {
        id: clockSlot
        objectName: "centeredClockSlot"
        width: childrenRect.width; height: childrenRect.height
        x: (root.width - width) / 2
    }
    Item {
        id: weatherSlot
        objectName: "adjacentWeatherSlot"
        width: childrenRect.width; height: childrenRect.height
        x: !root.clockVisible ? (root.width - width) / 2
            : root.weatherFirst ? clockSlot.x - width : clockSlot.x + clockSlot.width
    }
}
