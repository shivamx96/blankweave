import QtQuick
import QtTest
import "../../defaults/quickshell/Services/FrameModel.js" as Frame
import "../../defaults/quickshell/Services/Workspaces.js" as Workspaces

TestCase {
    name: "Frame"
    readonly property var screen: ({ x: 1000, y: 0, width: 1600, height: 800 })

    function widget(kind, text, stale) {
        return { live: kind ? { kind: kind, text: text } : null, dataStale: Boolean(stale) }
    }
    function window(address, x, y, width, height, floating) {
        return { address: address, workspace: 1, floating: Boolean(floating), x: x, y: y, width: width, height: height }
    }

    function test_most_important_first() {
        compare(Frame.pick([]), null)
        compare(Frame.pick([widget(null), widget("activity", ""), widget("unknown", "x")]), null)
        const all = Frame.kinds.map(kind => widget(kind.id, kind.id))
        for (let first = 0; first < all.length; first++) {
            const picked = Frame.pick(all.slice(first).reverse())
            compare(picked.live.kind, Frame.kinds[first].id)
            compare(picked.source, all[first])
            compare(picked.level, Frame.kinds[first].level)
        }
        // A fault read from old data is not a fault now.
        compare(Frame.pick([widget("battery", "Battery 9%", true), widget("activity", "Build")]).live.text, "Build")
        compare(Frame.pick([widget("resource", "one"), widget("resource", "two")]).live.text, "one")
    }

    function test_rows_need_real_geometry() {
        compare(Frame.row("a", 1, { at: [4, 5], size: [6, 7], floating: true }).width, 6)
        for (const data of [null, {}, { at: [1, 2] }, { at: [1], size: [1, 1] }, { at: [1, 2], size: [0, 5] }, { at: ["x", 2], size: [5, 5] }])
            compare(Frame.row("a", 1, data), null)
    }

    function test_pinned_windows_are_not_work() {
        const pinned = { lastIpcObject: { pinned: true } }
        compare(Frame.occupied(null), false)
        compare(Frame.occupied({ toplevels: { values: [pinned] } }), false)
        compare(Frame.occupied({ toplevels: { values: [pinned, { lastIpcObject: { pinned: false } }] } }), true)
        // Not described yet: a window that just opened counts.
        compare(Frame.occupied({ toplevels: { values: [{ lastIpcObject: {} }] } }), true)
        compare(Frame.row("a", 1, { at: [1, 2], size: [5, 5], pinned: true }), null)
    }

    function test_miniature() {
        const map = Frame.miniature([window("f", 1400, 200, 400, 400, true), window("l", 1000, 0, 800, 800), window("r", 1800, 0, 800, 800)], screen, 16, 120)
        compare(map.width, 32)
        compare(map.windows.map(item => item.address), ["l", "r", "f"])
        const left = map.windows[0], right = map.windows[1]
        compare(left.x, 0)
        compare(left.x + left.width, right.x)
        compare(right.x + right.width, map.width)
        compare(left.height, 16)
        // Windows past the edges widen it, but never beyond the limit.
        const wide = Frame.miniature([window("a", 0, 0, 1000, 800), window("b", 2600, 0, 9000, 800)], screen, 16, 120)
        compare(wide.width, 120)
        verify(wide.view.x > 0)
        // A sliver still shows, and no screen means nothing to draw.
        compare(Frame.miniature([window("s", 1000, 0, 1, 1)], screen, 16, 120).windows[0].width, 2)
        compare(Frame.miniature([], null, 16, 120).windows.length, 0)
    }

    function test_places() {
        const all = [{ id: 7, monitor: "A", occupied: true }, { id: 2, monitor: "A", occupied: true }, { id: 3, monitor: "B", occupied: true },
            { id: 1, monitor: "A", occupied: true }, { id: 4, monitor: "A", occupied: false }, { id: -98, monitor: "A", occupied: true }, { id: 12, monitor: "A", occupied: true }]
        const places = Frame.places(all, "A", 1)
        compare(places.used, [2, 7])
        // Workspace 3 is on the other display, so it is not offered as empty.
        compare(places.empty, [4, 5])
    }

    function test_summon_matches_the_keys() {
        compare(Workspaces.summon(3, false, 2, true), "hl.dsp.focus({ workspace = 3, on_current_monitor = true })")
        compare(Workspaces.summon(3, true, 2, true), "hl.dsp.workspace.move({ monitor = \"+1\" })")
        compare(Workspaces.summon(3, true, 1, true), "hl.dsp.focus({ workspace = 3, on_current_monitor = true })")
        compare(Workspaces.summon(3, false, 1, false), "focusworkspaceoncurrentmonitor 3")
    }
}
