-- Utility windows must not rearrange the tiled workspace. Limit sizes to
-- available logical monitor space, including small/fractionally scaled outputs.
local function utility(name, match, width, height)
    hl.window_rule({
        name = name, match = match, float = true, center = true,
        size = { "min(" .. width .. ", monitor_w*0.9)", "min(" .. height .. ", monitor_h*0.85)" },
    })
end
utility("float-pavucontrol", { class = "^(org\\.pulseaudio\\.pavucontrol|pavucontrol)$" }, 800, 600)
utility("float-blueman", { class = "^blueman-(manager|assistant|sendto)$" }, 800, 600)
utility("float-portal-gtk", { class = "^xdg-desktop-portal-gtk$" }, 960, 640)
utility("float-portal-hyprland", { class = "^xdg-desktop-portal-hyprland$" }, 960, 640)
utility("float-polkit", { class = "^([Pp]olkit-gnome-authentication-agent-1|org\\.gnome\\.PolicyKit1)$" }, 520, 320)
-- Quickshell's default app ID is org.quickshell. Other shell windows are excluded.
utility("float-blankweave-settings", { class = "^org\\.quickshell$", title = "^Blankweave Settings$" }, 1040, 760)

hl.window_rule({
    name = "picture-in-picture",
    match = {
        class = "^(zen|zen-browser|firefox|helium|helium-browser|chromium|google-chrome|brave-browser)$",
        title = "^(Picture-in-Picture|Picture in picture)$",
    },
    float = true, pin = true, no_initial_focus = true,
    -- Floating/pinned windows stay above the tiled layer; keep the video ratio.
    keep_aspect_ratio = true,
    size = { "monitor_w*0.25", "monitor_h*0.25" },
    move = { "monitor_w-window_w-24", "monitor_h-window_h-48" },
})

-- Glass: the shell's translucent surfaces are blurred by the compositor, which
-- is the only place that can see what lies behind them. The bar's surface spans
-- the whole edge while only its painted parts are visible, so ignore_alpha
-- restricts blur to pixels the shell actually draws; anything fainter, such as
-- a soft shadow, must stay below it or it is frosted too. blur_popups covers
-- the control panels and tooltips, which are xdg popups of the bar. The
-- launcher's full-screen scrim is above the threshold, so the desktop behind
-- an open launcher frosts as well.
hl.layer_rule({
    name = "glass-blankweave-bar",
    match = { namespace = "^blankweave-bar$" },
    blur = true,
    blur_popups = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-launcher",
    match = { namespace = "^blankweave-launcher$" },
    blur = true,
    ignore_alpha = 0.2,
})

-- The transient toasts are glass cards on surfaces sized to the card, where the
-- same threshold keeps their rounded corners crisp. The notification stack is
-- one surface holding several cards, and the threshold also leaves the gaps
-- between them clear.
hl.layer_rule({
    name = "glass-blankweave-notifications",
    match = { namespace = "^blankweave-notifications$" },
    blur = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-osd",
    match = { namespace = "^blankweave-osd$" },
    blur = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-low-battery",
    match = { namespace = "^blankweave-low-battery$" },
    blur = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-welcome",
    match = { namespace = "^blankweave-welcome$" },
    blur = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-legend",
    match = { namespace = "^blankweave-legend$" },
    blur = true,
    ignore_alpha = 0.2,
})

hl.layer_rule({
    name = "glass-blankweave-voxtype-transcript",
    match = { namespace = "^blankweave-voxtype-transcript$" },
    blur = true,
    ignore_alpha = 0.2,
})

-- Keep games rendering while another workspace is on screen. A game presents
-- through the compositor, so a window Hyprland is not drawing never gets its
-- buffers back, Present blocks, and the game's main thread stalls with it:
-- Cities: Skylines II loaded one prefab a minute from an off-screen
-- workspace. misc.render_unfocused_fps (default 15) bounds the cost.
hl.window_rule({
    name = "render-unfocused-steam-games",
    match = { class = "^steam_app_[0-9]+$" },
    render_unfocused = true,
})
