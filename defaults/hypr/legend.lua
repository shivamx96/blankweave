-- Holding Super by itself shows the shortcut legend, and it leaves on the next
-- key event. A long-press binding fires only when nothing else was pressed in
-- between: a chord or a Super+drag cancels it in the compositor, so neither
-- ever raises the legend. Long press does not consume the key, so applications
-- still receive Super.
--
-- The compositor never runs the release binding of a modifier after a chord or
-- a drag, so hiding cannot be a binding. The key listener below is what hides:
-- it runs on every key event, reads nothing about the key, and does nothing
-- unless the legend is waiting or showing.
--
-- The shell is told what happened, not what to do: "hold" and "release". The
-- obvious "show" cannot be an argument, because `qs ipc call` takes a trailing
-- "show" for its own subcommand and never makes the call.
local command = 'qs ipc -n -p "$HOME/.local/share/blankweave/quickshell" call blankweave legend '

-- Long press uses the keyboard repeat delay, which Settings can shorten to a
-- tenth of a second. The legend never appears sooner than this.
local floor = 600

local waiting, shown, reveal = false, false, nil

local function tell(action)
    hl.dispatch(hl.dsp.exec_cmd(command .. action))
end

local function show()
    reveal = nil
    if not waiting then return end
    waiting, shown = false, true
    tell("hold")
end

local function settle()
    -- A one-shot timer is spent once it fires, so each wait gets a new one.
    if reveal then
        reveal:set_enabled(false)
        reveal = nil
    end
    waiting = false
    if shown then
        shown = false
        tell("release")
    end
end

local function held()
    if waiting or shown then return end
    waiting = true
    local delay = tonumber(hl.get_config("input.repeat_delay")) or floor
    if delay >= floor then
        show()
    else
        reveal = hl.timer(show, { timeout = floor - delay, type = "oneshot" })
    end
end

local function interrupt()
    if waiting or shown then settle() end
end
hl.on("input.keyboard.key", interrupt)

-- A drag begun while the legend is up is not a key event, and the sheet would
-- cover the window being moved. These only watch the button: the gestures in
-- keybindings.lua still receive it.
for _, gesture in ipairs({ "SUPER + mouse:272", "SUPER + mouse:273", "SUPER + SHIFT + mouse:272" }) do
    hl.bind(gesture, interrupt, { non_consuming = true, description = "blankweave:legend-drag" })
end

-- Fixed, like the pointer gestures: a bare modifier is not a keysym the
-- Settings editor can rebind.
hl.bind("Super_L", held, { long_press = true, description = "blankweave:legend" })
hl.bind("Super_R", held, { long_press = true, description = "blankweave:legend-right" })
