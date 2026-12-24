.pragma library

// Pure rules for activities: work in progress that a script or an agent posts
// through `blankweave activity`. Shared by the centre and its tests.

const ID = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$/

// Seconds without an update before an activity nobody owns is given up on.
const DEFAULT_TIMEOUT = 900
const MAX_TIMEOUT = 86400

// A caller chooses ids, so a map keyed by them is only ever read through
// this: "constructor" is a valid id and must not find Object's own member.
function own(map, key) {
    return Object.prototype.hasOwnProperty.call(map, key) ? map[key] : null
}

// "" for anything that could not be a caller's handle.
function id(value) {
    const text = String(value === undefined || value === null ? "" : value)
    return ID.test(text) ? text : ""
}

// One bounded line of plain text; a caller's text is never markup.
function text(value, limit) {
    const line = String(value === undefined || value === null ? "" : value)
        .replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/ {2,}/g, " ").trim()
    return line.length > limit ? line.slice(0, limit - 1).replace(/\s+$/, "") + "…" : line
}

// 0–100, or -1 for work that cannot say how far along it is.
function progress(value) {
    if (value === undefined || value === null || value === "") return -1
    const number = Number(value)
    return Number.isFinite(number) && number >= 0 ? Math.min(100, Math.round(number)) : -1
}

// The process whose exit ends the activity, or 0 for none.
function owner(value) {
    const pid = Number(value)
    return Number.isInteger(pid) && pid > 1 ? pid : 0
}

// Every activity ends on its own: with an owner it ends when the owner does,
// and a timeout is optional; without one it needs a timeout.
function timeout(pid, requested) {
    const seconds = Number(requested)
    if (Number.isFinite(seconds) && seconds > 0) return Math.min(MAX_TIMEOUT, Math.round(seconds))
    return pid > 0 ? 0 : DEFAULT_TIMEOUT
}

function result(state, detail) {
    if (state === "lost") return "Stopped without reporting a result"
    const word = state === "failed" ? "Failed" : "Finished"
    return detail ? word + " · " + detail : word
}

function glyph(state) {
    return state === "failed" ? "󰅖" : (state === "done" ? "󰄬" : "󰔟")
}
