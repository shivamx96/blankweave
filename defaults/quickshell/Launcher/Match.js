.pragma library

// The launcher's one text matcher. Every provider that ranks by name goes
// through it, so an application, a window, and an action that match a query
// equally well land in the same tier of their own band.

function normalized(value) {
    return String(value || "").toLowerCase().trim()
}

function terms(query) {
    return normalized(query).split(/\s+/).filter(term => term !== "")
}

// Lower is better; -1 means some word of the query matched nothing. `fields`
// carries name, genericName, id, comment, and keywords, any of them optional.
function score(fields, query) {
    const wanted = normalized(query)
    const name = normalized(fields.name)
    const genericName = normalized(fields.genericName)
    const id = normalized(fields.id)
    const comment = normalized(fields.comment)
    const keywords = normalized((fields.keywords || []).join(" "))
    const haystack = [name, genericName, id, comment, keywords].join(" ")
    const words = terms(wanted)
    for (let index = 0; index < words.length; index++) {
        if (!haystack.includes(words[index]))
            return -1
    }
    if (name === wanted) return 0
    if (name.startsWith(wanted)) return 10
    if (id.startsWith(wanted)) return 20
    if (name.includes(wanted)) return 30
    if (genericName.includes(wanted)) return 40
    if (id.includes(wanted)) return 50
    return 60
}

// Whether every word of the query occurs in the text; used where recency,
// not relevance, is the order.
function contains(text, query) {
    const haystack = normalized(text)
    return terms(query).every(term => haystack.includes(term))
}
