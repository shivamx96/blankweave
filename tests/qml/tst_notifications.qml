import QtQuick
import QtTest
import "../../defaults/quickshell/Services"
import "../../defaults/quickshell/Modules"
import "../../defaults/quickshell/Components"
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

        Component { id: centreComponent; NotificationCenter { ticking: false } }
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
            cardRow = Object.assign({}, cardRow, {"urgency": "low", "progress": -1, "actions": []})
            verify(!findChild(card, "notificationCardProgress").visible)
            compare(card.border.color, theme.outline)
            tryVerify(() => findChild(card, "notificationAction:later") === null)
        }
    }
}
