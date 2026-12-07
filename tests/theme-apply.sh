#!/usr/bin/env bash

set -euo pipefail

repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)

cleanup() {
    if [[ -n "$test_root" && -d "$test_root" ]]; then
        rm -rf -- "$test_root"
    fi
}
trap cleanup EXIT HUP INT TERM

expect_failure() {
    if "$@" 2> /dev/null; then
        printf 'Expected failure: %s\n' "$*" >&2
        exit 1
    fi
}

# Every desktop side effect goes through a logging stand-in so the test can
# never touch the developer's real session.
fake_bin=$test_root/fake-bin
mkdir -p "$fake_bin"
for command in gsettings dunstctl hyprctl awww systemctl; do
    ln -s "$repository/tests/fixtures/fake-log.sh" "$fake_bin/$command"
done
ln -s "$repository/tests/fixtures/fake-gdbus.sh" "$fake_bin/gdbus"

home=$test_root/home
data=$home/.local/share/blankweave
mkdir -p "$data" "$home/.config"
for directory in dunst ghostty hypr plymouth shell themes voxtype; do
    cp -R "$repository/defaults/$directory" "$data/"
done

export HOME=$home
export XDG_CONFIG_HOME=$home/.config
export FAKE_LOG=$test_root/side-effects.log
export PATH=$fake_bin:$PATH
export WAYLAND_DISPLAY=wayland-test
export HYPRLAND_INSTANCE_SIGNATURE=test
export XDG_RUNTIME_DIR=$test_root/runtime
# The root-owned parts are looked up, never written, here; point the lookups
# at an empty sandbox so the developer's machine never leaks into a result.
export BLANKWEAVE_ICONS_DIR=$test_root/icons
export BLANKWEAVE_PLYMOUTH_DIR=$test_root/plymouth
: > "$FAKE_LOG"
mkdir -p "$XDG_RUNTIME_DIR/voxtype"
printf 'idle\n' > "$XDG_RUNTIME_DIR/voxtype/state"

script=$data/shell/theme-apply.sh
state=$XDG_CONFIG_HOME/blankweave/theme.json
dunstrc=$data/dunst/dunstrc
ghostty=$data/ghostty/config
hyprlock=$data/hypr/hyprlock-theme.conf
hypr_theme=$XDG_CONFIG_HOME/blankweave/theme.lua
plymouth=$data/plymouth/blankweave/blankweave.script
voxtype=$data/voxtype/config.toml

# Theme changes must preserve both layered overrides and full user configs.
mkdir -p "$XDG_CONFIG_HOME/blankweave/overrides" "$XDG_CONFIG_HOME/dunst" "$XDG_CONFIG_HOME/ghostty"
printf 'font-size = 17\n' > "$XDG_CONFIG_HOME/blankweave/overrides/ghostty.conf"
printf '[global]\nwidth = 400\n' > "$XDG_CONFIG_HOME/blankweave/overrides/dunst.conf"
printf '# custom notification config\n' > "$XDG_CONFIG_HOME/dunst/dunstrc"
printf '# custom terminal config\n' > "$XDG_CONFIG_HOME/ghostty/config"

mkdir -p "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_CONFIG_HOME/gtk-4.0"
for version in gtk-3.0 gtk-4.0; do
    printf '[Settings]\ngtk-enable-event-sounds=false\ngtk-sound-theme-name=custom\ngtk-font-name=Custom 12\n' > "$XDG_CONFIG_HOME/$version/settings.ini"
done

assert_rendered() {
    if grep -Eq '^keybind = (home|end)=text:' "$ghostty"; then
        echo 'Ghostty must preserve standard Home/End sequences' >&2
        exit 1
    fi
    local file
    for version in gtk-3.0 gtk-4.0; do
        grep -Fxq 'gtk-enable-event-sounds=false' "$XDG_CONFIG_HOME/$version/settings.ini"
        grep -Fxq 'gtk-sound-theme-name=custom' "$XDG_CONFIG_HOME/$version/settings.ini"
        grep -Fxq 'gtk-font-name=Atkinson Hyperlegible Next 11' "$XDG_CONFIG_HOME/$version/settings.ini"
    done
    [[ -f "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf" && ! -L "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf" ]]
    grep -Fxq 'font_family = Atkinson Hyperlegible Next' "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf"
    for file in "$dunstrc" "$ghostty" "$hyprlock" "$hypr_theme" "$plymouth" "$voxtype"; do
        [[ -f $file ]]
        if grep -q '{{' "$file"; then
            printf 'Unrendered placeholder in %s\n' "$file" >&2
            exit 1
        fi
    done
}

