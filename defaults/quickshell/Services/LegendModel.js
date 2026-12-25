.pragma library

// What the legend lists: every bundled action whose effective binding includes
// Super, in catalog order, with the families that differ only by direction or
// workspace number folded into one row each. Pure, so tests need no shell.

var SUPER = 64
var MASKS = { SUPER: 64, CTRL: 4, CONTROL: 4, ALT: 8, SHIFT: 1 }
// Super is held while the legend shows, so only the other modifiers are drawn.
var MODIFIERS = [[4, "Ctrl"], [8, "Alt"], [1, "Shift"]]
// Catalog groups too small to stand alone join a neighbour.
var SECTIONS = { "Window management": "Windows", "Notifications": "Panels" }
var KEYS = {
    left: "←", right: "→", up: "↑", down: "↓", "return": "Enter", space: "Space",
    slash: "/", comma: ",", period: ".", minus: "-", equal: "=", semicolon: ";",
    apostrophe: "'", grave: "`", bracketleft: "[", bracketright: "]", backslash: "\\",
    backspace: "Backspace", escape: "Esc", tab: "Tab", "delete": "Delete", print: "Print",
    home: "Home", end: "End", prior: "Page up", next: "Page down",
    "mouse:272": "Left button", "mouse:273": "Right button"
}
var ARROWS = ["left", "right", "up", "down"]
var DIGITS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
function numbered(prefix) { return DIGITS.map((digit, index) => prefix + (index + 1)) }
var FAMILIES = [
    { ids: ARROWS.map(side => "focus-" + side), keys: ARROWS, label: "Move focus", cap: "← ↑ ↓ →" },
    { ids: ARROWS.map(side => "move-" + side), keys: ARROWS, label: "Move window", cap: "← ↑ ↓ →" },
    { ids: ARROWS.map(side => "resize-" + side), keys: ARROWS, label: "Resize window", cap: "← ↑ ↓ →" },
    { ids: ["workspace-previous", "workspace-next"], keys: ["left", "right"], label: "Previous or next workspace", cap: "← →" },
    { ids: numbered("workspace-"), keys: DIGITS, label: "Go to workspace", cap: "1 – 0" },
    { ids: numbered("move-workspace-"), keys: DIGITS, label: "Move window to workspace", cap: "1 – 0" }
]
// Fixed pointer gestures live outside the catalog; the legend still names them.
var POINTER = [
    { id: "drag-move", label: "Drag to move window", fallback: "SUPER + mouse:272", section: "Windows" },
    { id: "drag-resize", label: "Drag to resize window", fallback: "SUPER + mouse:273", section: "Windows" }
]

function own(map, key) { return Object.prototype.hasOwnProperty.call(map, key) }

function parseList(text) {
    try {
        const value = JSON.parse(text)
        return Array.isArray(value) ? value : []
    } catch (error) {
        return []
    }
}

// "SUPER + SHIFT + left" as { mask, key }, or null.
function chord(text) {
    const parts = String(text || "").split("+").map(part => part.trim()).filter(Boolean)
    if (parts.length === 0) return null
    const key = parts.pop()
    let mask = 0
    for (const part of parts) {
        const bit = MASKS[part.toUpperCase()]
        if (!bit) return null
        mask |= bit
    }
    return { mask: mask, key: key }
}

// The compositor's bindings by Blankweave action id. The first one wins.
function bound(binds) {
    const result = {}
    for (const row of Array.isArray(binds) ? binds : []) {
        if (!row || typeof row.description !== "string" || !row.description.startsWith("blankweave:")) continue
        if (typeof row.key !== "string" || row.key === "" || typeof row.modmask !== "number") continue
        if (row.submap) continue
        const id = row.description.slice("blankweave:".length)
        if (!own(result, id)) result[id] = { mask: row.modmask, key: row.key }
    }
    return result
}

function keyLabel(key) {
    const name = String(key)
    const lower = name.toLowerCase()
    if (own(KEYS, lower)) return KEYS[lower]
    return name.length === 1 ? name.toUpperCase() : name
}

function caps(mask, last) {
    return MODIFIERS.filter(entry => mask & entry[0]).map(entry => entry[1]).concat([last])
}

function sections(catalog, binds) {
    const entries = (Array.isArray(catalog) ? catalog : []).filter(entry =>
        entry && typeof entry.id === "string" && typeof entry.label === "string" && typeof entry.default === "string")
    const live = bound(binds)
    // Without the compositor's list the defaults stand in; with it, an action
    // that has no binding is left out rather than shown with a key it lost.
    const known = Object.keys(live).length > 0
    function effective(id, fallback) {
        const value = known ? (own(live, id) ? live[id] : null) : chord(fallback)
        return value && (value.mask & SUPER) ? value : null
    }
    const chords = {}
    for (const entry of entries) chords[entry.id] = effective(entry.id, entry.default)

    const folded = {}
    for (const family of FAMILIES) {
        const first = own(chords, family.ids[0]) ? chords[family.ids[0]] : null
        const uniform = first !== null && family.ids.every((id, index) => {
            const value = own(chords, id) ? chords[id] : null
            return value !== null && value.mask === first.mask && value.key.toLowerCase() === family.keys[index]
        })
        if (!uniform) continue
        family.ids.forEach((id, index) => folded[id] = index === 0 ? { label: family.label, keys: caps(first.mask, family.cap) } : null)
    }

    const order = []
    const rows = {}
    function add(title, row) {
        if (!own(rows, title)) { rows[title] = []; order.push(title) }
        rows[title].push(row)
    }
    for (const entry of entries) {
        const value = chords[entry.id]
        if (value === null) continue
        const group = String(entry.group || "Shortcuts")
        const title = own(SECTIONS, group) ? SECTIONS[group] : group
        if (own(folded, entry.id)) {
            if (folded[entry.id] !== null) add(title, { id: entry.id, label: folded[entry.id].label, keys: folded[entry.id].keys })
            continue
        }
        add(title, { id: entry.id, label: entry.label, keys: caps(value.mask, keyLabel(value.key)) })
    }
    for (const gesture of POINTER) {
        const value = effective(gesture.id, gesture.fallback)
        if (value !== null && own(rows, gesture.section))
            add(gesture.section, { id: gesture.id, label: gesture.label, keys: caps(value.mask, keyLabel(value.key)) })
    }
    return order.map(title => ({ title: title, rows: rows[title] }))
}

// Sections dealt into columns in order, each column close to the same height.
function columns(list, count) {
    const total = Math.max(1, Math.min(Math.floor(count) || 1, list.length))
    const weight = section => section.rows.length + 1.5
    let remaining = list.reduce((sum, section) => sum + weight(section), 0)
    const result = []
    let current = []
    let height = 0
    for (const section of list) {
        const target = remaining / (total - result.length)
        if (current.length > 0 && result.length < total - 1 && height + weight(section) / 2 > target) {
            result.push(current)
            remaining -= height
            current = []
            height = 0
        }
        current.push(section)
        height += weight(section)
    }
    if (current.length > 0) result.push(current)
    return result
}
