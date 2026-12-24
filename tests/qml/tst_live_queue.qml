import QtQuick
import QtTest
import "../../defaults/quickshell/Services"

// One bottom-centre toast at a time, in a fixed order.
TestCase {
    name: "LiveQueue"

    Component { id: queueComponent; LiveQueue { } }
    // The shell's wiring in miniature: each toast shows what it has unless it waits.
    Component {
        id: wiredComponent
        QtObject {
            id: shell
            property bool warning: false
            property bool welcomeWanted: false
            property bool feedback: false
            readonly property bool welcomeVisible: welcomeWanted && !live.waits("welcome")
            readonly property bool feedbackVisible: feedback && !live.waits("osd")
            property LiveQueue live: LiveQueue {
                battery: shell.warning
                welcome: shell.welcomeVisible
                osd: shell.feedback
            }
        }
    }

    function test_order() {
        const queue = createTemporaryObject(queueComponent, this)
        compare(queue.order, ["battery", "welcome", "dictation", "osd"])
        for (const kind of queue.order) verify(!queue.waits(kind))
        queue.osd = true
        // Nothing waits on itself or on what is behind it.
        verify(!queue.waits("osd")); verify(!queue.waits("dictation")); verify(!queue.waits("battery"))
        queue.dictation = true
        verify(queue.waits("osd")); verify(!queue.waits("dictation")); verify(!queue.waits("welcome"))
        queue.welcome = true
        verify(queue.waits("dictation")); verify(!queue.waits("welcome"))
        queue.battery = true
        verify(queue.waits("welcome")); verify(queue.waits("dictation")); verify(queue.waits("osd"))
        verify(!queue.waits("battery"))
        queue.battery = false; queue.welcome = false; queue.dictation = false
        verify(!queue.waits("osd"))
        // An unknown source has no place in the order and never waits.
        verify(!queue.waits("other"))
    }

    function test_a_source_can_feed_its_own_visibility_back() {
        const shell = createTemporaryObject(wiredComponent, this)
        shell.welcomeWanted = true; shell.feedback = true
        verify(shell.welcomeVisible); verify(!shell.feedbackVisible)
        shell.warning = true
        verify(!shell.welcomeVisible)
        // The welcome card stopped showing, but the warning still outranks feedback.
        verify(!shell.feedbackVisible)
        shell.warning = false
        verify(shell.welcomeVisible); verify(!shell.feedbackVisible)
        shell.welcomeWanted = false
        verify(shell.feedbackVisible)
    }
}
