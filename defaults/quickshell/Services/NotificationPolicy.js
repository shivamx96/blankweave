.pragma library

// Pure notification rules, shared by the centre and its tests.

var urgencies = ["low", "normal", "critical"]

function urgency(value) {
    return urgencies[Number(value)] || "normal"
}

// The server does not advertise body markup, but libnotify callers send it
// anyway. Drop the tags the specification names and decode its entities; any
// other angle bracket is the sender's own text and stays.
function plain(text) {
    return String(text === undefined || text === null ? "" : text)
        .replace(/<\/?(?:b|i|u|a|img)(?:\s[^<>]*)?\/?>/gi, "")
        .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
        .replace(/&apos;/g, "'").replace(/&amp;/g, "&")
        .replace(/[\r\t]+/g, " ").replace(/ {2,}/g, " ").replace(/\n{3,}/g, "\n\n").trim()
}

// Quickshell hands an icon name or path back wrapped for its icon provider
// (image://icon/dialog-information). Rows carry the bare name or path, so a
// view can fall back when the theme has no such icon; image data stays a URL.
function icon(value) {
    const text = String(value === undefined || value === null ? "" : value)
    return text.startsWith("image://icon/") ? text.slice("image://icon/".length) : text
}

function oneLine(text) {
    return plain(text).replace(/\s+/g, " ")
}

// Milliseconds a popup stays up; 0 keeps it until dismissed. A sender's own
// positive timeout wins, as it did before; Quickshell 0.3 reports it in
// milliseconds, exactly as it arrived.
function timeout(level, requested) {
    if (Number.isFinite(requested) && requested > 0) return Math.round(requested)
    if (requested === 0 || level === "critical") return 0
    return level === "low" ? 4000 : 6000
}

function progress(hints) {
    const value = hints ? Number(hints.value) : NaN
    return Number.isFinite(value) ? Math.max(0, Math.min(100, Math.round(value))) : -1
}

// "default" is the specification's activation action; a notification with a
// single action is activated by it as well.
function defaultAction(actions) {
    const named = actions.find(action => action.identifier === "default")
    return named ? named.identifier : (actions.length === 1 ? actions[0].identifier : "")
}

// Do Not Disturb holds everything except critical alerts.
function held(paused, level) {
    return paused && level !== "critical"
}