# A fresh apply resolves the bundled default in dark mode and renders every
# consumer in its own colour notation.
"$script"
assert_rendered
[[ $(jq -r '.theme' "$state") == obsidian ]]
[[ $(jq -r '.mode' "$state") == dark ]]
[[ $(jq -r '.name' "$state") == Obsidian ]]
[[ $(jq -r '.colors.accent' "$state") == '#3b82f6' ]]
[[ $(jq -r '.wallpaper' "$state") == "$data/themes/obsidian/obsidian-dark.png" ]]
[[ -f $(jq -r '.wallpaper' "$state") ]]
# Notifications are glass: the translucent panel tint, rounded on every corner,
# placed on the bar islands' inset and the popups' gap.
grep -Fxq 'background = "#0b111cc7"' "$dunstrc"
for line in 'corners = all' 'offset = (8, 8)' 'gap_size = 8'; do
    grep -Fxq "$line" "$dunstrc"
done
grep -Fxq 'frame_color = "#4f75ad"' "$dunstrc"

# Notification interaction, placement, idle retention and critical DND bypass.
for line in 'monitor = 0' 'follow = keyboard' 'idle_threshold = 120s' \
    'mouse_left_click = do_action, close_current' \
    'mouse_middle_click = do_action, close_current' \
    'mouse_right_click = close_current'; do
    grep -Fxq "$line" "$dunstrc"
