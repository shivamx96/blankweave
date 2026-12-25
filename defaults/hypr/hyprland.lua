local config_dir = os.getenv("HOME") .. "/.local/share/blankweave/hypr/"

require(config_dir .. "env")
require(config_dir .. "keybindings")
-- The legend is a convenience: a compositor without its hooks keeps every key.
pcall(require, config_dir .. "legend")
require(config_dir .. "windowrules")
require(config_dir .. "input")
require(config_dir .. "animations")
require(config_dir .. "system-bell")
require(config_dir .. "autostart")

-- Window border colours come from the active theme: theme-apply.sh renders
-- ~/.config/blankweave/theme.lua, which is absent until the first apply, so fall
-- back to the bundled default palette rather than refusing to start.
local theme_ok, theme = pcall(dofile, os.getenv("HOME") .. "/.config/blankweave/theme.lua")
if not theme_ok or type(theme) ~= "table" then
    theme = {
        active_border = { "rgba(3b82f6ff)", "rgba(67a6ffff)" },
        inactive_border = "rgba(33476aff)",
        cursor_theme = "Bibata-Modern-Ice",
    }
end

-- The cursor theme is a theme token too. These variables only seed the session;
-- theme-apply.sh switches a running compositor with `hyprctl setcursor`.
hl.env("HYPRCURSOR_THEME", theme.cursor_theme)
hl.env("XCURSOR_THEME", theme.cursor_theme)

hl.config({
    general = {
        gaps_in = 2,
        gaps_out = 4,
        border_size = theme.border_size or 2,
        col = {
            active_border = {
                colors = theme.active_border,
                angle = 45,
            },
            inactive_border = theme.inactive_border,
        },
        resize_on_border = true,
        extend_border_grab_area = 8,
        allow_tearing = false,
        layout = "dwindle",
    },
    dwindle = {
        preserve_split = true,
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        focus_on_activate = true,
        allow_session_lock_restore = true,
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
    },
    -- XWayland cannot scale itself, so on a scaled display Hyprland would
    -- otherwise stretch its 1x output into a blurry window and hand the
    -- application a shrunken screen (a 4K panel at 1.5 looks like 2560x1440
    -- to a Proton game). Leaving XWayland unscaled keeps those windows sharp
    -- and lets games pick the panel's native resolution. The one XWayland
    -- holdout that cannot read the compositor scale is Steam, whose interface
    -- scale is a client setting (Settings > Accessibility > UI scale).
    xwayland = {
        force_zero_scaling = true,
    },
    decoration = {
        rounding = theme.rounding or 10,
        shadow = {
            color = theme.shadow_color or "rgba(05080f55)",
            range = theme.shadow_range or 8,
            offset = theme.shadow_offset or { 0, 2 },
        },
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        blur = {
            enabled = true,
            size = 6,
            passes = 2,
            vibrancy = 0.1696,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- Settings owns this optional magnification preference.
local magnifier_path = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/blankweave/magnifier.lua"
local magnifier_file = io.open(magnifier_path, "r")
if magnifier_file then
    magnifier_file:close()
    dofile(magnifier_path)
end
