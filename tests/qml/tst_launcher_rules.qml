import QtQuick
import QtTest
import "../../defaults/quickshell/Launcher/Match.js" as Match
import "../../defaults/quickshell/Launcher/Windows.js" as Windows

TestCase {
    name: "LauncherRules"

    function test_matchTiers() {
        const entry = {name: "Zen Browser", genericName: "Web Browser", id: "zen", comment: "Browse the web", keywords: ["internet"]}
        compare(Match.score(entry, "zen browser"), 0)
        compare(Match.score(entry, "zen"), 10)
        compare(Match.score({name: "Files", id: "thunar"}, "thu"), 20)
        compare(Match.score(entry, "brow"), 30)
        compare(Match.score({name: "Zen", genericName: "Web Browser", id: "zen"}, "web"), 40)
        compare(Match.score({name: "Files", id: "org.xfce.thunar"}, "thunar"), 50)
        compare(Match.score(entry, "internet"), 60)
        compare(Match.score(entry, "zen internet"), 60)
        compare(Match.score(entry, "zen missing"), -1)
        compare(Match.score({}, "anything"), -1)
    }

    function test_matchNormalises() {
        compare(Match.normalized("  ZEN  "), "zen")
        compare(Match.terms(" two   words ").join("|"), "two|words")
        verify(Match.contains("Some Clipboard TEXT", "text some"))
        verify(!Match.contains("Some clipboard text", "text other"))
        verify(Match.contains("anything", ""))
    }

    function test_windowsParse() {
        compare(Windows.parse("").length, 0)
        compare(Windows.parse("not json").length, 0)
        compare(Windows.parse('{"address":"0x1"}').length, 0)
        const rows = Windows.parse(JSON.stringify([
            {address: "0xabc123", mapped: true, title: "Notes", class: "editor", workspace: {id: 2, name: "2"}, focusHistoryID: 0},
            {address: "0xabc124", title: "", class: "", workspace: {id: 1, name: "1"}},
            {address: "0xabc125", mapped: false, title: "Gone", class: "editor"},
            {address: "abc126", mapped: true, title: "No prefix", class: "editor"},
            {address: "0xABC127", mapped: true, title: "Upper", class: "editor"},
            {address: "0xabc128", mapped: true, title: "", initialClass: "fallback"},
            null
        ]))
        compare(rows.length, 2)
        compare(rows[0].address, "0xabc123")
        compare(rows[0].appId, "editor")
        compare(rows[0].workspaceId, 2)
        compare(rows[0].recency, 0)
        compare(rows[1].appId, "fallback")
        compare(rows[1].workspaceId, 0)
        compare(rows[1].recency, 1000)
    }

    function test_windowsPlace() {
        compare(Windows.place({workspaceId: 4, workspaceName: "4"}), "Window on workspace 4")
        compare(Windows.place({workspaceId: 7, workspaceName: "mail"}), "Window on workspace mail")
        compare(Windows.place({workspaceId: -98, workspaceName: "special:scratch"}), "Window on a special workspace")
        compare(Windows.place({workspaceId: 0, workspaceName: ""}), "Open window")
    }

    function test_windowsFocusRequest() {
        compare(Windows.focusRequest("0x55aa01", true), 'hl.dsp.focus({ window = "address:0x55aa01" })')
        compare(Windows.focusRequest("0x55aa01", false), "focuswindow address:0x55aa01")
        compare(Windows.focusRequest('0x55" }) os.execute("x', true), "")
        compare(Windows.focusRequest("", true), "")
        compare(Windows.focusRequest("0x55aa01 extra", false), "")
    }
}
