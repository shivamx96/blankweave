import QtQuick
import "../Components"
import "../Services/LegendModel.js" as Model

// The shortcut legend's sheet: sections of actions, each with the keys to
// press while Super stays held. It only draws; it takes no input.
GlassSurface {
    id: root
    required property var theme
    surfaceTheme: theme
    property var sections: []
    // How many columns the screen has room for.
    property int columns: 3
    readonly property int columnWidth: Math.round(300 * (theme.textScale || 1))
    readonly property int pad: theme.spacing("page")
    readonly property int capHeight: theme.smallTextSize + theme.spacing("md")
    readonly property var layout: Model.columns(sections, columns)

    implicitWidth: content.implicitWidth + pad * 2
    implicitHeight: content.implicitHeight + pad * 2
    radius: theme.panelRadius
    color: theme.panelSurface
    border.width: theme.borderWidth
    border.color: theme.outlineStrong

    component Cap: Rectangle {
        id: cap
        property string label: ""
        property bool held: false
        implicitWidth: Math.max(root.capHeight, capText.implicitWidth + root.theme.spacing("md") * 2)
        implicitHeight: root.capHeight
        radius: Math.round(root.theme.widgetRadius * 0.6)
        color: held ? root.theme.accentSurface : root.theme.surfaceRaised
        border.width: root.theme.borderWidth
        border.color: held ? root.theme.accent : root.theme.outlineStrong
        Text {
            id: capText
            anchors.centerIn: parent
            text: cap.label
            color: root.theme.text
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.smallTextSize
        }
    }

    Column {
        id: content
        x: root.pad
        y: root.pad
        spacing: root.theme.spacing("panel")

        Row {
            spacing: root.theme.spacing("lg")
            Cap { label: "Super"; held: true }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Keep holding and press a key"
                color: root.theme.textMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.textSize
            }
        }

        Row {
            spacing: root.theme.spacing("content")
            Repeater {
                model: root.layout
                Column {
                    id: column
                    required property var modelData
                    width: root.columnWidth
                    spacing: root.theme.spacing("group")
                    Repeater {
                        model: column.modelData
                        Column {
                            id: section
                            required property var modelData
                            width: column.width
                            spacing: root.theme.spacing("sm")
                            Text {
                                objectName: "legendSection:" + section.modelData.title
                                text: section.modelData.title
                                color: root.theme.textMuted
                                font.family: root.theme.fontFamily
                                font.pixelSize: root.theme.smallTextSize
                                font.weight: root.theme.headingWeight
                            }
                            Repeater {
                                model: section.modelData.rows
                                Item {
                                    id: entry
                                    required property var modelData
                                    objectName: "legendRow:" + modelData.id
                                    readonly property string keys: modelData.keys.join(" + ")
                                    width: section.width
                                    implicitHeight: root.capHeight
                                    Text {
                                        anchors { left: parent.left; right: keyRow.left; rightMargin: root.theme.spacing("md"); verticalCenter: parent.verticalCenter }
                                        text: entry.modelData.label
                                        elide: Text.ElideRight
                                        color: root.theme.text
                                        font.family: root.theme.fontFamily
                                        font.pixelSize: root.theme.textSize
                                    }
                                    Row {
                                        id: keyRow
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: root.theme.spacing("xs")
                                        Repeater {
                                            model: entry.modelData.keys
                                            Cap {
                                                required property string modelData
                                                label: modelData
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
