import QtQuick

// When an overlay surface may unmap. Hyprland dismisses a grabbed popup
// whenever one does, so a toast that left while a bar panel was open would
// close that panel. The surface stays mapped, and its owner draws nothing and
// takes no input, until the panel has closed.
QtObject {
    id: root

    // The toast has something to show on this screen.
    property bool wanted: false
    // The shell's panel session; without one the surface simply follows wanted.
    property var panels: null
    readonly property bool panelOpen: Array.from(panels && panels.panels || []).some(panel => panel && panel.open === true)
    property bool mapped: false

    function remap() {
        if (wanted) mapped = true
        else if (!panelOpen) mapped = false
    }
    onWantedChanged: remap()
    onPanelOpenChanged: remap()
    Component.onCompleted: remap()
}
