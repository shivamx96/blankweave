import QtQuick
import QtTest
import "../../defaults/quickshell/Services"
import "../../defaults/quickshell/Modules"
import "../../defaults/quickshell/Components"
import "../../defaults/quickshell/Services/ActivityPolicy.js" as Activity
import "../../defaults/quickshell/Services/NotificationPolicy.js" as Policy

// The centre is driven with plain objects: no server and no session bus.
// A TestCase is never visible, so the card lives beside it in the scene.
Item {
    id: scene
    width: 600; height: 600
    QtObject {
        id: theme
        property bool reducedMotion: false
        property bool highContrast: false
        property int notificationWidth: 420
        property int notificationRadius: 20
        property int widgetRadius: 8
        property int osdBarHeight: 4
        property real borderWidth: 1
        property int heroIconSize: 21
        property int iconSize: 16
        property int textSize: 13
        property int smallTextSize: 12
        property int microTextSize: 11
        property color barHighlight: "#20ffffff"
        property color panelSurface: "#202020"
        property color outline: "#606060"
        property color outlineStrong: "#909090"
        property color sliderTrack: "#909090"
        property color text: "#ffffff"
        property color textMuted: "#aaaaaa"
        property color accent: "#5588ff"
        property color accentBright: "#99aaff"
        property color accentSurface: "#405588ff"
        property color critical: "#ff8888"
        property color focusIndicator: "#ffffff"
        property color surfaceHover: "#303030"
        property color surfacePressed: "#404040"
        property color stateFillClear: "#00303030"
        property bool gradientEnabled: false
        property string fontFamily: "sans-serif"
        property string iconFontFamily: "sans-serif"
        property int motionDuration: 0
        property int motionEasing: Easing.OutCubic
        function spacing(name) { return 12 }
    }
    NotificationCard {
        id: card
        theme: theme
        row: test.cardRow
        width: implicitWidth; height: implicitHeight
        property var events: []
        onActivated: events.push("activated")
        onDismissed: events.push("dismissed")
        onActionPressed: identifier => events.push("action:" + identifier)
    }
    TestCase {
        id: test
        name: "Notifications"
        when: windowShown
        property int nextId: 0
        property var invoked: []

        Component {
            id: centreComponent
            NotificationCenter {
                ticking: false
                // The service watches an owning process; record what it was asked.
                property var watched: []
                function watchOwner(id, pid) { watched.push("watch:" + id + ":" + pid) }
                function releaseOwner(id) { watched.push("release:" + id) }
            }
        }
        Component { id: holdComponent; OverlayHold { } }
        Component { id: panelComponent; QtObject { property bool open: false } }
        Component { id: sessionComponent; QtObject { property var panels: [] } }
        property var centre: null

        function action(identifier, text) {
            return {"identifier": identifier, "text": text, "invoke": () => { test.invoked.push(identifier) }}
        }
        // A stand-in for the server's notification object, signals included.
        function send(properties) {
            nextId += 1
            const handlers = {}
            const signal = name => ({
                "connect": handler => { (handlers[name] = handlers[name] || []).push(handler) },
                "emit": value => { (handlers[name] || []).forEach(handler => handler(value)) }
            })
            const item = Object.assign({
                "id": nextId, "tracked": false, "appName": "Mail", "appIcon": "", "image": "", "summary": "Hello",
                "body": "", "urgency": 1, "actions": [], "resident": false, "transient": false, "expireTimeout": -1,
                "hints": {}, "outcome": ""
            }, properties || {})
            for (const name of ["closed", "summaryChanged", "bodyChanged", "hintsChanged", "actionsChanged", "urgencyChanged"])
                item[name] = signal(name)
            item.expire = () => { item.outcome = "expired"; item.closed.emit(0) }
            item.dismiss = () => { item.outcome = "dismissed"; item.closed.emit(1) }
            centre.accept(item)
            return item
        }
        function titles() { return centre.popups.map(row => row.title) }
        function archived() { return centre.history.map(row => row.title) }
        function init() {
            nextId = 0; invoked = []
            centre = createTemporaryObject(centreComponent, test)
        }

        function test_stack_limit_and_order() {
            for (const name of ["a", "b", "c", "d", "e"]) send({"summary": name})
            compare(titles(), ["d", "c", "b", "a"])
            compare(centre.waitingCount, 1)
            compare(centre.displayedCount, 4)
            centre.dismiss("n1")
            compare(titles(), ["e", "d", "c", "b"])
            compare(centre.waitingCount, 0)
            centre.dismissAll()
            compare(titles(), [])
            compare(archived(), ["b", "c", "d", "e", "a"])
        }

        function test_timeouts_hover_and_idle() {
            compare(Policy.timeout("low", -1), 4000)
            compare(Policy.timeout("normal", -1), 6000)
            compare(Policy.timeout("critical", -1), 0)
            compare(Policy.timeout("normal", 0), 0)
            compare(Policy.timeout("critical", 2500), 2500)
            const low = send({"summary": "low", "urgency": 0})
            const normal = send({"summary": "normal"})
            const critical = send({"summary": "critical", "urgency": 2})
            const own = send({"summary": "own", "expireTimeout": 15000})
            centre.advance(3999); compare(low.outcome, "")
            centre.advance(1); compare(low.outcome, "expired")
            // A pointer resting on a card holds it; so does an absent user.
            centre.hold("n2", true)
            centre.advance(5000); compare(normal.outcome, "")
            centre.hold("n2", false)
            centre.idle = true
            centre.advance(5000); compare(normal.outcome, ""); compare(own.outcome, "")
            centre.idle = false
            centre.advance(2000); compare(normal.outcome, "expired"); compare(own.outcome, "")
            centre.advance(3999); compare(own.outcome, ""); centre.advance(1); compare(own.outcome, "expired")
            centre.advance(600000); compare(critical.outcome, "")
            compare(titles(), ["critical"])
        }

        function test_transient_expires_while_idle_and_is_not_archived() {
            const shot = send({"summary": "shot", "transient": true})
            centre.idle = true
            centre.advance(6000)
            compare(shot.outcome, "expired")
            compare(archived(), [])
        }

        function test_do_not_disturb() {
            centre.paused = true
            const held = send({"summary": "held"})
            const alarm = send({"summary": "alarm", "urgency": 2})
            const passing = send({"summary": "passing", "transient": true})
            compare(titles(), ["alarm"])
            compare(centre.waitingCount, 1)
            compare(held.outcome, "")
            // Only relevant in the moment: dropped, never replayed on resume.
            compare(passing.outcome, "expired")
            centre.advance(60000); compare(held.outcome, "")
            centre.paused = false
            compare(titles(), ["alarm", "held"])
            compare(centre.waitingCount, 0)
            centre.advance(6000); compare(held.outcome, "expired")
        }

        function test_muted_application_skips_the_screen() {
            centre.blocked = ["Chat"]
            const muted = send({"appName": "Chat", "summary": "muted", "urgency": 2})
            send({"summary": "shown"})
            compare(titles(), ["shown"])
            compare(archived(), ["muted"])
            compare(muted.outcome, "expired")
            compare(centre.apps, ["Chat", "Mail"])
        }

        function test_activation_and_actions() {
            const both = send({"summary": "both", "actions": [action("default", "Open"), action("later", "Later")]})
            compare(centre.popups[0].activation, "default")
            compare(centre.popups[0].actions.map(item => item.identifier), ["later"])
            centre.activate("n1")
            compare(invoked, ["default"]); compare(both.outcome, "dismissed")

            const sole = send({"summary": "sole", "actions": [action("view", "View")]})
            compare(centre.popups[0].activation, "view"); compare(centre.popups[0].actions.length, 0)
            centre.activate("n2")
            compare(invoked, ["default", "view"]); compare(sole.outcome, "dismissed")

            const plain = send({"summary": "plain"})
            centre.activate("n3")
            compare(plain.outcome, "dismissed"); compare(invoked.length, 2)

            const sticky = send({"summary": "resident", "resident": true, "actions": [action("a", "A"), action("b", "B")]})
            compare(centre.popups[0].activation, "")
            verify(centre.invoke("n4", "b")); compare(invoked[2], "b"); compare(sticky.outcome, "")
            verify(!centre.invoke("n4", "missing"))
            verify(!centre.invoke("n99", "a"))
            centre.dismiss("n4"); compare(sticky.outcome, "dismissed")
        }

        function test_archive_restore_and_limits() {
            centre.historyLimit = 3
            for (const name of ["a", "b", "c", "d"]) { send({"summary": name}); centre.dismissAll() }
            compare(archived(), ["d", "c", "b"])
            verify(centre.history.every(row => !row.live && row.actions.length === 0))
            const key = centre.history[1].key
            centre.restore(key)
            compare(titles(), ["c"]); compare(archived(), ["d", "b"])
            // A restored row is a plain reminder: it expires back into the archive.
            centre.activate(centre.popups[0].key)
            compare(titles(), []); compare(archived(), ["c", "d", "b"])
            centre.restore(centre.history[0].key)
            centre.advance(6000)
            compare(archived(), ["c", "d", "b"])
            centre.removeHistory(centre.history[1].key)
            compare(archived(), ["c", "b"])
            centre.clearHistory()
            compare(archived(), [])
            centre.restore("h404"); compare(titles(), [])
        }

        function test_updates_replace_in_place_and_restart_the_countdown() {
            const item = send({"summary": "Copying", "hints": {"value": 10}})
            compare(centre.popups[0].progress, 10)
            centre.advance(5000)
            item.hints = {"value": 80}; item.hintsChanged.emit()
            item.summary = "Almost done"; item.summaryChanged.emit()
            compare(centre.popups.length, 1)
            compare(centre.popups[0].title, "Almost done"); compare(centre.popups[0].progress, 80)
            centre.advance(5000); compare(item.outcome, "")
            centre.advance(1000); compare(item.outcome, "expired")
            compare(Policy.progress({}), -1); compare(Policy.progress({"value": 250}), 100)
        }

        function test_text_and_artwork_are_sanitised() {
            send({"summary": "Hi <b>there</b>\n", "body": "Tom &amp; Jerry <i>x</i>\tList<String> <a href=\"u\">link</a>",
                  "image": "image://qsimage/7/1", "appIcon": "mail-unread", "appName": ""})
            const row = centre.popups[0]
            compare(row.title, "Hi there")
            compare(row.body, "Tom & Jerry x List<String> link")
            compare(row.icon, "image://qsimage/7/1")
            centre.dismissAll()
            // Image data dies with its notification; the archive keeps the app icon.
            compare(centre.history[0].icon, "mail-unread")
            compare(centre.apps, [])
            send({"summary": ""}); compare(centre.popups[0].title, "Notification")
        }

        function test_a_toast_stays_mapped_while_a_panel_is_open() {
            // Unmapping an overlay surface makes the compositor close an open panel.
            const panel = createTemporaryObject(panelComponent, test)
            const session = createTemporaryObject(sessionComponent, test, {"panels": [panel]})
            const hold = createTemporaryObject(holdComponent, test, {"panels": session})
            verify(!hold.mapped)
            hold.wanted = true; verify(hold.mapped)
            hold.wanted = false; verify(!hold.mapped)
            hold.wanted = true; panel.open = true; hold.wanted = false
            verify(hold.mapped)
            panel.open = false; verify(!hold.mapped)
            // A panel opened later does not map an empty surface.
            panel.open = true; verify(!hold.mapped)
            const alone = createTemporaryObject(holdComponent, test)
            alone.wanted = true; verify(alone.mapped); alone.wanted = false; verify(!alone.mapped)
        }

        function test_icons_arrive_unwrapped() {
            // The server wraps a name or a path for its icon provider; a view
            // needs the bare value to notice a name the theme does not have.
            send({"summary": "Named", "image": "image://icon/dialog-information", "desktopEntry": "org.example.Mail"})
            send({"summary": "File", "image": "image://icon//usr/share/pixmaps/mail.png"})
            compare(centre.popups[1].icon, "dialog-information")
            compare(centre.popups[1].desktopEntry, "org.example.Mail")
            compare(centre.iconSource(centre.popups[1]), "")
            compare(centre.popups[0].icon, "/usr/share/pixmaps/mail.png")
            compare(centre.iconSource(centre.popups[0]), "file:///usr/share/pixmaps/mail.png")
            compare(centre.iconSource({"icon": "image://qsimage/7/1"}), "image://qsimage/7/1")
            centre.dismissAll()
            // A name or a path outlives its notification; only image data does not.
            compare(centre.history.map(row => row.icon).sort(), ["/usr/share/pixmaps/mail.png", "dialog-information"])
            compare(Policy.icon(undefined), ""); compare(Policy.icon("firefox"), "firefox")
        }

        function ask(request) { return centre.activityRequest(JSON.stringify(request)) }

        function test_activity_card_stays_until_it_ends() {
            const reply = ask({"action": "start", "title": "Build", "detail": "Compiling", "progress": 10})
            verify(reply.ok); compare(reply.id, "a1")
            compare(titles(), ["Build"])
            const row = centre.popups[0]
            compare(row.key, "aa1"); compare(row.body, "Compiling"); compare(row.progress, 10)
            compare(row.state, "running"); compare(row.glyph, Activity.glyph("running")); compare(row.appName, "")
            compare(centre.activities.map(item => item.title), ["Build"])
            // Running work never counts down, however long it takes.
            centre.advance(3600000)
            compare(titles(), ["Build"])
            verify(ask({"action": "update", "id": "a1", "detail": "Linking", "progress": 90}).ok)
            compare(centre.popups.length, 1)
            compare(centre.popups[0].body, "Linking"); compare(centre.popups[0].progress, 90)
            compare(centre.popups[0].title, "Build")
            verify(ask({"action": "finish", "id": "a1"}).ok)
            compare(centre.activities, [])
            compare(centre.popups[0].body, "Finished"); compare(centre.popups[0].progress, -1)
            compare(centre.popups[0].state, "done"); compare(centre.popups[0].glyph, Activity.glyph("done"))
            // The result is an ordinary card: it leaves on time and is archived.
            centre.advance(5999); compare(titles(), ["Build"])
            centre.advance(1); compare(titles(), [])
            compare(archived(), ["Build"]); compare(centre.history[0].body, "Finished")
            compare(centre.apps, [])
        }

        function test_dismissed_activity_keeps_running_and_reports_its_result() {
            ask({"action": "start", "id": "deploy", "title": "Deploy"})
            centre.dismiss("adeploy")
            compare(titles(), []); compare(archived(), [])
            compare(centre.activities.map(item => item.id), ["deploy"])
            // An update is not a reason to interrupt again.
            verify(ask({"action": "update", "id": "deploy", "progress": 50}).ok)
            compare(titles(), []); compare(centre.activities[0].progress, 50)
            verify(ask({"action": "finish", "id": "deploy", "failed": true, "detail": "Exit status 2"}).ok)
            compare(titles(), ["Deploy"])
            compare(centre.popups[0].body, "Failed · Exit status 2"); compare(centre.popups[0].state, "failed")
            centre.activate("adeploy")
            compare(titles(), []); compare(archived(), ["Deploy"])
        }

        function test_activity_owner_and_timeout() {
            let time = 1000
            centre.now = () => time
            // Owned: no timeout unless one is asked for, and the owner is watched.
            compare(ask({"action": "start", "id": "owned", "title": "Owned", "pid": 4242}).id, "owned")
            compare(centre.watched, ["watch:owned:4242"])
            compare(centre.activities[0].timeout, 0)
            centre.sweepActivities(time + 86400000)
            compare(centre.activities.length, 1)
            centre.loseActivity("owned")
            compare(centre.watched, ["watch:owned:4242", "release:owned"])
            compare(centre.popups[0].body, "Stopped without reporting a result")
            compare(centre.popups[0].state, "lost")
            centre.loseActivity("owned"); compare(centre.popups.length, 1)
            centre.dismissAll()
            // Unowned: given up on after the default time without an update.
            ask({"action": "start", "id": "quiet", "title": "Quiet"})
            compare(centre.activities[0].timeout, Activity.DEFAULT_TIMEOUT)
            time += (Activity.DEFAULT_TIMEOUT - 1) * 1000
            centre.sweepActivities(time); compare(centre.activities.length, 1)
            // An update is a sign of life and restarts the wait.
            ask({"action": "update", "id": "quiet", "progress": 5})
            time += (Activity.DEFAULT_TIMEOUT - 1) * 1000
            centre.sweepActivities(time); compare(centre.activities.length, 1)
            time += 1000
            centre.sweepActivities(time)
            compare(centre.activities, []); compare(centre.popups[0].state, "lost")
            compare(Activity.timeout(0, 30), 30); compare(Activity.timeout(77, 30), 30)
            compare(Activity.timeout(0, 9999999), Activity.MAX_TIMEOUT)
            compare(Activity.owner(1), 0); compare(Activity.owner("12"), 12); compare(Activity.owner(-4), 0)
            compare(Activity.owner(1.5), 0)
        }

        function test_activity_requests_are_validated() {
            compare(centre.activityRequest("not json").error, "malformed request")
            compare(centre.activityRequest("[1]").error, "malformed request")
            compare(ask({"action": "erase"}).error, "unknown action")
            compare(ask({"action": "start", "title": "  "}).error, "a title is required")
            verify(!ask({"action": "start", "title": "x", "id": "no spaces"}).ok)
            verify(!ask({"action": "start", "title": "x", "id": "-leading"}).ok)
            compare(ask({"action": "update", "id": "ghost", "progress": 1}).error, "no such activity")
            compare(ask({"action": "finish", "id": "ghost"}).error, "no such activity")
            compare(titles(), [])
            // An id is the caller's word and may spell a member every object has.
            for (const name of ["constructor", "toString", "hasOwnProperty"]) {
                compare(ask({"action": "update", "id": name, "progress": 1}).error, "no such activity")
                compare(ask({"action": "finish", "id": name}).error, "no such activity")
                centre.loseActivity(name)
            }
            compare(titles(), [])
            compare(ask({"action": "start", "id": "constructor", "title": "Odd name", "pid": 77}).id, "constructor")
            compare(centre.watched, ["watch:constructor:77"])
            verify(ask({"action": "finish", "id": "constructor"}).ok)
            compare(centre.popups[0].body, "Finished")
            centre.dismissAll()
            // Text is one bounded plain line; progress is clamped or unknown.
            ask({"action": "start", "id": "t", "title": "Line\none <b>bold</b>" + "x".repeat(200), "detail": "a\tb", "progress": 250})
            const row = centre.popups[0]
            compare(row.title.length, 80); verify(row.title.startsWith("Line one <b>bold</b>")); verify(row.title.endsWith("…"))
            compare(row.body, "a b"); compare(row.progress, 100)
            ask({"action": "update", "id": "t", "progress": "soon", "title": ""})
            compare(centre.popups[0].progress, -1); compare(centre.popups[0].title, row.title)
            compare(Activity.progress(""), -1); compare(Activity.progress(0), 0); compare(Activity.progress(-3), -1)
            compare(Activity.id("build:web.1_a-b"), "build:web.1_a-b"); compare(Activity.id("x".repeat(65)), "")
            compare(ask({"action": "list"}).activities.map(item => item.id), ["t"])
        }

        function test_activity_restart_limit_and_late_result() {
            ask({"action": "start", "id": "sync", "title": "Sync", "pid": 500})
            ask({"action": "start", "id": "sync", "title": "Sync again", "progress": 1})
            // The same id is the same card, and the old owner is let go.
            compare(titles(), ["Sync again"]); compare(centre.activities.length, 1)
            compare(centre.watched, ["watch:sync:500", "release:sync"])
            centre.activityLimit = 2
            verify(ask({"action": "start", "title": "Second"}).ok)
            compare(ask({"action": "start", "title": "Third"}).error, "too many activities are running")
            verify(ask({"action": "start", "id": "sync", "title": "Sync once more"}).ok)
            verify(ask({"action": "finish", "id": "sync"}).ok)
            verify(ask({"action": "start", "title": "Third"}).ok)
            centre.dismissAll()
            // Work begun before a reload still reports, if its result names it.
            verify(ask({"action": "finish", "id": "old", "title": "Old build", "failed": true}).ok)
            compare(centre.popups[0].title, "Old build"); compare(centre.popups[0].body, "Failed")
        }

        function test_activity_under_do_not_disturb() {
            centre.paused = true
            ask({"action": "start", "id": "quiet", "title": "Quiet build"})
            // Progress is not worth an interruption, and is not something waiting.
            compare(titles(), []); compare(centre.waitingCount, 0)
            compare(centre.activities.length, 1)
            ask({"action": "finish", "id": "quiet"})
            compare(titles(), []); compare(centre.waitingCount, 1)
            centre.paused = false
            compare(titles(), ["Quiet build"]); compare(centre.popups[0].body, "Finished")
            ask({"action": "start", "id": "loud", "title": "Loud build"})
            compare(titles(), ["Loud build", "Quiet build"])
            centre.paused = true
            compare(titles(), [])
            centre.paused = false
            compare(titles(), ["Loud build", "Quiet build"])
        }

        property var cardRow: ({"key": "n1", "appName": "Mail", "title": "Subject", "body": "Body", "icon": "",
            "urgency": "critical", "transient": false, "progress": 40, "activation": "default",
            "actions": [{"identifier": "later", "text": "Later"}], "live": true})
        function test_card_reports_intent() {
            card.events = []
            compare(findChild(card, "notificationCardTitle").text, "Subject")
            verify(findChild(card, "notificationCardProgress").visible)
            compare(card.border.color, theme.critical)
            mouseClick(card, 30, 30, Qt.LeftButton)
            mouseClick(card, 30, 30, Qt.MiddleButton)
            mouseClick(card, 30, 30, Qt.RightButton)
            const later = findChild(card, "notificationAction:later")
            // An action is a button at rest, not a line of text.
            verify(later.outlined)
            verify(later !== null)
            mouseClick(later)
            compare(card.events, ["activated", "activated", "dismissed", "action:later"])
            compare(findChild(card, "notificationCardGlyph").text, "󰂚")
            cardRow = Object.assign({}, cardRow, {"urgency": "normal", "glyph": Activity.glyph("failed"), "state": "failed"})
            // A failed activity says so with its own glyph, in the fault colour.
            compare(findChild(card, "notificationCardGlyph").text, "󰅖")
            compare(findChild(card, "notificationCardGlyph").color, theme.critical)
            cardRow = Object.assign({}, cardRow, {"urgency": "low", "progress": -1, "actions": []})
            verify(!findChild(card, "notificationCardProgress").visible)
            compare(card.border.color, theme.outline)
            tryVerify(() => findChild(card, "notificationAction:later") === null)
        }
    }
}
