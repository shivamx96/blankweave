import QtQuick

// Which transient toast may show. Each source says whether it has something
// to show; the first one in `order` shows and the others wait, so the rule
// lives here instead of in every toast's own condition. Notification cards
// are not part of it: they have their own corner and their own centre.
QtObject {
    id: root

    // Highest first: a fault, then guidance, then feedback for what the user
    // just did.
    readonly property var order: ["battery", "welcome", "dictation", "osd"]
    property bool battery: false
    property bool welcome: false
    property bool dictation: false
    property bool osd: false

    // True while a source ahead of this one has something to show. A source
    // never waits on itself or on anything behind it, so feeding its own
    // visibility back in cannot loop.
    function waits(kind) {
        const rank = order.indexOf(kind)
        return order.some((other, index) => index < rank && root[other] === true)
    }
}
