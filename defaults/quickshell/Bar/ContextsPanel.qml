import QtQuick
import QtQuick.Layouts
import "../Components"

// The overview opened on purpose, by key or by clicking the name. It takes the
// keyboard, so this is also where the workspace is named.
ControlPopup {
    id: root

    readonly property var contexts: bar.shell.contexts || null
    readonly property int activeId: bar.hyprlandMonitor && bar.hyprlandMonitor.activeWorkspace ? bar.hyprlandMonitor.activeWorkspace.id : 0
    readonly property var name: contexts ? contexts.label(activeId) : ({ "text": "", "kind": "number" })
    readonly property bool nameable: activeId >= 1 && activeId <= 10

    panelId: "contexts"
    readonly property int cardCount: map.item ? map.item.cards.length : 0
    panelWidth: Math.max(340, (map.item ? map.item.implicitWidth : 0) + theme.spacing("section") * 2)

    Loader {
        id: map
        // Made afresh each time, so the pictures are of now.
        active: root.open
        Layout.alignment: Qt.AlignHCenter
        sourceComponent: ContextMap { bar: root.bar; theme: root.theme; onActivated: root.open = false }
    }
    ControlDivider { theme: root.theme }
    RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.spacing("md")

        ControlTextField {
            id: field
            objectName: "contextName"
            Layout.fillWidth: true
            theme: root.theme
            enabled: root.nameable
            maximumLength: 32
            placeholderText: "Name workspace " + root.activeId
            onAccepted: { root.contexts.rename(root.activeId, text); root.open = false }
        }
        ControlAction {
            Layout.fillWidth: false
            Layout.preferredWidth: 110
            theme: root.theme
            outlined: true
            // An emptied field gives the workspace back its automatic name.
            label: field.text.trim() === "" && root.name.kind === "own" ? "Clear name" : "Save name"
            enabled: root.nameable && (field.text.trim() !== "" || root.name.kind === "own")
            onPressed: { root.contexts.rename(root.activeId, field.text); root.open = false }
        }
    }

    // A suggested name is filled in, so saving keeps it.
    function fill() { field.text = name.kind === "number" ? "" : name.text }
    onVisibleChanged: if (visible) fill()
    onActiveIdChanged: if (visible) fill()
}
