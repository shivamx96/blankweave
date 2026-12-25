import QtQuick
import QtQuick.Layouts
import "../Components"

WidgetFrame {
    id: root

    readonly property var voice: root.bar.shell.voxtype
    readonly property bool featureEnabled: voice.featureEnabled
    readonly property bool recording: voice.daemonState === "recording"
    readonly property bool transcribing: ["transcribing", "streaming"].includes(voice.daemonState)
    readonly property string stateLabel: voice.stateLabel

    function record(action) {
        root.voice.record(action)
    }

    visible: voice.featureEnabled
    icon: voice.available ? "󰍬" : "󰍭"
    iconOnly: true
    active: dictationPanel.open || transcribing
    attention: recording || (voice.featureEnabled && !voice.available)
    live: recording ? {"kind": "recording", "text": "Recording"}
        : attention ? {"kind": "service", "text": "Dictation unavailable"} : null
    foreground: recording
        ? theme.critical
        : (transcribing ? theme.warning : (dictationPanel.open ? theme.accentBright : theme.text))
    rightClickHint: voice.available ? (recording ? "stop recording" : "start recording") : ""
    tooltip: !voice.available
        ? "Voice dictation unavailable\nClick for recovery controls"
        : (recording
        ? "Recording · release F12 or click to open controls"
        : (transcribing
        ? "Transcribing locally…"
        : "Voice dictation ready · Super+D or hold F12\nClick for controls"))

    onPressed: button => {
        if (button === Qt.LeftButton) {
            root.bar.hideTooltip(root)
            dictationPanel.open = !dictationPanel.open
        }
        else if (button === Qt.RightButton && voice.available)
            root.record(recording ? "stop" : "start")
    }

    ControlPopup {
        panelId: "dictation"
        id: dictationPanel
        bar: root.bar
        theme: root.theme
        anchorItem: root
        panelWidth: 350

        ControlPanelHeader {
            theme: root.theme
            atBottom: root.bar.atBottom
            icon: root.voice.available ? "󰍬" : "󰍭"
            title: "Voice dictation"
            subtitle: root.recording
                ? "Listening on " + String(root.voice.device || "default")
                : (root.transcribing ? "Processing entirely on this device" : root.stateLabel)
            actions: root.voice.canCancel
                ? [{ "id": "cancel", "label": "Cancel dictation", "icon": "󰏤", "attention": true }]
                : root.voice.canRestart ? [{ "id": "restart", "label": "Restart dictation service", "icon": "󰑐", "attention": !root.voice.available }] : []
            onActionPressed: actionId => {
                if (actionId === "cancel")
                    root.record("cancel")
                else if (actionId === "restart") {
                    root.voice.restart()
                }
            }
        }

        ControlDivider { theme: root.theme }

        ApplicationSummary {
            theme: root.theme
            metrics: [
                {
                    "label": "Status",
                    "value": root.stateLabel,
                    "active": root.transcribing,
                    "attention": root.recording || !root.voice.available
                },
                { "label": "Model", "value": String(root.voice.model || "—") },
                { "label": "Backend", "value": String(root.voice.backend || "—") }
            ]
        }

        ControlAction {
            theme: root.theme
            icon: root.recording ? "󰓛" : "󰍬"
            label: root.recording ? "Stop and transcribe" : "Start dictating"
            active: root.recording
            enabled: root.voice.canStart || root.voice.canStop
            onPressed: root.record(root.recording ? "stop" : "start")
        }

        ControlAction {
            visible: root.voice.busy
            enabled: root.voice.canCancel
            theme: root.theme
            icon: "󰜺"
            label: "Cancel and discard"
            attention: true
            onPressed: root.record("cancel")
        }

        ControlCopyRow {
            visible: root.voice.hasLastTranscript
            theme: root.theme
            label: "Last text"
            value: String(root.voice.lastTranscript || "").replace(/\s+/g, " ").trim()
            copyText: String(root.voice.lastTranscript || "")
        }

        Text {
            Layout.fillWidth: true
            text: "Super+D toggles · hold F12 for push-to-talk"
            color: root.theme.textMuted
            horizontalAlignment: Text.AlignHCenter
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.microTextSize
            renderType: Text.NativeRendering
        }

        Text {
            Layout.fillWidth: true
            visible: root.voice.actionError !== ""
            text: root.voice.actionError
            textFormat: Text.PlainText
            color: root.theme.critical
            wrapMode: Text.WordWrap
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.microTextSize
        }

        Text {
            visible: root.voice.featureEnabled && !root.voice.available
            Layout.fillWidth: true
            text: "The local VoxType service is not responding. Use restart above or run systemctl --user status voxtype."
            color: root.theme.critical
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.microTextSize
            renderType: Text.NativeRendering
        }
        PanelSettingsAction {
            theme: root.theme
            panelKey: "VoxtypeWidget"
            bar: root.bar
            panel: dictationPanel
        }
    }
}
