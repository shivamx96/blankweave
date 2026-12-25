.pragma library

// The dispatch that brings a workspace to the focused monitor, or sends the one
// already showing there on to the next monitor. Mirrors summon_workspace in
// hypr/keybindings.lua; keep the two in step.
function summon(id, showingHere, monitorCount, lua) {
    if (showingHere && monitorCount > 1)
        return lua ? "hl.dsp.workspace.move({ monitor = \"+1\" })" : "movecurrentworkspacetomonitor +1"
    return lua ? "hl.dsp.focus({ workspace = " + id + ", on_current_monitor = true })"
        : "focusworkspaceoncurrentmonitor " + id
}
