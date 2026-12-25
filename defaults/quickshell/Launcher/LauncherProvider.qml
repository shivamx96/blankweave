import QtQuick

// One source of launcher rows. A provider answers two questions and draws
// nothing: which rows match a query, and what activating one of them does.
//
// A row is a plain snapshot:
//   provider  this provider's id, filled in by the launcher
//   id        stable within the provider
//   title, subtitle
//   iconName  an icon-theme name, or
//   glyph     an icon-font glyph when there is no artwork
//   hint      the word shown beside the selected row ("Enter", "Copy", "Switch")
//   score     order within the provider, lower first
//   mono      draw the title as data in the monospace face
//   guarded   needs a second Enter on the armed row
// plus whatever the provider needs to act on it later.
QtObject {
    // Names the provider in rows and tests.
    property string providerId: ""
    // Whether the provider lists rows before anything is typed.
    property bool listsWhenEmpty: false

    // Called once each time a view that includes this provider opens.
    function refresh() { }

    // Called when the launcher closes; drop anything that could go stale.
    function reset() { }

    // `query` is already normalised and may be empty.
    function results(query) { return [] }

    // What activating `row` does, as data the launcher carries out:
    //   setting  a Settings target to open
    //   command  an argument vector to run detached once the launcher closed
    //   run      a function to call once the launcher closed
    function action(row) { return ({}) }
}
