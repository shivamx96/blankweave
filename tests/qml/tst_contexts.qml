import QtQuick
import QtTest
import "../../defaults/quickshell/Services/ContextModel.js" as Contexts
import "../../defaults/quickshell/Services/Workspaces.js" as Workspaces

TestCase {
    name: "Contexts"

    function window(address, appId, title, workspace) {
        return { address: address, appId: appId, title: title || "", workspace: workspace || 1 }
    }
    readonly property var appName: item => ({ "zen": "Zen Browser", "spotify": "Spotify" })[item.appId] || ""

    function test_projects_data() {
        return [
            { tag: "zed", app: "dev.zed.Zed", title: "chaturanga", name: "chaturanga" },
            { tag: "zed file", app: "dev.zed.Zed", title: "chaturanga — search.rs", name: "chaturanga" },
            { tag: "zed empty", app: "dev.zed.Zed", title: "empty project", name: "" },
            { tag: "t3", app: "com.t3tools.T3Code", title: "chaturanga / Chess engine", name: "chaturanga" },
            { tag: "t3 bare", app: "com.t3tools.T3Code", title: "T3 Code", name: "" },
            { tag: "code", app: "code", title: "main.py - blankweave - Visual Studio Code", name: "blankweave" },
            { tag: "code unclear", app: "code", title: "main.py - Visual Studio Code", name: "" },
            { tag: "idea", app: "jetbrains-idea", title: "shop – Main.java", name: "shop" },
            { tag: "browser", app: "zen", title: "secret / page — Zen Browser", name: "" },
            { tag: "terminal", app: "com.mitchellh.ghostty", title: "~/work/thing", name: "" }
        ]
    }
    function test_projects(data) { compare(Contexts.project(window("a", data.app, data.title)), data.name) }

    function test_short_names() {
        const names = {
            "Google Chrome": "Chrome", "Google Chrome (beta)": "Chrome", "Visual Studio Code": "Code",
            "Microsoft Edge": "Edge", "Image Viewer": "Images", "Helium Browser": "Helium",
            "Google Chromecast": "Google", "Cities: Skylines II": "Cities", "Spotify": "Spotify"
        }
        for (const name in names)
            compare(Contexts.suggest([window("a", "app")], () => name).text, names[name])
        // A project is never taken for an application.
        compare(Contexts.suggest([window("z", "dev.zed.Zed", "image viewer — a.js")], appName).text, "image")
    }

    function test_suggestions() {
        const zed = window("z", "dev.zed.Zed", "chaturanga"), web = window("w", "zen", "A page")
        const thread = window("t", "com.t3tools.T3Code", "Chaturanga / Tests")
        const suggestion = Contexts.suggest([web, zed, thread], appName)
        compare(suggestion.text, "chaturanga")
        compare(suggestion.sources, ["z", "t"])
        // Two projects, equally present: no guess.
        compare(Contexts.suggest([zed, window("o", "dev.zed.Zed", "other")], appName), null)
        compare(Contexts.suggest([web, window("x", "zen", "Another")], appName).text, "Zen")
        compare(Contexts.suggest([web, window("s", "spotify")], appName), null)
        compare(Contexts.suggest([window("u", "unknown")], appName), null)
        compare(Contexts.suggest([], appName), null)
        // One word, but two projects that share it are still two.
        const shop = window("s1", "dev.zed.Zed", "My shop — a.js"), blog = window("s2", "dev.zed.Zed", "My blog — b.js")
        compare(Contexts.suggest([shop], appName).text, "My")
        compare(Contexts.suggest([shop, blog], appName), null)
        compare(Contexts.label(1, { 1: "Chess engine" }, {}).text, "Chess engine")
    }

    function test_names_do_not_jump_around() {
        const web = window("w", "zen", "A page"), zed = window("z", "dev.zed.Zed", "chaturanga")
        const app = Contexts.settle(null, [web], appName)
        compare(app.text, "Zen")
        // Another application beside it changes nothing; a project does.
        compare(Contexts.settle(app, [web, window("s", "spotify")], appName), app)
        const project = Contexts.settle(app, [web, zed], appName)
        compare(project.text, "chaturanga")
        // The same window on another project keeps the name until it is gone.
        compare(Contexts.settle(project, [web, window("z", "dev.zed.Zed", "other")], appName), project)
        compare(Contexts.settle(project, [web], appName).text, "Zen")
        compare(Contexts.settle(project, [], appName), null)
        const all = Contexts.settleAll({}, [zed, window("p", "zen", "", 3), window("h", "zen", "", -98)], appName)
        compare(Object.keys(all), ["1", "3"])
        compare(Contexts.settleAll(all, [zed, window("p", "zen", "", 3)], appName), all)
    }

    function test_labels() {
        const suggestions = { 1: { text: "chaturanga" }, 2: { text: "Spotify" } }
        compare(Contexts.label(1, { 1: " Chess\n" }, suggestions), { text: "Chess", kind: "own" })
        compare(Contexts.label(2, {}, suggestions), { text: "Spotify", kind: "suggested" })
        compare(Contexts.label(3, null, suggestions), { text: "Workspace 3", kind: "number" })
        compare(Contexts.renamed({ 1: "A", 2: "B", 99: "C" }, 2, "  "), { 1: "A" })
        compare(Contexts.renamed(null, 4, "x".repeat(90))[4].length, 32)
        compare(Contexts.clean("a\u202eb\tc"), "a b c")
    }

    function test_cards() {
        const all = [{ id: 4, occupied: true }, { id: 2, occupied: false }, { id: 1, occupied: false }, { id: -98, occupied: true }]
        compare(Contexts.cards(all, 2).map(card => card.id), [2, 4])
    }

    function test_focus_checks_the_address() {
        compare(Workspaces.focusWindow("55dc2c", true), "hl.dsp.focus({ window = \"address:0x55dc2c\" })")
        compare(Workspaces.focusWindow("55\" })", true), "")
    }
}
