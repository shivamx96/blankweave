#!/usr/bin/env bash
# The shortcut legend: the compositor-side timing against stubs, the shell's
# model and sheet offscreen, and the wiring between them. Nothing here talks
# to a compositor or presses a key.
set -euo pipefail
repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

cat > "$scratch/legend-test.lua" <<'LUA'
local sent, timers, binds, listener = {}, {}, {}, nil
local delay = 600
hl = {
    dsp = { exec_cmd = function(command) return command end },
    dispatch = function(command) sent[#sent + 1] = command end,
    get_config = function(name)
        assert(name == "input.repeat_delay", name)
        return delay
    end,
    on = function(name, callback)
        assert(name == "input.keyboard.key", name)
        assert(listener == nil, "one key listener")
        listener = callback
    end,
    bind = function(keys, action, options)
        assert(type(action) == "function")
        if keys:find("mouse:", 1, true) then
            assert(options.non_consuming == true, "the drag gestures must still receive the button")
            assert(not options.long_press)
        else
            assert(options.long_press == true, "the legend is a long press")
        end
        assert(not options.locked and not options.repeating and not options.release and not options.mouse)
        assert(binds[keys] == nil)
        binds[keys] = { action = action, description = options.description }
    end,
    timer = function(callback, options)
        assert(options.type == "oneshot")
        local timer = { callback = callback, timeout = options.timeout, enabled = true }
        function timer:set_enabled(value) self.enabled = value end
        timers[#timers + 1] = timer
        return timer
    end,
}
dofile(arg[1])

local prefix = 'qs ipc -n -p "$HOME/.local/share/blankweave/quickshell" call blankweave legend '
local function expect(list, what)
    local seen = {}
    for _, command in ipairs(sent) do
        assert(command:sub(1, #prefix) == prefix, command)
        seen[#seen + 1] = command:sub(#prefix + 1)
    end
    assert(table.concat(seen, ",") == list, what .. ": " .. table.concat(seen, ",") .. " ~= " .. list)
end
-- A one-shot timer runs once, and only while enabled.
local function elapse()
    local timer = timers[#timers]
    if timer.enabled then
        timer.enabled = false
        timer.callback()
    end
end
local function reset() sent = {} end

assert(listener, "a key listener hides the legend")
assert(binds["Super_L"].description == "blankweave:legend")
assert(binds["Super_R"].description == "blankweave:legend-right")
local hold, hold_right, key = binds["Super_L"].action, binds["Super_R"].action, listener

-- Typing never reaches the shell.
key(); key()
expect("", "idle keys")

-- Super held alone at the default repeat delay shows at once; the next key event hides.
hold()
expect("hold", "hold")
assert(#timers == 0, "no timer at or above the floor")
hold(); hold_right()
expect("hold", "a second long press while showing")
key()
expect("hold,release", "next key event")
key()
expect("hold,release", "hidden once")
reset()

-- So does the start of a drag; a button with no legend up says nothing.
for _, gesture in ipairs({ "SUPER + mouse:272", "SUPER + mouse:273", "SUPER + SHIFT + mouse:272" }) do
    binds[gesture].action()
    expect("", "idle " .. gesture)
    hold()
    binds[gesture].action()
    expect("hold,release", gesture)
    reset()
end

-- A longer repeat delay is simply a longer hold.
delay = 2000
hold()
expect("hold", "long repeat delay")
key()
reset()

-- A short repeat delay waits out the rest of the floor.
delay = 150
hold_right()
expect("", "short repeat delay waits")
assert(#timers == 1 and timers[1].timeout == 450, "the wait tops the delay up to the floor")
hold()
assert(#timers == 1, "one wait at a time")
elapse()
expect("hold", "revealed after the wait")
key()
expect("hold,release", "hidden after a delayed reveal")
reset()

-- A key during the wait cancels it: nothing is shown and nothing is hidden.
hold()
assert(#timers == 2)
key()
assert(timers[2].enabled == false, "the wait is cancelled")
elapse()
expect("", "a chord during the wait")

-- And the next hold starts clean.
hold()
elapse()
expect("hold", "hold after a cancelled wait")
key()
expect("hold,release", "hide after a cancelled wait")

-- An unreadable delay falls back to the floor.
reset()
hl.get_config = function() return nil end
hold()
expect("hold", "unknown repeat delay")
print("Legend compositor logic passed.")
LUA
lua "$scratch/legend-test.lua" "$repository/defaults/hypr/legend.lua"

# This test reads the real catalog, which Qt only allows on request, so it
# lives outside tests/qml, where other scripts run every file without that.
QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    /usr/lib/qt6/bin/qmltestrunner -input "$repository/tests/legend/tst_legend.qml" -o -,txt < /dev/null

# The real service in an isolated shell: the deployed catalog path, a stub
# hyprctl for the live bindings, and the IPC method the compositor calls.
export HOME=$scratch/home XDG_CONFIG_HOME=$scratch/home/.config XDG_DATA_HOME=$scratch/home/.local/share
export XDG_RUNTIME_DIR=$scratch/runtime XDG_STATE_HOME=$scratch/state
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
shell=$XDG_DATA_HOME/blankweave/quickshell
mkdir -p "$shell/Services" "$XDG_DATA_HOME/blankweave/shell" "$XDG_RUNTIME_DIR" "$scratch/stubs"
chmod 700 "$XDG_RUNTIME_DIR"
cp "$repository/defaults/quickshell/Services/"{LegendService.qml,LegendState.qml,LegendModel.js} "$shell/Services/"
cp "$repository/tests/quickshell/legend.qml" "$shell/shell.qml"
cp "$repository/defaults/shell/shortcut-catalog.json" "$XDG_DATA_HOME/blankweave/shell/"
# The bindings as the compositor reports them, with the terminal moved.
binds() {
    python3 - "$repository/defaults/shell/shortcut-catalog.json" "$@" <<'BINDS'
import json
import sys
masks = {'SUPER': 64, 'CTRL': 4, 'ALT': 8, 'SHIFT': 1}
moved = dict(pair.split('=', 1) for pair in sys.argv[2:])
rows = []
for entry in json.load(open(sys.argv[1])):
    parts = [part.strip() for part in moved.get(entry['id'], entry['default']).split('+')]
    rows.append({'description': 'blankweave:' + entry['id'], 'key': parts[-1], 'keycode': 0, 'submap': '',
                 'modmask': sum(masks[part] for part in parts[:-1])})
print(json.dumps(rows))
BINDS
}
binds 'terminal=SUPER + CTRL + F8' > "$scratch/binds.json"
cat > "$scratch/stubs/hyprctl" <<STUB
#!/bin/sh
[ "\$1 \$2" = "-j binds" ] || exit 1
cat "$scratch/binds.json"
STUB
chmod +x "$scratch/stubs/hyprctl"
ipc() { qs ipc -n -p "$shell" call blankweave "$@"; }
PATH=$scratch/stubs:$PATH timeout 60 qs -n -p "$shell" > "$scratch/shell.log" 2>&1 &
shell_pid=$!
trap 'kill "$shell_pid" 2> /dev/null || true; rm -rf -- "$scratch"' EXIT
# The dump as one compact line once it matches, or a failure with the last one.
expect() {
    local filter=$1 what=$2 state=''
    for _ in $(seq 1 100); do
        state=$(ipc dump 2> /dev/null || true)
        if [[ -n $state ]] && jq -e "$filter" <<< "$state" > /dev/null 2>&1; then return 0; fi
        sleep 0.1
    done
    printf 'Legend shell: %s\n%s\n' "$what" "$state" >&2
    cat "$scratch/shell.log" >&2
    return 1
}
expect '.rows > 30 and .open == false and .terminal == "Ctrl + F8" and .focus == "← ↑ ↓ →"' 'the catalog and live bindings did not load'
ipc legend hold
expect '.open == true and .screen == "TEST-1"' 'hold did not open the legend'
ipc legend release
expect '.open == false' 'release did not close the legend'
# A binding changed while the shell runs is picked up by the next show.
binds 'terminal=SUPER + CTRL + F8' 'browser=CTRL + ALT + B' 'focus-left=SUPER + H' > "$scratch/binds.json"
ipc legend hold
expect '.open == true and .browser == "" and .focus == "H" and .terminal == "Ctrl + F8"' 'a changed binding was not picked up'
ipc legend nonsense
expect '.open == true' 'an unknown action changed the legend'
# `qs ipc call` takes a trailing "show" for its own subcommand and makes no
# call, which is why the actions are hold and release. If this starts
# failing, the CLI changed and the comment in legend.lua is out of date.
ipc legend release
expect '.open == false' 'release did not close the legend'
[[ $(ipc legend show) == *'function legend'* ]] || { echo 'Legend shell: "show" now reaches the shell as an argument' >&2; exit 1; }
ipc legend hold
expect '.open == true' 'hold did not open the legend'
# The preference closes it and keeps it closed.
ipc allow false
expect '.open == false' 'turning the preference off did not close the legend'
ipc legend hold
sleep 0.3
expect '.open == false' 'the legend opened with the preference off'
ipc allow true
ipc legend hold
expect '.open == true' 'the legend did not open again'
if grep -E 'ERROR|TypeError|ReferenceError|is not a function|Unable to assign' "$scratch/shell.log" >&2; then
    echo 'Legend shell: the shell logged a problem' >&2
    exit 1
fi
echo 'Legend shell checks passed.'

python3 - "$repository" <<'PY'
from pathlib import Path
import json
import re
import sys
root = Path(sys.argv[1])
hypr = root / 'defaults/hypr'
entry = (hypr / 'hyprland.lua').read_text()
# A compositor without the legend's hooks must keep its keybindings.
assert 'pcall(require, config_dir .. "legend")' in entry
assert entry.index('"keybindings")') < entry.index('"legend")')
legend = (hypr / 'legend.lua').read_text()
assert legend.count('hl.bind(') == 3 and legend.count('long_press = true') == 2
# Hiding is the key listener's job: a modifier's release binding does not run after a chord.
assert 'release = true' not in legend and 'tell("show")' not in legend and 'hl.on("input.keyboard.key"' in legend
assert 'locked' not in legend
# The listener must not look at the key it was called for.
assert 'hl.on("input.keyboard.key", interrupt)' in legend
assert 'local function interrupt()\n    if waiting or shown then settle() end\nend' in legend
# Every pointer gesture the desktop binds also takes the legend down.
gestures = set(re.findall(r'"(SUPER[^"]*mouse:\d+)"', (hypr / 'keybindings.lua').read_text()))
assert gestures and gestures == set(re.findall(r'"(SUPER[^"]*mouse:\d+)"', legend))

shell = (root / 'defaults/quickshell/shell.qml').read_text()
assert 'function legend(action: string): void { root.legend.request(action) }' in shell
assert 'enabled: root.preferences.shortcutLegend' in shell
assert 'blocked: launcherSession.open || root.panels.open' in shell
assert shell.count('LegendService {') == 1
overlay = (root / 'defaults/quickshell/Modules/LegendOverlay.qml').read_text()
assert 'WlrKeyboardFocus.None' in overlay and 'mask: Region { }' in overlay
assert 'WlrLayershell.namespace: "blankweave-legend"' in overlay
rules = (hypr / 'windowrules.lua').read_text()
assert 'namespace = "^blankweave-legend$"' in rules
assert 'property bool shortcutLegend: true' in (root / 'defaults/quickshell/Services/ShellPreferences.qml').read_text()

# The legend's bindings are fixed, so they stay out of the editable catalog,
# and every action it folds or names must exist there.
catalog = {row['id'] for row in json.loads((root / 'defaults/shell/shortcut-catalog.json').read_text())}
assert 'legend' not in catalog and 'legend-right' not in catalog
model = (root / 'defaults/quickshell/Services/LegendModel.js').read_text()
for prefix in ('focus-', 'move-', 'resize-'):
    for side in ('left', 'right', 'up', 'down'):
        assert prefix + side in catalog
assert {'workspace-previous', 'workspace-next', 'workspace-1', 'workspace-10', 'move-workspace-1', 'move-workspace-10'} <= catalog
groups = {row['group'] for row in json.loads((root / 'defaults/shell/shortcut-catalog.json').read_text())}
for group in re.findall(r'"([^"]+)": "(?:Windows|Panels)"', model):
    assert group in groups, group
keys = (hypr / 'keybindings.lua').read_text()
for gesture in re.findall(r'\{ id: "(drag-[a-z-]+)"', model):
    assert 'blankweave:' + gesture + '"' in keys, gesture
print('Legend integration checks passed.')
PY
