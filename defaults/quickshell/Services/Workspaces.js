.pragma library

// Both bar styles keep 1–5 in place and add existing workspaces up to 10.
// Leave out anything assigned to a different display, even when hidden.
function ids(workspaces, screenName) {
    const here = new Set([1, 2, 3, 4, 5])
    for (const workspace of workspaces) {
        const id = workspace.id
        if (!(id >= 1 && id <= 10)) continue
        const monitor = workspace.monitor ? workspace.monitor.name : ""
        if (monitor && monitor !== screenName) here.delete(id)
        else here.add(id)
    }
    return Array.from(here).sort((a, b) => a - b)
}

// The dispatch that brings a workspace to the focused monitor, or sends the one
// already showing there on to the next monitor. Mirrors summon_workspace in
// hypr/keybindings.lua; keep the two in step.
function summon(id, showingHere, monitorCount, lua) {
    if (showingHere && monitorCount > 1)
        return lua ? "hl.dsp.workspace.move({ monitor = \"+1\" })" : "movecurrentworkspacetomonitor +1"
    return lua ? "hl.dsp.focus({ workspace = " + id + ", on_current_monitor = true })"
        : "focusworkspaceoncurrentmonitor " + id
}

// Focus one window where it is. `address` is Quickshell's form, without 0x,
// and is checked before it goes into a dispatcher expression.
function focusWindow(address, lua) {
    if (!/^[0-9a-f]+$/.test(String(address))) return ""
    return lua ? "hl.dsp.focus({ window = \"address:0x" + address + "\" })" : "focuswindow address:0x" + address
}