done
expect_failure grep -Eq '^mouse_.*=.*context' "$dunstrc"
awk '
    /^\[/ { critical = ($0 == "[urgency_critical]") }
    /^override_pause_level =/ {
        if (!critical || $0 != "override_pause_level = 100") exit 1
        found++
    }
    END { if (found != 1) exit 1 }
' "$dunstrc"

grep -Fq "foreground='#8798ae'" "$dunstrc"
grep -Fxq 'theme = light:Catppuccin Latte,dark:Catppuccin Mocha' "$ghostty"
grep -Fxq 'config-file = ?~/.config/blankweave/overrides/ghostty.conf' "$ghostty"
grep -Fxq "\$accent = rgba(3b82f6ff)" "$hyprlock"
grep -Fxq "\$input_border = rgba(33476aff) rgba(3b82f6ff) rgba(67a6ffff) 90deg" "$hyprlock"
grep -Fxq "\$placeholder = <span foreground=\"##8798ae\">Password</span>" "$hyprlock"
grep -Eq "^\\\$background_contrast = 0\\.98$" "$hyprlock"
grep -Fq 'active_border = { "rgba(3b82f6ff)", "rgba(67a6ffff)" },' "$hypr_theme"
grep -Fq 'inactive_border = "rgba(33476aff)",' "$hypr_theme"
grep -Fq 'cursor_theme = "Bibata-Modern-Ice",' "$hypr_theme"
grep -Fxq 'Window.SetBackgroundTopColor(0.02, 0.031, 0.059);' "$plymouth"
grep -Fxq 'background = "#111a2a"' "$voxtype"
grep -Fxq 'border = "#4f75ad"' "$voxtype"
grep -Fxq 'color = "#67a6ff"' "$voxtype"
grep -Fxq 'Window.SetBackgroundBottomColor(0.02, 0.031, 0.059);' "$plymouth"
grep -Fxq 'global.password_bullet_image = Image.Text("*", 0.404, 0.651, 1);' "$plymouth"
grep -Fxq 'Plymouth.SetDisplayNormalFunction(display_normal_callback);' "$plymouth"
grep -Fxq 'Plymouth.SetDisplayPasswordFunction(display_password_callback);' "$plymouth"
grep -Fxq 'Plymouth.SetDisplayMessageFunction(display_message_callback);' "$plymouth"
grep -Fxq '    mode = Plymouth.GetMode();' "$plymouth"
grep -Fxq '    if (mode == "boot" || mode == "resume") {' "$plymouth"
cmp -s "$data/plymouth/blankweave/logo.png" "$data/themes/obsidian/plymouth/logo.png"
grep -Fxq 'gtk-application-prefer-dark-theme=1' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
grep -Fxq 'gtk-icon-theme-name=Papirus-Dark' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
grep -Fxq 'gtk-cursor-theme-name=Bibata-Modern-Ice' "$XDG_CONFIG_HOME/gtk-4.0/settings.ini"
grep -Fxq 'gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark' "$FAKE_LOG"
grep -Fxq 'gsettings set org.gnome.desktop.interface cursor-theme Bibata-Modern-Ice' "$FAKE_LOG"
grep -Fxq 'hyprctl setcursor Bibata-Modern-Ice 24' "$FAKE_LOG"
grep -Fxq 'gtk-application-prefer-dark-theme=1' "$XDG_CONFIG_HOME/gtk-4.0/settings.ini"
grep -Fxq 'gsettings set org.gnome.desktop.interface color-scheme prefer-dark' "$FAKE_LOG"
grep -Fq "awww img $data/themes/obsidian/obsidian-dark.png" "$FAKE_LOG"
grep -Fxq 'hyprctl reload' "$FAKE_LOG"
grep -Fxq 'dunstctl reload' "$FAKE_LOG"
grep -Fq 'gdbus call --session --dest com.mitchellh.ghostty --object-path /com/mitchellh/ghostty --method org.gtk.Actions.Activate reload-config [] {}' "$FAKE_LOG"
grep -Fxq 'systemctl --user restart voxtype.service' "$FAKE_LOG"
[[ $(< "$home/.cache/blankweave-wallpaper") == "$data/themes/obsidian/obsidian-dark.png" ]]

# A colour change must not discard an in-flight local recording. The new
# palette is rendered now and picked up after VoxType next restarts.
printf 'recording\n' > "$XDG_RUNTIME_DIR/voxtype/state"
: > "$FAKE_LOG"
"$script" mode dark
if grep -Fq 'systemctl --user restart voxtype.service' "$FAKE_LOG"; then
    printf 'Theme apply restarted an active VoxType recording.\n' >&2
    exit 1
fi
printf 'idle\n' > "$XDG_RUNTIME_DIR/voxtype/state"

# The rendered configs are complete files, not just colour lines.
grep -Fxq 'font = Atkinson Hyperlegible Next 11' "$dunstrc"
grep -Fxq 'font-family = JetBrains Mono Nerd Font' "$ghostty"

# Toggling keeps the theme and flips only the mode, everywhere at once.
: > "$FAKE_LOG"
"$script" toggle
assert_rendered
[[ $(jq -r '.theme' "$state") == obsidian ]]
[[ $(jq -r '.mode' "$state") == light ]]
[[ $(jq -r '.label' "$state") == Porcelain ]]
grep -Fxq 'background = "#f8fbffd1"' "$dunstrc"
grep -Fxq 'background = "#f7fbff"' "$voxtype"
grep -Fxq 'color = "#1d4ed8"' "$voxtype"
grep -Fxq "\$accent = rgba(1d4ed8ff)" "$hyprlock"
grep -Fq 'active_border = { "rgba(2563ebff)", "rgba(1d4ed8ff)" },' "$hypr_theme"
grep -Fq 'cursor_theme = "Bibata-Modern-Classic",' "$hypr_theme"
grep -Fxq 'gtk-application-prefer-dark-theme=0' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
grep -Fxq 'gtk-cursor-theme-name=Bibata-Modern-Classic' "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
grep -Fxq 'hyprctl setcursor Bibata-Modern-Classic 24' "$FAKE_LOG"
grep -Fxq 'gsettings set org.gnome.desktop.interface color-scheme prefer-light' "$FAKE_LOG"
grep -Fq "awww img $data/themes/obsidian/porcelain-light.png" "$FAKE_LOG"
[[ $(< "$XDG_CONFIG_HOME/blankweave/overrides/ghostty.conf") == 'font-size = 17' ]]
grep -Fxq 'width = 400' "$XDG_CONFIG_HOME/blankweave/overrides/dunst.conf"
[[ $(< "$XDG_CONFIG_HOME/dunst/dunstrc") == '# custom notification config' ]]
[[ $(< "$XDG_CONFIG_HOME/ghostty/config") == '# custom terminal config' ]]
grep -Fxq 'config-file = ?~/.config/blankweave/overrides/ghostty.conf' "$ghostty"

# Ghostty is D-Bus activatable, so when it is not running the reload must not
# be sent or it would launch a terminal.
: > "$FAKE_LOG"
FAKE_GDBUS_OWNED=false "$script" toggle
grep -Fq 'NameHasOwner com.mitchellh.ghostty' "$FAKE_LOG"
expect_failure grep -Fq 'Activate reload-config' "$FAKE_LOG"
"$script" toggle

# The wallpaper script hands the boot-time restore the theme's wallpaper.
bash "$data/shell/wallpaper.sh" theme > /dev/null
[[ $(< "$home/.cache/blankweave-wallpaper") == "$data/themes/obsidian/porcelain-light.png" ]]

# Applying with no state honours the pre-theme mode file so an update never
# flips an existing light-mode install back to dark.
rm -f "$state"
printf 'light\n' > "$data/theme"
"$script"
[[ $(jq -r '.mode' "$state") == light ]]
rm -f "$data/theme"

# Guided setup passes its reviewed initial selection only to this apply. The
# override wins over persisted state without becoming a permanent update rule.
BLANKWEAVE_SETUP_THEME=moss BLANKWEAVE_SETUP_MODE=dark "$script"
[[ $(jq -r '.theme' "$state") == moss ]]
[[ $(jq -r '.mode' "$state") == dark ]]
"$script" set obsidian
"$script" mode light

# Every bundled theme must resolve and render in both modes, so a palette
# missing a token or a wallpaper can never ship.
for theme_file in "$data"/themes/*/theme.json; do
    theme_id=$(basename "$(dirname "$theme_file")")
    for theme_mode in dark light; do
        "$script" set "$theme_id"
        "$script" mode "$theme_mode"
        for time_format in 12h 24h; do
            printf '{"timeFormat":"%s"}\n' "$time_format" > "$XDG_CONFIG_HOME/blankweave/shell.json"
            "$script" lock
            expected_time="\$TIME"
            [[ $time_format != 12h ]] || expected_time="\$TIME12"
            python3 "$repository/tests/theme_render_checks.py" "$state" "$hypr_theme" "$dunstrc" "$hyprlock" "$expected_time"
        done
        printf '{"timeFormat":"auto"}\n' > "$XDG_CONFIG_HOME/blankweave/shell.json"
        for locale_name in en_US.UTF-8 en_GB.UTF-8; do
            LC_ALL=$locale_name "$script" lock
            expected_time="\$TIME"
            [[ $locale_name != en_US.UTF-8 ]] || expected_time="\$TIME12"
            python3 "$repository/tests/theme_render_checks.py" "$state" "$hypr_theme" "$dunstrc" "$hyprlock" "$expected_time"
        done
        assert_rendered
        python3 "$repository/tests/theme_contrast.py" "$state"
        python3 "$repository/tests/theme_render_checks.py" "$state" "$hypr_theme" "$dunstrc" "$hyprlock"
        [[ $(jq -r '.theme' "$state") == "$theme_id" ]]
        [[ $(jq -r '.mode' "$state") == "$theme_mode" ]]
        [[ -f $(jq -r '.wallpaper' "$state") ]]
        [[ $(jq -r '.colors | length' "$state") -ge 20 ]]
        [[ -f $(jq -r '.plymouth.logo' "$state") ]]
        [[ -f $(jq -r '.plymouth.progressBar' "$state") ]]
        [[ $(jq -r '.folderColor' "$state") =~ ^[a-z]+$ ]]
        [[ $(jq -r '.modes.dark.colors.canvas' "$state") =~ ^#[0-9a-f]{6}$ ]]
    done
done
"$script" set obsidian
"$script" mode light

# Geometry uses resolved root + mode overrides in every consumer.
shape_theme=$XDG_CONFIG_HOME/blankweave/themes/shape-test
mkdir -p "$shape_theme"
cp -R "$data/themes/obsidian/." "$shape_theme/"
jq '.design.shape = {panelRadius: 9, controlRadius: 3, borderWidth: 2, windowRadius: 6, windowBorderWidth: 1, notificationRadius: 4, lockFieldRadius: 8}
    | .modes.light.design.shape = {panelRadius: 7, controlRadius: 2, borderWidth: 3, windowRadius: 5, windowBorderWidth: 3, notificationRadius: 2, lockFieldRadius: 6}'     "$data/themes/obsidian/theme.json" > "$shape_theme/theme.json"
"$script" set shape-test
for theme_mode in dark light; do
    "$script" mode "$theme_mode"
    python3 "$repository/tests/theme_render_checks.py" "$state" "$hypr_theme" "$dunstrc" "$hyprlock"
done
rm -rf "$shape_theme"
"$script" set obsidian
"$script" mode light

# A user theme under ~/.config shadows the bundled set and is listed as such.
user_theme=$XDG_CONFIG_HOME/blankweave/themes/ember
mkdir -p "$user_theme"
cp -R "$data/themes/obsidian/." "$user_theme/"
jq '.name = "Ember"
    | .description = "Test theme"
    | .modes.dark.colors.accent = "#ff5500"
    | .modes.dark.colors.accentBright = "#ff7733"
' \
    "$data/themes/obsidian/theme.json" > "$user_theme/theme.json"
: > "$FAKE_LOG"
"$script" set ember
assert_rendered
[[ $(jq -r '.theme' "$state") == ember ]]
[[ $(jq -r '.mode' "$state") == light ]]
"$script" mode dark
[[ $(jq -r '.mode' "$state") == dark ]]
[[ $(jq -r '.colors.accent' "$state") == '#ff5500' ]]
grep -Fxq 'highlight = "#ff7733"' "$dunstrc"
grep -Fq 'active_border = { "rgba(ff5500ff)", "rgba(ff7733ff)" },' "$hypr_theme"
# Valid theme artwork stays inside its directory.
expect_failure grep -Fq 'awww img /nonexistent' "$FAKE_LOG"

listing=$("$script" list)
bundled_themes=("$data"/themes/*/theme.json)
[[ $(jq -r 'length' <<< "$listing") == $(( ${#bundled_themes[@]} + 1 )) ]]
[[ $(jq -r '.[] | select(.id == "ember") | .source' <<< "$listing") == user ]]
[[ $(jq -r '.[] | select(.id == "obsidian") | .source' <<< "$listing") == bundled ]]
[[ $(jq -r '.[] | select(.id == "obsidian") | .modes | length' <<< "$listing") == 2 ]]
[[ $(jq -r '.[] | select(.id == "ember") | .modes[] | select(.mode == "dark") | .accent' <<< "$listing") == '#ff5500' ]]
[[ $(jq -r '.theme' <<< "$("$script" status)") == ember ]]
# Model an already-synced splash inside the sandbox; staged artwork alone
# otherwise correctly reports pending when the installed copy is absent.
mkdir -p "$BLANKWEAVE_PLYMOUTH_DIR"
cp "$data/plymouth/blankweave/"* "$BLANKWEAVE_PLYMOUTH_DIR/"
[[ $(jq -r '.system.pending' <<< "$("$script" status)") == false ]]

# GTK fonts follow resolved root/mode typography; sizing stays independent.
font_theme=$XDG_CONFIG_HOME/blankweave/themes/font-test
mkdir -p "$font_theme"
cp -R "$data/themes/obsidian/." "$font_theme/"
jq '.design.typography = {fontFamily: "Noto Sans", monoFontFamily: "JetBrains Mono", textSize: 16}
    | .modes.light.design.typography = {fontFamily: "Noto Serif", textSize: 14}' \
    "$data/themes/obsidian/theme.json" > "$font_theme/theme.json"
: > "$FAKE_LOG"
"$script" set font-test
"$script" mode light
for version in gtk-3.0 gtk-4.0; do
    grep -Fxq 'gtk-font-name=Noto Serif 11' "$XDG_CONFIG_HOME/$version/settings.ini"
    grep -Fxq 'gtk-sound-theme-name=custom' "$XDG_CONFIG_HOME/$version/settings.ini"
done
grep -Fxq 'gsettings set org.gnome.desktop.interface font-name Noto Serif 11' "$FAKE_LOG"
grep -Fxq 'gsettings set org.gnome.desktop.interface monospace-font-name JetBrains Mono 11' "$FAKE_LOG"
"$script" mode dark
for version in gtk-3.0 gtk-4.0; do
    grep -Fxq 'gtk-font-name=Noto Sans 11' "$XDG_CONFIG_HOME/$version/settings.ini"
done
grep -Fxq 'gsettings set org.gnome.desktop.interface font-name Noto Sans 11' "$FAKE_LOG"
grep -Fxq 'gsettings set org.gnome.desktop.interface monospace-font-name JetBrains Mono 11' "$FAKE_LOG"
expect_failure grep -Fq 'text-scaling-factor' "$FAKE_LOG"
"$script" set ember
# Default fonts are restored along with the theme.
grep -Fxq 'gsettings set org.gnome.desktop.interface font-name Atkinson Hyperlegible Next 11' "$FAKE_LOG"
grep -Fxq 'gsettings set org.gnome.desktop.interface monospace-font-name JetBrainsMono Nerd Font 11' "$FAKE_LOG"

# Invalid requests fail before anything is touched.
before=$(cat "$state" "$dunstrc")
expect_failure "$script" set nope
expect_failure "$script" set '../escape'
expect_failure "$script" mode purple
expect_failure "$script" bogus
[[ $(cat "$state" "$dunstrc") == "$before" ]]

# A theme missing a companion token is rejected with a message naming it.
broken=$XDG_CONFIG_HOME/blankweave/themes/nocursor
mkdir -p "$broken"
cp -R "$data/themes/obsidian/." "$broken/"
jq 'del(.modes.dark.cursorTheme)' "$data/themes/obsidian/theme.json" > "$broken/theme.json"
if "$script" set nocursor 2> "$test_root/nocursor.err"; then
    printf 'A theme missing cursorTheme must be rejected.\n' >&2
    exit 1
fi
grep -Eq 'missing: cursorTheme|dark cursorTheme:' "$test_root/nocursor.err"

# A theme missing a palette token is rejected rather than rendered with holes.
broken=$XDG_CONFIG_HOME/blankweave/themes/broken
mkdir -p "$broken"
cp -R "$data/themes/obsidian/." "$broken/"
jq 'del(.modes.dark.colors.accent)' "$data/themes/obsidian/theme.json" > "$broken/theme.json"
if "$script" set broken 2> "$test_root/broken.err"; then
    printf 'A theme missing a colour token must be rejected.\n' >&2
    exit 1
fi
grep -Eq 'missing colours: accent|dark colors.accent:' "$test_root/broken.err"
[[ $(jq -r '.theme' "$state") == ember ]]

# Theme changes preserve saved accessibility preferences and GTK animation keys.
printf '{"version":1,"reduced_motion":true,"high_contrast":true}\n' > "$XDG_CONFIG_HOME/blankweave/accessibility.json"
for version in gtk-3.0 gtk-4.0; do
    printf 'gtk-enable-animations=false\n' >> "$XDG_CONFIG_HOME/$version/settings.ini"
done
"$script" mode light
for version in gtk-3.0 gtk-4.0; do
    grep -Fxq 'gtk-enable-animations=false' "$XDG_CONFIG_HOME/$version/settings.ini"
done
jq -e '.reduced_motion and .high_contrast' "$XDG_CONFIG_HOME/blankweave/accessibility.json" > /dev/null
"$script" mode dark
rm "$XDG_CONFIG_HOME/blankweave/accessibility.json"

# Text size is independent of themes, and saved cursor size survives a switch.
printf '{"version":1,"text_scale":1.3,"cursor_size":48}\n' > "$XDG_CONFIG_HOME/blankweave/interface.json"
"$script" mode light
for version in gtk-3.0 gtk-4.0; do
    grep -Fxq 'gtk-cursor-theme-size=48' "$XDG_CONFIG_HOME/$version/settings.ini"
done
grep -Fq 'cursor-size 48' "$FAKE_LOG"
jq -e '.text_scale == 1.3 and .cursor_size == 48' "$XDG_CONFIG_HOME/blankweave/interface.json" > /dev/null
"$script" mode dark
printf '{"version":1,"text_scale":1.3,"cursor_size":-1}\n' > "$XDG_CONFIG_HOME/blankweave/interface.json"
expect_failure "$script" mode light
rm "$XDG_CONFIG_HOME/blankweave/interface.json"

# Invalid toolkit preferences fail before any resolved theme outputs change.
cp "$state" "$test_root/state-before-invalid.json"
cp "$dunstrc" "$test_root/dunst-before-invalid"
cp "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf" "$test_root/toolkit-before-invalid"
printf '{broken\n' > "$XDG_CONFIG_HOME/blankweave/accessibility.json"
expect_failure "$script" mode light
cmp "$state" "$test_root/state-before-invalid.json"
cmp "$dunstrc" "$test_root/dunst-before-invalid"
cmp "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf" "$test_root/toolkit-before-invalid"
rm "$XDG_CONFIG_HOME/blankweave/accessibility.json"

# An unknown placeholder in a template aborts the render and leaves no
# staged output behind the previously rendered file.
cp "$data/dunst/dunstrc.tmpl" "$test_root/dunst-template"
printf '\nbogus = "{{colors.nothing}}"\n' >> "$data/dunst/dunstrc.tmpl"
if "$script" 2> "$test_root/placeholder.err"; then
    printf 'An unknown placeholder must fail the render.\n' >&2
    exit 1
fi
grep -Fq 'unknown placeholder: colors.nothing' "$test_root/placeholder.err"
grep -Fxq 'highlight = "#ff7733"' "$dunstrc"
[[ -z $(find "$data/dunst" -name '.dunstrc.*') ]]

cp "$test_root/dunst-template" "$data/dunst/dunstrc.tmpl"

printf 'Theme apply tests passed.\n'

# Every invalid value and the very last template render leave all outputs intact.
cp "$repository/defaults/dunst/dunstrc.tmpl" "$data/dunst/dunstrc.tmpl"
"$script" set obsidian
"$script" mode dark
validation_theme=$XDG_CONFIG_HOME/blankweave/themes/validation-test
mkdir -p "$validation_theme"
cp -R "$data/themes/obsidian/." "$validation_theme/"
outputs=("$state" "$dunstrc" "$ghostty" "$hyprlock" "$hypr_theme" "$plymouth" "$voxtype"
    "$data/plymouth/blankweave/logo.png" "$data/plymouth/blankweave/progress_bar.png"
    "$XDG_CONFIG_HOME/hypr/hyprtoolkit.conf" "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
    "$XDG_CONFIG_HOME/gtk-4.0/settings.ini" "$FAKE_LOG")
snapshot=$test_root/validation-snapshot
mkdir -p "$snapshot"
for index in "${!outputs[@]}"; do cp "${outputs[index]}" "$snapshot/$index"; done
assert_unchanged() {
    for index in "${!outputs[@]}"; do cmp "${outputs[index]}" "$snapshot/$index"; done
}
for expression in '.modes.dark.colors.text = "red"' '.modes.light.lock.brightness = 3' \
    '.modes.dark.wallpaper = "../escape.png"' '.modes.dark.lock.text = "#12345g"' \
    '.modes.dark.ghostty = ""' '.plymouth.logo = "/tmp/logo.png"'; do
    jq "$expression" "$data/themes/obsidian/theme.json" > "$validation_theme/theme.json"
    expect_failure "$script" set validation-test
    assert_unchanged
    listing=$("$script" list)
    jq -e '.[] | select(.id == "validation-test") | .invalid and (.reason | length > 0)' <<< "$listing" >/dev/null
done
cp "$data/themes/obsidian/theme.json" "$validation_theme/theme.json"
cp "$data/plymouth/blankweave/blankweave.script.tmpl" "$test_root/last-template"
printf '\n{{missing.lastToken}}\n' >> "$data/plymouth/blankweave/blankweave.script.tmpl"
expect_failure "$script" set validation-test
assert_unchanged
cp "$test_root/last-template" "$data/plymouth/blankweave/blankweave.script.tmpl"
jq '.unknownAuditKey = true | .modes.dark.unknownModeKey = 4' \
    "$data/themes/obsidian/theme.json" > "$validation_theme/theme.json"
"$script" lint validation-test 2>"$test_root/lint-warning"
grep -Fq 'unknownAuditKey: warning: unknown key' "$test_root/lint-warning"
grep -Fq 'unknownModeKey: warning: unknown key' "$test_root/lint-warning"
rm -rf "$XDG_CONFIG_HOME/blankweave/themes/ember" "$XDG_CONFIG_HOME/blankweave/themes/nocursor" "$XDG_CONFIG_HOME/blankweave/themes/broken"
"$script" lint obsidian
"$script" lint
