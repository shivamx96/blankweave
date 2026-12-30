#!/usr/bin/env bash
# The frame style: its rules, then the real bar offscreen against a stand-in
# for the compositor's sockets. Nothing here reaches the running desktop. Layer
# placement and pointer behaviour need a compositor and are not covered.
set -euo pipefail
repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
pids=()
cleanup() {
    [[ ${#pids[@]} -eq 0 ]] || kill "${pids[@]}" 2> /dev/null || true
    rm -rf -- "$scratch"
}
trap cleanup EXIT

QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    /usr/lib/qt6/bin/qmltestrunner -input "$repository/tests/qml/tst_frame.qml" -o -,txt < /dev/null
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    /usr/lib/qt6/bin/qmltestrunner -input "$repository/tests/qml/tst_contexts.qml" -o -,txt < /dev/null

export HOME=$scratch/home XDG_CONFIG_HOME=$scratch/home/.config XDG_DATA_HOME=$scratch/home/.local/share
export XDG_STATE_HOME=$scratch/state XDG_CACHE_HOME=$scratch/cache XDG_RUNTIME_DIR=$scratch/run
export HYPRLAND_INSTANCE_SIGNATURE=fixture
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=$scratch/none DBUS_SESSION_BUS_ADDRESS=unix:path=$scratch/none
unset WAYLAND_DISPLAY DISPLAY
managed=$XDG_DATA_HOME/blankweave
shell=$managed/quickshell
sockets=$XDG_RUNTIME_DIR/hypr/fixture
mkdir -p "$managed/themes" "$XDG_CONFIG_HOME/blankweave" "$sockets" "$scratch/stubs"
chmod 700 "$XDG_RUNTIME_DIR"
cp -R "$repository/defaults/quickshell" "$shell"
cp -R "$repository/defaults/themes/"{obsidian,design-defaults.json} "$managed/themes/"
cp "$repository/tests/quickshell/frame.qml" "$shell/shell.qml"
printf '{"bar":{"style":"frame"}}\n' > "$XDG_CONFIG_HOME/blankweave/shell.json"
# There is no layer shell offscreen: the bar becomes an ordinary window.
python3 - "$shell/Bar" <<'PY'
from pathlib import Path
import re
import sys
directory = Path(sys.argv[1])
bar = directory / 'Bar.qml'
text = bar.read_text()
text, panels = re.subn(r'\nPanelWindow \{', '\nTestPanel {', text)
text, anchors = re.subn(r'\n    anchors \{.*?\n    \}', '', text, count=1, flags=re.S)
text, layers = re.subn(r'\n    WlrLayershell\.\w+:.*', '', text)
assert (panels, anchors, layers) == (1, 1, 2)
bar.write_text(text)
(directory / 'TestPanel.qml').write_text(
    'import Quickshell\nFloatingWindow { implicitWidth: 1600; property int exclusiveZone: 0 }\n')
PY
# The active-window query goes to the same stand-in.
printf '#!/bin/sh\nexec jq -c .activewindow "%s"\n' "$scratch/state.json" > "$scratch/stubs/hyprctl"
chmod +x "$scratch/stubs/hyprctl"
# compositor <active workspace>: two tiled windows and a floating one on 1, one on 3.
compositor() {
    python3 - "$1" > "$scratch/next.json" <<'PY'
import json
import sys
active = int(sys.argv[1])


def client(address, workspace, x, y, width, height, floating=False, pinned=False):
    return {'address': address, 'mapped': True, 'hidden': False, 'at': [x, y], 'size': [width, height],
            'workspace': {'id': workspace, 'name': str(workspace)}, 'floating': floating, 'monitor': 0,
            # One window names a project; the others are nothing known.
            'class': 'dev.zed.Zed' if address == '0xa1' else 'fixture',
            'title': 'chaturanga' if address == '0xa1' else address, 'initialClass': 'fixture', 'initialTitle': '', 'pid': 1,
            'xwayland': False, 'pinned': pinned, 'fullscreen': 0, 'focusHistoryID': 0}


def workspace(number, windows):
    return {'id': number, 'name': str(number), 'monitor': 'TEST-1', 'monitorID': 0, 'windows': windows,
            'hasfullscreen': False, 'lastwindow': '0x0', 'lastwindowtitle': '', 'ispersistent': False}


clients = [client('0xa1', 1, 4, 38, 950, 858), client('0xa2', 1, 962, 38, 634, 858),
           client('0xa3', 1, 500, 300, 300, 200, True),
           # Wider than the screen, as in a scrolling layout.
           client('0xb1', 3, -800, 38, 3200, 858),
           # A pinned overlay is on whichever workspace shows.
           client('0xc1', active, 1500, 400, 72, 120, True, True)]
print(json.dumps({
    'monitors': [{'id': 0, 'name': 'TEST-1', 'description': 'Fixture', 'make': '', 'model': '', 'serial': '',
                  'width': 1600, 'height': 900, 'refreshRate': 60, 'x': 0, 'y': 0, 'scale': 1, 'transform': 0,
                  'activeWorkspace': {'id': active, 'name': str(active)}, 'specialWorkspace': {'id': 0, 'name': ''},
                  'reserved': [0, 34, 0, 0], 'focused': True, 'dpmsStatus': True, 'vrr': False}],
    'workspaces': [workspace(1, 3), workspace(3, 1)] + ([workspace(2, 1)] if active == 2 else []),
    'clients': clients, 'activewindow': clients[0], 'status': {'configProvider': 'lua'}}))
PY
    mv "$scratch/next.json" "$scratch/state.json"
}
compositor 1
printf '%s\n' '{"screens":[{"name":"TEST-1","x":0,"y":0,"width":1600,"height":900,"logicalDpi":96,"logicalBaseDpi":96,"dpr":1}]}' > "$scratch/screens.json"
mkfifo "$scratch/events"
python3 "$repository/tests/fixtures/hyprland-ipc.py" "$sockets" "$scratch/state.json" "$scratch/requests" < "$scratch/events" &
pids+=("$!")
exec 9> "$scratch/events"
for _ in $(seq 1 50); do [[ -S $sockets/.socket.sock && -S $sockets/.socket2.sock ]] && break; sleep 0.1; done
PATH=$scratch/stubs:$PATH QT_QPA_PLATFORM=offscreen:configfile=$scratch/screens.json QT_QUICK_BACKEND=software \
    timeout 60 qs -n -p "$shell" > "$scratch/shell.log" 2>&1 9>&- &
pids+=("$!")
ipc() { qs ipc -n -p "$shell" call blankweave "$@" 9>&-; }
expect() {
    local filter=$1 what=$2 state=''
    for _ in $(seq 1 60); do
        state=$(ipc dump 2> /dev/null || true)
        if [[ -n $state ]] && jq -e "$filter" <<< "$state" > /dev/null 2>&1; then return 0; fi
        sleep 0.1
    done
    printf 'Frame: %s\n%s\n' "$what" "$state" >&2
    cat "$scratch/shell.log" >&2
    return 1
}

quiet='.live == "" and .pill == 0 and .controls == 0'
expect ".framed and .height == 34 and .zone == 34 and .windows == 3 and .margin == \"canvas\" and $quiet" 'at rest'
expect '.leftEnd < 400 and .rightEnd == .width' 'the groups do not leave the middle clear'

# Work in progress, then things that matter more, one at a time.
ipc activity '{"action":"start","id":"build","title":"Build","progress":62}' > /dev/null
expect '.live == "Build" and .level == "accent" and .pill == 1 and .controls == 0 and .cards == 0' 'an activity is not shown'
ipc poll MemoryWidget:statusPoller '{"text":"95","usage":95,"tooltip":"Memory: 95%"}'
expect '.live == "Memory 95%" and .level == "critical"' 'a fault does not outrank an activity'
ipc mic recording
expect '.live == "Recording" and .level == "critical"' 'a live microphone is not shown first'
ipc mic idle
expect '.live == "Memory 95%"' 'the fault did not come back'
ipc stale MemoryWidget:statusPoller true
expect '.live == "Build"' 'a stale reading still counts as a fault'
ipc stale MemoryWidget:statusPoller false
ipc poll MemoryWidget:statusPoller '{"text":"20","usage":20,"tooltip":"Memory: 20%"}'
expect '.live == "Build"' 'a cleared fault stayed'

# A panel key shows the controls it belongs to, and news does not move them.
ipc panel audio
expect '.panel == "audio" and .controls == 1' 'a panel did not open against the controls'
before=$(ipc dump | jq .controlsX)
ipc mic recording
sleep 0.3
expect ".live == \"Build\" and .controlsX == $before" 'the controls moved while they were in use'
ipc mic idle
ipc panel audio
expect '.panel == "" and .controls == 0' 'the controls stayed after the panel closed'
# The slot opens the panel of what it names.
ipc click
expect '.panel == "notifications" and .controls == 1' 'the slot did not open its panel'
ipc panel notifications
expect '.panel == "" and .controls == 0' 'the panel did not close'
ipc activity '{"action":"finish","id":"build"}' > /dev/null
expect "$quiet and .cards == 1" 'the result was not shown or the slot did not empty'

# Names: suggested from the project, then typed, saved, and cleared again.
expect '.name == "chaturanga" and .nameKind == "suggested" and .overview == 0' 'no name was suggested'
ipc panel contexts
expect '.panel == "contexts" and .overview == 2 and .controls == 0' 'the overview did not open on its own'
ipc rename 1 'Chess'
expect '.name == "Chess" and .nameKind == "own"' 'a typed name did not win'
ipc panel contexts
expect '.panel == "" and .overview == 0' 'the overview did not close'
for _ in $(seq 1 30); do jq -e '.workspaceNames["1"] == "Chess"' "$XDG_CONFIG_HOME/blankweave/shell.json" > /dev/null && break; sleep 0.1; done
jq -e '.workspaceNames == {"1": "Chess"} and .bar.style == "frame"' "$XDG_CONFIG_HOME/blankweave/shell.json" > /dev/null || { echo 'Frame: the name was not saved' >&2; exit 1; }
ipc rename 1 ''
expect '.name == "chaturanga" and .nameKind == "suggested"' 'clearing did not bring the suggestion back'
# Read the actual labels and their screen positions, including empty slots.
ordered='.numbers == ["1","2","3","4","5"]'
expect "$ordered and .highlighted == [\"1\"]" 'the workspace numbers are out of order'
expect '.mapX == 14 and .mapWidth == 25 and .mapX + .mapWidth < .positions[0]' 'the miniature is not in its slot before the numbers'
ipc tap 20 17
expect '.panel == "contexts" and .overview == 2' 'clicking the miniature did not open the overview'
ipc panel contexts
expect '.panel == ""' 'the overview stayed after clicking the miniature'
stable="$ordered and .positions == $(ipc dump | jq -c .positions)"
# Resting on the name opens the same overview without the keyboard.
ipc point 60 10
expect '.peek and .overview == 2 and .panel == ""' 'pointing at the name did not open the overview'
expect "$stable" 'hovering moved the workspace numbers'
ipc point 500 5000

# Switching between two occupied workspaces moves only the highlight.
compositor 3
echo 'workspacev2>>3,3' >&9
expect "$stable and .highlighted == [\"3\"] and .windows == 1" 'selecting workspace 3 moved the numbers'
ipc tap "$(ipc dump | jq '(.positions[2] + 3) | floor')" 10
expect '.panel == "contexts" and .overview == 2' 'clicking the highlighted number did not open the overview'
ipc panel contexts
ipc point 500 5000
# An empty workspace shows the wallpaper, so the margin turns to glass.
compositor 2
echo 'workspacev2>>2,2' >&9
expect '.occupied == false and .windows == 0 and .margin == "glass"' 'an empty workspace kept the canvas'
expect "$stable and .highlighted == [\"2\"]" 'selecting empty workspace 2 moved the numbers'
compositor 1
echo 'workspacev2>>1,1' >&9
expect '.occupied and .windows == 3 and .margin == "canvas"' 'the working view did not come back'
expect "$stable and .highlighted == [\"1\"]" 'workspace 1 did not light up in place'

# Auto-hide reserves nothing, and the islands return whole.
ipc point 500 5000
ipc visibility auto-hide
expect '.zone == 0 and (.shown | not)' 'auto-hide still reserves the margin'
# A pointer resting on the edge holds the bar out, also once a widget has slid
# under it; the bar must not conceal and return while nothing moves.
ipc point 1450 0
expect '.shown and .controls == 1' 'the edge did not reveal the bar'
for _ in $(seq 1 15); do
    sleep 0.1
    ipc dump | jq -e .shown > /dev/null || { echo 'Frame: the bar left a resting pointer' >&2; exit 1; }
done
# Leaving cannot be checked: a test pointer has no leave event.
ipc point 500 5000
ipc visibility always
ipc style islands
expect '(.framed | not) and .height == 48 and .zone == 48 and .controls == -1' 'the islands did not return'
ipc style frame
expect ".framed and $quiet" 'the frame did not return'
if grep -E 'TypeError|ReferenceError|Binding loop|Failed to load|is not a function' "$scratch/shell.log" >&2; then
    echo 'Frame: the shell logged a problem' >&2
    exit 1
fi
# Reading only: a frame at rest never dispatches or polls the window list.
if grep -q dispatch "$scratch/requests"; then echo 'Frame: an unasked dispatch' >&2; exit 1; fi
[[ $(grep -c 'j/clients' "$scratch/requests") -le 8 ]] || { echo 'Frame: the window list is polled' >&2; exit 1; }
echo 'Frame shell checks passed.'

python3 - "$repository" <<'PY'
from pathlib import Path
import re
import sys
root = Path(sys.argv[1])
shell = root / 'defaults/quickshell'
canvas = (shell / 'Bar/FrameCanvas.qml').read_text()
assert 'WlrLayershell.layer: WlrLayer.Bottom' in canvas and 'mask: Region { }' in canvas
assert 'ExclusionMode.Ignore' in canvas and 'WlrKeyboardFocus.None' in canvas
assert 'WlrLayershell.layer: WlrLayer.Overlay' in (shell / 'Bar/Bar.qml').read_text(), 'the bar must not switch layers'
entry = (shell / 'shell.qml').read_text()
assert 'model: root.framed ? Quickshell.screens : []' in entry
assert entry.count('WindowMap {') == 1 and 'WindowMap { enabled: root.preferences.ready }' in entry
assert 'property string style: "islands"' in (shell / 'Services/ShellPreferences.qml').read_text()
# Everything the bar flags as needing attention has words for the live slot.
for path in (shell / 'Modules').glob('*Widget.qml'):
    text = path.read_text()
    if re.search(r'^    attention:', text, re.M):
        assert re.search(r'^    live:', text, re.M), path.name
kinds = set(re.findall(r'id: "(\w+)", level', (shell / 'Services/FrameModel.js').read_text()))
used = {kind for path in (shell / 'Modules').glob('*Widget.qml')
        for kind in re.findall(r'"kind": "(\w+)", "text"', path.read_text())}
assert used == kinds, (used, kinds)
print('Frame integration checks passed.')
PY
