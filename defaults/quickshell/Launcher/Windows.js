.pragma library

// Rules for the open-windows provider, kept free of Quickshell types so they
// can be tested without a compositor.

const ADDRESS = /^0x[0-9a-f]+$/

// `hyprctl -j clients` → primitive rows. Anything unmapped, unaddressable, or
// with neither a title nor a class is left out: there is nothing to show or
// to switch to.
function parse(text) {
    let clients
    try {
        clients = JSON.parse(String(text || ""))
    } catch (error) {
        return []
    }
    if (!Array.isArray(clients))
        return []
    const rows = []
    clients.forEach(client => {
        if (!client || client.mapped === false)
            return
        const address = String(client.address || "")
        const title = String(client.title || "")
        const appId = String(client.class || client.initialClass || "")
        if (!ADDRESS.test(address) || (!title && !appId))
            return
        const workspace = client.workspace || {}
        const recency = Number(client.focusHistoryID)
        rows.push({
            "address": address,
            "title": title,
            "appId": appId,
            "workspaceId": Number.isFinite(Number(workspace.id)) ? Number(workspace.id) : 0,
            "workspaceName": String(workspace.name || ""),
            // 0 is the focused window; unknown sorts after everything known.
            "recency": Number.isFinite(recency) && recency >= 0 ? recency : 1000
        })
    })
    return rows
}

function place(row) {
    if (row.workspaceName.startsWith("special"))
        return "Window on a special workspace"
    if (row.workspaceId > 0)
        return "Window on workspace " + (row.workspaceName || row.workspaceId)
    return "Open window"
}

// The address comes from the compositor, but it is still checked before it is
// written into a dispatcher expression.
function focusRequest(address, lua) {
    if (!ADDRESS.test(String(address)))
        return ""
    return lua
        ? 'hl.dsp.focus({ window = "address:' + address + '" })'
        : "focuswindow address:" + address
}
