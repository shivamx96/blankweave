import QtQuick
import "../Settings/Catalog.js" as Catalog

// Settings rows, in the Catalog's own relevance order.
LauncherProvider {
    providerId: "settings"

    function results(query) {
        if (!query)
            return []
        return Catalog.searchSettings(query).map(result => {
            const page = Catalog.pages.find(page => page.id === result.pageId)
            return {
                "id": result.id,
                "title": result.title,
                "subtitle": page ? page.title : "",
                "glyph": "󰒓",
                "hint": "Enter",
                "score": result.score,
                "target": result.pageId + "/" + result.id
            }
        })
    }

    function action(row) {
        return { "setting": row.target }
    }
}
