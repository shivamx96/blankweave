.pragma library

// Pure rules for what a workspace is called and what its overview shows.
// A name the user typed wins; otherwise a name is suggested from the windows,
// and with nothing clear to go by the workspace keeps its number.

const LIMIT = 32

// One bounded line of plain text, or "".
function clean(value) {
    const text = String(value === undefined || value === null ? "" : value)
        .replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u2069]/g, " ").replace(/\s+/g, " ").trim()
    return Array.from(text).slice(0, LIMIT).join("").trim()
}

// Suggested names are one word, the first; only a typed name can be longer.
function word(text) { return text.split(" ")[0].replace(/[:,;]+$/, "") }

// Applications whose first word says little, by how their name starts.
const SHORT_NAMES = {
    "google chrome": "Chrome",
    "google messages": "Messages",
    "microsoft edge": "Edge",
    "visual studio code": "Code",
    "gnu image manipulation program": "GIMP",
    "lm studio": "LMStudio",
    "document viewer": "Documents",
    "image viewer": "Images",
    "file roller": "Archives"
}

// One word for an application.
function shortName(name) {
    const lower = name.toLowerCase()
    const known = Object.keys(SHORT_NAMES).find(start => lower === start || lower.startsWith(start + " "))
    return known ? SHORT_NAMES[known] : word(name)
}

// The project a window says it has open. Only applications known to put the
// project in a fixed place in their title are read: any other title, a web
// page above all, may change constantly or be private.
function project(window) {
    const app = String(window.appId || "").toLowerCase(), title = String(window.title || "")
    let found = ""
    if (/^dev\.zed\.zed/.test(app)) found = title.split(" — ")[0]
    else if (/^jetbrains-/.test(app)) found = title.includes(" – ") ? title.split(" – ")[0] : ""
    else if (/^(code|code-oss|code-insiders|codium|vscodium|cursor)$/.test(app)) {
        // "file - folder - Editor"; with one part fewer the file and the folder look alike.
        const parts = title.split(" - ")
        found = parts.length >= 3 ? parts[parts.length - 2] : ""
    }
    else if (/^com\.t3tools\.t3code/.test(app)) found = title.includes(" / ") ? title.split(" / ")[0] : ""
    found = clean(found)
    return /^(empty project|untitled|welcome)$/i.test(found) ? "" : found
}

// A name for these windows, as {text, project, sources}, or null when nothing
// stands out. `appName` turns a window into its application's name.
function suggest(windows, appName) {
    const projects = []
    for (const window of windows) {
        const name = project(window)
        if (!name) continue
        const known = projects.find(item => item.text.toLowerCase() === name.toLowerCase())
        if (known) known.sources.push(window.address)
        else projects.push({ text: name, project: true, sources: [window.address] })
    }
    if (projects.length) {
        const most = Math.max(...projects.map(item => item.sources.length))
        const leading = projects.filter(item => item.sources.length === most)
        // Projects are told apart by their whole names, then shortened.
        return leading.length === 1 ? Object.assign(leading[0], { text: word(leading[0].text) }) : null
    }
    const apps = windows.map(window => String(window.appId || ""))
    if (!apps.length || !apps[0] || apps.some(app => app !== apps[0])) return null
    const text = shortName(clean(appName(windows[0])))
    return text ? { text: text, project: false, sources: windows.map(window => window.address) } : null
}

// Keep a suggestion while any window it came from is still there, so switching
// tabs, files, or windows never renames a workspace. A project replaces an
// application's name, because it says more.
function settle(previous, windows, appName) {
    const kept = previous && windows.some(window => previous.sources.includes(window.address))
    if (kept && previous.project) return previous
    const next = suggest(windows, appName)
    return kept && !(next && next.project) ? previous : next
}

// The suggestions for every workspace with windows, keyed by id. Returns
// `previous` itself when nothing changed.
function settleAll(previous, rows, appName) {
    const groups = {}, result = {}
    for (const row of rows) {
        if (!(row.workspace >= 1 && row.workspace <= 10)) continue
        groups[row.workspace] = (groups[row.workspace] || []).concat([row])
    }
    for (const id in groups) {
        const next = settle(previous[id], groups[id], appName)
        if (next) result[id] = next
    }
    return JSON.stringify(result) === JSON.stringify(previous) ? previous : result
}

// What to call workspace `id`: {text, kind}, kind "own", "suggested", "number".
function label(id, names, suggestions) {
    const own = clean(names ? names[id] : "")
    if (own) return { text: own, kind: "own" }
    const suggestion = suggestions[id]
    if (suggestion) return { text: suggestion.text, kind: "suggested" }
    return { text: "Workspace " + id, kind: "number" }
}

// `names` with one entry set, or removed by empty text.
function renamed(names, id, text) {
    const next = {}
    for (let key = 1; key <= 10; key++) {
        const value = clean(key === id ? text : names ? names[key] : "")
        if (value) next[key] = value
    }
    return next
}

// The overview's cards: every workspace with windows on any display, plus the
// one showing here, by number.
function cards(workspaces, activeId) {
    return workspaces.filter(item => item.id >= 1 && item.id <= 10 && (item.occupied || item.id === activeId))
        .sort((a, b) => a.id - b.id)
}
