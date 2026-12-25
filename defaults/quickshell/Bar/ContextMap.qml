pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../Components"
import "../Services/ContextModel.js" as Model
import "../Services/FrameModel.js" as Frame
import "../Services/Workspaces.js" as Workspaces

// Every workspace in use, zoomed out: its windows where they are, with a still
// picture of each taken when this opens. A window goes to that window and the
// rest of the card to its workspace.
Grid {
    id: root

    required property var bar
    required property var theme
    readonly property var contexts: bar.shell.contexts
    readonly property var monitor: bar.hyprlandMonitor
    readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0
    readonly property var cards: contexts ? Model.cards(contexts.workspaces, activeId) : []
    readonly property int columnLimit: Math.max(1, Math.min(3, Math.floor((((bar.screen && bar.screen.width) || 1280) - 80) / 260)))
    signal activated

    objectName: "contextMap"
    columns: Math.max(1, Math.min(columnLimit, cards.length))
    spacing: theme.spacing("lg")

    function go(request) {
        Hyprland.dispatch(request)
        root.activated()
    }

    Repeater {
        model: root.cards.map(card => card.id)
        Item {
            id: card
            required property int modelData
            readonly property var info: root.cards.find(item => item.id === modelData) || ({ "monitor": "" })
            readonly property var screen: Quickshell.screens.find(item => item.name === info.monitor) || root.bar.screen
            readonly property bool here: modelData === root.activeId
            readonly property var name: root.contexts.label(modelData)
            readonly property var rows: root.contexts.rows.filter(row => row.workspace === modelData)
            readonly property var map: Frame.miniature(rows, screen, 135, 240)
            width: 240
            height: 135 + theme.spacing("sm") + caption.implicitHeight
            readonly property var theme: root.theme

            Rectangle {
                id: view
                width: parent.width; height: 135
                radius: card.theme.controlRadius
                color: card.theme.canvas
                border.width: card.here ? 2 : 1
                border.color: card.here ? card.theme.accentBright : card.theme.outline
            }
            ControlMouseArea {
                theme: card.theme
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                accessibleName: "Go to " + card.name.text
                focusIdentity: "context-" + card.modelData
                onClicked: root.go(Workspaces.summon(card.modelData, false, 0, Hyprland.usingLua))
            }
            Item {
                x: Math.round((view.width - card.map.width) / 2)
                width: card.map.width; height: view.height

                Repeater {
                    model: card.map.windows
                    Rectangle {
                        id: window
                        required property var modelData
                        readonly property var row: card.rows.find(item => item.address === modelData.address) || ({})
                        readonly property var toplevel: (Hyprland.toplevels ? Hyprland.toplevels.values : [])
                            .find(item => String(item.address) === modelData.address) || null
                        x: modelData.x + 2; y: modelData.y + 2
                        width: Math.max(4, modelData.width - 4); height: Math.max(4, modelData.height - 4)
                        radius: 3
                        clip: true
                        color: card.theme.surfaceRaised
                        border.width: 1
                        border.color: pointer.containsMouse ? card.theme.accentBright : card.theme.outlineStrong

                        Image {
                            anchors.centerIn: parent
                            readonly property int size: Math.min(28, parent.width - 4, parent.height - 4)
                            visible: !picture.hasContent && size >= 8
                            width: size; height: size
                            sourceSize: Qt.size(56, 56)
                            source: root.contexts.appIcon(window.row.appId)
                        }
                        ScreencopyView {
                            id: picture
                            // Drawn large and shrunk through mipmaps: one step
                            // from a whole window to this size is jagged.
                            x: 1; y: 1
                            width: (parent.width - 2) * 6; height: (parent.height - 2) * 6
                            scale: 1 / 6
                            transformOrigin: Item.TopLeft
                            layer.enabled: hasContent
                            layer.mipmap: true
                            layer.smooth: true
                            live: false
                            captureSource: window.toplevel ? window.toplevel.wayland : null
                        }
                        MouseArea {
                            id: pointer
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.go(Workspaces.focusWindow(window.modelData.address, Hyprland.usingLua))
                        }
                    }
                }
            }
            Row {
                id: caption
                anchors.bottom: parent.bottom
                x: 2
                width: parent.width - 4
                spacing: card.theme.spacing("sm")
                Text {
                    width: Math.min(implicitWidth, parent.width - detail.implicitWidth - parent.spacing)
                    text: card.name.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: card.name.kind === "suggested" ? card.theme.textMuted : card.theme.text
                    font.family: card.theme.fontFamily
                    font.pixelSize: card.theme.smallTextSize
                    font.weight: Font.DemiBold
                }
                Text {
                    id: detail
                    text: [card.name.kind === "number" ? "" : String(card.modelData),
                        card.info.monitor && root.bar.screen && card.info.monitor !== root.bar.screen.name ? card.info.monitor : "",
                        card.rows.length ? "" : "Empty"].filter(Boolean).join(" · ")
                    textFormat: Text.PlainText
                    color: card.theme.textMuted
                    font.family: card.theme.fontFamily
                    font.pixelSize: card.theme.smallTextSize
                }
            }
        }
    }
}
