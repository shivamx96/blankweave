.pragma library

// Pure rules for the frame: what its live slot says, and the miniature of the
// workspace beside its name.

// Every kind the live slot can show, most important first. A widget reports
// {kind, text} through WidgetFrame.live; the slot shows the first one here.
// Faults are critical, something the user has to act on is a warning, and work
// in progress is neither.
var kinds = [
    { id: "recording", level: "critical" },
    { id: "battery", level: "critical" },
    { id: "resource", level: "critical" },
    { id: "service", level: "critical" },
    { id: "needs", level: "warning" },
    { id: "waiting", level: "warning" },
    { id: "activity", level: "accent" }
]

function rank(live) {
    return live && live.text ? kinds.findIndex(kind => kind.id === live.kind) : -1
}

// The entry to show, as {source, live, level}, or null when all is quiet. A
// stale reading never counts, and equal kinds keep the order they came in.
function pick(widgets) {
    let best = null, bestRank = kinds.length
    for (const widget of widgets) {
        const next = widget.dataStale ? -1 : rank(widget.live)
        if (next < 0 || next >= bestRank) continue
        best = widget
        bestRank = next
    }
    return best ? { source: best, live: best.live, level: kinds[bestRank].level } : null
}

// Whether a workspace holds work. A pinned window follows every workspace, such
// as a dictation button, so it says nothing about this one.
function occupied(workspace) {
    const windows = workspace && workspace.toplevels ? workspace.toplevels.values : []
    return windows.some(window => !(window.lastIpcObject && window.lastIpcObject.pinned === true))
}

// One window from Hyprland's client data, or null until it has a real size.
// Pinned windows are left out, as in occupied().
function row(address, workspace, data) {
    if (data && data.pinned === true) return null
    const at = data && data.at, size = data && data.size
    // These arrive as Qt sequences, which Array.isArray does not recognise.
    if (!at || !size || at.length !== 2 || size.length !== 2) return null
    if (![at[0], at[1], size[0], size[1]].every(Number.isFinite) || size[0] <= 0 || size[1] <= 0) return null
    return { address: address, workspace: workspace, floating: data.floating === true,
        appId: String(data.class || ""), title: String(data.title || ""),
        x: at[0], y: at[1], width: size[0], height: size[1] }
}

// The windows as a miniature `height` pixels tall. The screen is always in it,
// and windows beyond its edges widen it up to `limit`. Floating windows come
// last so they are drawn on top. Returns {width, view, windows}.
function miniature(rows, screen, height, limit) {
    if (!screen || !(screen.width > 0) || !(screen.height > 0)) return { width: 0, view: null, windows: [] }
    let left = screen.x, right = screen.x + screen.width
    for (const window of rows) {
        left = Math.min(left, window.x)
        right = Math.max(right, window.x + window.width)
    }
    const scale = Math.min(height / screen.height, limit / (right - left))
    const box = (x, y, width, high) => {
        // Round the edges, not the sizes, so neighbours never overlap.
        const x1 = Math.round((x - left) * scale), x2 = Math.round((x + width - left) * scale)
        const y1 = Math.max(0, Math.round((y - screen.y) * scale))
        const y2 = Math.min(height, Math.round((y + high - screen.y) * scale))
        return { x: x1, y: y1, width: Math.max(2, x2 - x1), height: Math.max(2, y2 - y1) }
    }
    const windows = rows.filter(window => !window.floating).concat(rows.filter(window => window.floating))
        .map(window => Object.assign(box(window.x, window.y, window.width, window.height), { address: window.address }))
    return { width: Math.round((right - left) * scale), view: box(screen.x, screen.y, screen.width, screen.height), windows: windows }
}

// The other workspaces on this display: those with windows first, then the
// empty ones up to five, which are only offered under the pointer. Showing the
// empty ones therefore never moves the rest.
function places(workspaces, screenName, active) {
    const used = [], elsewhere = []
    for (const workspace of workspaces) {
        if (!(workspace.id >= 1 && workspace.id <= 10)) continue
        if (workspace.monitor && workspace.monitor !== screenName) elsewhere.push(workspace.id)
        else if (workspace.occupied && workspace.id !== active) used.push(workspace.id)
    }
    const empty = [1, 2, 3, 4, 5].filter(id => id !== active && !used.includes(id) && !elsewhere.includes(id))
    return { used: used.sort((a, b) => a - b), empty: empty }
}
