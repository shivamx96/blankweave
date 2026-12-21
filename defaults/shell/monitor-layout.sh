#!/usr/bin/env bash

# Monitor arrangement for the bar's display panel.
#
# Hyprland places a newly connected monitor to the right of the existing
# layout. This script lets the user pick where an external display goes
# instead, persists the choice by EDID description (connector names such as
# DP-3 change with the port or dock) and applies it live.
#
# It is the only writer of ~/.config/blankweave/monitors.json, the source of
# truth, and of ~/.config/blankweave/monitors.lua, the Hyprland rules generated
# from it. The generated hyprland.lua loads the Lua file after the host's
# monitors.lua, so these rules win on every start.
#
# Usage:
#   monitor-layout.sh lid <closed|open|startup|reconcile>  runtime-only dock handling
#   monitor-layout.sh status                        JSON for the display panel
#   monitor-layout.sh set <connector> <position>    position: left|right|above|below|auto
#   monitor-layout.sh set-scale <connector> <scale> scale: auto or a supported numeric option
#   monitor-layout.sh mode-preview <connector> <WIDTHxHEIGHT@HZ>
#   monitor-layout.sh mirror-preview <connector> <source|none>
#   monitor-layout.sh preset-save <name>            save the current layout
#   monitor-layout.sh preset-preview <id>           try a saved layout
#   monitor-layout.sh preset-delete <id>            remove a saved layout
#   monitor-layout.sh profile-import <path>         validate and copy an ICC file
#   monitor-layout.sh profile-set <connector> <id|none>
#   monitor-layout.sh profile-delete <id>           remove an unassigned profile
#   monitor-layout.sh mode-confirm <token>          save a preview
#   monitor-layout.sh mode-revert <token>           restore the previous mode
#   monitor-layout.sh apply                         regenerate and apply the rules

set -euo pipefail

# shellcheck source=defaults/shell/runtime-paths.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/runtime-paths.sh"

config_home=${XDG_CONFIG_HOME:-"$HOME/.config"}
config_dir="$config_home/blankweave"
config_file="$config_dir/monitors.json"
rules_file="$config_dir/monitors.lua"
pending_file=$(blankweave_runtime_path .monitor-mode-preview.json)
setups_helper="$(dirname -- "$0")/monitor-setups.py"

setups() { python3 "$setups_helper" "$config_dir" "$0" "$@"; }

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

command -v jq >/dev/null 2>&1 || fail 'monitor-layout.sh requires jq'
command -v hyprctl >/dev/null 2>&1 || fail 'monitor-layout.sh requires hyprctl'
command -v flock >/dev/null 2>&1 || fail 'monitor-layout.sh requires util-linux'

# Persisted entries as a JSON array; an unreadable file counts as empty.
persisted() {
    if [ -r "$config_file" ] && jq -e '.monitors | type == "array"' "$config_file" >/dev/null 2>&1; then
        jq -c '.monitors' "$config_file"
    else
        printf '[]\n'
    fi
}

live_monitors() {
    setups live 2>/dev/null || fail 'Hyprland is not reachable'
}

# Hyprland's relative positions: the direction names the panel uses map to
# "auto-<direction>", which places the monitor against the layout so far.
hyprland_position() {
    case "$1" in
        left)  printf 'auto-left\n' ;;
        right) printf 'auto-right\n' ;;
        above) printf 'auto-up\n' ;;
        below) printf 'auto-down\n' ;;
        auto)  printf 'auto\n' ;;
        *) return 1 ;;
    esac
}

# A description is embedded in a Lua string literal and in a Hyprland
# selector, so keep it to plain printable ASCII without quote or backslash.
valid_description() {
    [[ $1 =~ ^[[:print:]]+$ ]] && [[ $1 != *'"'* ]] && [[ $1 != *\\* ]]
}

# Hyprland keeps every scale on the fractional-scale protocol's 1/120 grid
# and accepts one only when it divides the mode into whole logical pixels.
# Thirds such as 4/3 have no short decimal, so count grid steps instead of
# dividing by the rounded value: 1.333333 is 160 steps, and 3840 * 120 / 160
# is whole. Offer useful desktop increments that fit this mode, and always
# retain the compositor's current value.
# shellcheck disable=SC2016
scale_jq='
    def scale_fits($width; $height):
        (. * 120 | round) as $steps
        | $steps > 0 and ((. * 120 - $steps) | fabs) < 0.001
            and ($width * 120) % $steps == 0
            and ($height * 120) % $steps == 0;
    def supported_scales:
        . as $monitor
        | ([1, 1.1, 1.2, 1.25, 1.3, 1.333333, 1.4, 1.5, 1.6, 1.666667, 1.75, 1.8, 2, 2.25, 2.5, 3]
            | map(select(scale_fits($monitor.width; $monitor.height)))) + [$monitor.scale]
        | map(select(type == "number" and . > 0))
        | unique;
'

scale_options() {
    jq -c "$scale_jq supported_scales" <<< "$1"
}

write_entries() {
    local entries=$1 staged

    mkdir -p "$config_dir"
    staged=$(mktemp "$config_dir/.monitors.json.XXXXXX")
    jq '{ monitors: . }' <<< "$entries" > "$staged"
    chmod 0644 "$staged"
    mv -f "$staged" "$config_file"
}

write_rules() {
    local entries staged

    entries=$(persisted)
    mkdir -p "$config_dir"
    staged=$(mktemp "$config_dir/.monitors.lua.XXXXXX")
    {
        printf -- '-- Generated by monitor-layout.sh from monitors.json. Do not edit;\n'
        printf -- '-- choose display position and scaling in the bar panel instead.\n'
        setups render <<< "$entries"
    } > "$staged"
    chmod 0644 "$staged"
    mv -f "$staged" "$rules_file"
}

apply_rules() {
    hyprctl eval "dofile(\"$rules_file\")" >/dev/null 2>&1 \
        || fail 'Hyprland rejected the generated monitor rules'
}

cmd_status() {
    local live entries saved_setups preview=null

    live=$(live_monitors)
    entries=$(persisted)
    saved_setups=$(setups status <<< "$live")
    if [ -r "$pending_file" ]; then
        preview=$(jq '{token, connector, mode, deadline, kind, label}' "$pending_file")
    fi
    jq -c --argjson setups "$saved_setups" --argjson preview "$preview" --argjson persisted "$entries" "$scale_jq"'
        {
            preview: $preview,
            presets: $setups.presets,
            colorProfiles: $setups.colorProfiles,
            monitors: [
                .[] | . as $monitor
                | ($persisted | map(select(.description == $monitor.description)) | first) as $entry
                | {
                    name: .name,
                    colorProfile: ($entry.icc // ""),
                    mirrorConnector: (.mirrorConnector // ""),
                    description: .description,
                    internal: (.name | test("^(eDP|LVDS|DSI)-")),
                    x: .x,
                    y: .y,
                    width: .width,
                    height: .height,
                    scale: (
                        if $entry != null and ($entry.scaleExplicit // false)
                        then ($entry.scale // $monitor.scale)
                        else $monitor.scale
                        end
                    ),
                    effectiveScale: .scale,
                    refreshRate: (.refreshRate // 0),
                    modeOptions: ((.availableModes // [])
                        | map(select(test("^[0-9]+x[0-9]+@[0-9]+([.][0-9]+)?Hz$")) | sub("Hz$"; ""))
                        | reduce .[] as $mode ([]; if index($mode) == null then . + [$mode] else . end)),
                    scaleOptions: ($monitor | supported_scales),
                    position: (
                        if $entry == null then "auto"
                        else ({
                            "auto-left": "left",
                            "auto-right": "right",
                            "auto-up": "above",
                            "auto-down": "below"
                        }[$entry.position] // (if $entry.position == "auto" then "auto" else "custom" end))
                        end
                    )
                }
            ]
        }' <<< "$live"
}

cmd_set() {
    local connector=$1 choice=$2
    local live monitor description scale position entries entry scale_explicit lua_scale mode

    position=$(hyprland_position "$choice") || fail "Unknown position: $choice"

    live=$(live_monitors)
    monitor=$(jq -c --arg name "$connector" '.[] | select(.name == $name)' <<< "$live")
    [ -n "$monitor" ] || fail "No connected monitor named $connector"

    [ -z "$(jq -r '.mirrorConnector // ""' <<< "$monitor")" ] || fail 'Extend this display before changing its mode, position, or scaling'
    description=$(jq -r '.description' <<< "$monitor")
    scale=$(jq -r '.scale' <<< "$monitor")
    valid_description "$description" || fail "Cannot persist a rule for this monitor's description"
    [[ $scale =~ ^[0-9]+(\.[0-9]+)?$ ]] || fail 'Hyprland reported no usable scale for this monitor'

    entries=$(persisted)
    entry=$(jq -c --arg description "$description" \
        'map(select(.description == $description)) | first // empty' <<< "$entries")
    entry=${entry:-'{}'}
    mode=$(jq -r '.mode // "preferred"' <<< "$entry")
    scale_explicit=false
    if [ "$entry" != '{}' ]; then
        scale=$(jq -r '.scale' <<< "$entry")
        scale_explicit=$(jq -r '.scaleExplicit // false' <<< "$entry")
    fi

    if [ "$choice" = auto ] && [ "$scale_explicit" != true ] && [ "$mode" = preferred ]; then
        entries=$(jq -c --arg description "$description" \
            'map(select(.description != $description))' <<< "$entries")
    else
        # A position-only rule freezes the live scale. A scale explicitly
        # chosen in the panel survives later position changes, including Auto.
        entries=$(jq -c --arg description "$description" --arg position "$position" \
            --arg scale "$scale" --argjson scaleExplicit "$scale_explicit" \
            '(map(select(.description == $description)) | first // {}) as $old
            | map(select(.description != $description)) + [$old + {
                description: $description,
                position: $position,
                scale: (if $scale == "auto" then "auto" else ($scale | tonumber) end),
                scaleExplicit: $scaleExplicit
            }]' <<< "$entries")
    fi

    write_entries "$entries"

    write_rules
    apply_rules

    if [ "$choice" = auto ]; then
        # Dropping the rule does not move the monitor back; place it the
        # way Hyprland would have without one, for this session only.
        lua_scale=$scale
        [ "$scale" != auto ] || lua_scale='"auto"'
        hyprctl eval "hl.monitor({ output = \"desc:$description\", mode = \"$mode\", position = \"auto\", scale = $lua_scale })" \
            >/dev/null 2>&1 || fail 'Hyprland rejected automatic monitor placement'
    fi
}

cmd_set_scale() {
    local connector=$1 choice=$2
    local live monitor description position entries options normalized

    live=$(live_monitors)
    monitor=$(jq -c --arg name "$connector" '.[] | select(.name == $name)' <<< "$live")
    [ -n "$monitor" ] || fail "No connected monitor named $connector"

    [ -z "$(jq -r '.mirrorConnector // ""' <<< "$monitor")" ] || fail 'Extend this display before changing its mode, position, or scaling'
    description=$(jq -r '.description' <<< "$monitor")
    valid_description "$description" || fail "Cannot persist a rule for this monitor's description"

    if [ "$choice" = auto ]; then
        normalized=auto
    else
        [[ $choice =~ ^[0-9]+(\.[0-9]+)?$ ]] || fail "Unknown scale: $choice"
        # Match the nearest offered value so a rounded 1.33 selects 1.333333.
        options=$(scale_options "$monitor")
        normalized=$(jq -r --argjson wanted "$choice" '
            map(select((. - $wanted | fabs) < 0.005)) | min_by((. - $wanted) | fabs) // empty
        ' <<< "$options")
        [ -n "$normalized" ] || fail "Scale $choice is not supported by $connector at its current resolution"
    fi

    entries=$(persisted)
    position=$(jq -r --arg description "$description" '
        (map(select(.description == $description)) | first | .position) // "auto"
    ' <<< "$entries")
    entries=$(jq -c --arg description "$description" --arg position "$position" \
        --arg scale "$normalized" '
        (map(select(.description == $description)) | first // {}) as $old
        | map(select(.description != $description)) + [$old + {
            description: $description,
            position: $position,
            scale: (if $scale == "auto" then "auto" else ($scale | tonumber) end),
            scaleExplicit: true
        }]
    ' <<< "$entries")

    write_entries "$entries"
    write_rules
    apply_rules
}

# All writers, including the rollback watchdog, share one lock. Preview mode
# changes remain live-only until confirmation, so logout/reboot also discards them.
lock_layout() {
    mkdir -p "$config_dir"
    exec 9>"$(blankweave_runtime_path .monitor-layout.lock)"
    flock -x 9
}

require_no_preview() {
    [ ! -e "$pending_file" ] || fail 'Keep or revert the pending display mode first'
}

mode_matches() {
    local monitor=$1 mode=$2
    jq -e --arg mode "$mode" '
        ($mode | capture("^(?<w>[0-9]+)x(?<h>[0-9]+)@(?<hz>[0-9.]+)$")) as $wanted
        | .width == ($wanted.w | tonumber) and .height == ($wanted.h | tonumber)
          and ((.refreshRate - ($wanted.hz | tonumber)) | fabs) < 0.006
    ' <<< "$monitor" >/dev/null
}

apply_mode() {
    local description=$1 mode=$2 scale=$3 position=$4
    hyprctl eval "hl.monitor({ output = \"desc:$description\", mode = \"$mode\", scale = $scale, position = \"$position\" })" \
        >/dev/null 2>&1
}

cmd_mode_revert() {
    local token=$1 pending description monitor live
    [ -r "$pending_file" ] || return 0
    pending=$(cat "$pending_file")
    [ "$(jq -r '.token' <<< "$pending")" = "$token" ] || return 0
    if [ "$(jq -r '.kind // "mode"' <<< "$pending")" = layout ]; then
        setups revert "$token"
        return
    fi
    description=$(jq -r '.description' <<< "$pending")
    live=$(live_monitors)
    monitor=$(jq -c --arg description "$description" '.[] | select(.description == $description)' <<< "$live")
    # The old saved rules were never touched. An unplugged display will pick
    # them up on reconnect, without retaining a rule for the unconfirmed mode.
    apply_mode "$description" "$(jq -r '.previousMode' <<< "$pending")" \
        "$(jq -r '.previousScale' <<< "$pending")" "$(jq -r '.previousPosition' <<< "$pending")" \
        || fail 'Could not restore the previous display mode; choose Revert to retry'
    if [ -n "$monitor" ]; then
        verify_mode "$description" "$(jq -r '.previousMode' <<< "$pending")" \
            || fail 'The display has not restored its previous mode; choose Revert to retry'
    fi
    rm -f "$pending_file"
}

verify_mode() {
    local description=$1 mode=$2 live monitor attempt
    for attempt in {1..15}; do
        live=$(live_monitors)
        monitor=$(jq -c --arg description "$description" '.[] | select(.description == $description)' <<< "$live")
        if [ -n "$monitor" ] && mode_matches "$monitor" "$mode"; then return 0; fi
        sleep 0.1
    done
    return 1
}

cmd_mode_preview() {
    local connector=$1 choice=$2 live monitor description entries entry scale position previous_mode token deadline staged
    require_no_preview
    command -v setsid >/dev/null 2>&1 || fail 'Display previews require util-linux'
    command -v nohup >/dev/null 2>&1 || fail 'Display previews require coreutils'
    [[ $choice =~ ^[0-9]+x[0-9]+@[0-9]+(\.[0-9]+)?$ ]] || fail 'Invalid display mode'
    live=$(live_monitors)
    monitor=$(jq -c --arg name "$connector" '.[] | select(.name == $name)' <<< "$live")
    [ -n "$monitor" ] || fail "No connected monitor named $connector"
    jq -e --arg mode "${choice}Hz" '.availableModes | index($mode) != null' <<< "$monitor" >/dev/null \
        || fail 'This display does not report support for that mode'
    [ -z "$(jq -r '.mirrorConnector // ""' <<< "$monitor")" ] || fail 'Extend this display before changing its mode, position, or scaling'
    description=$(jq -r '.description' <<< "$monitor")
    valid_description "$description" || fail "Cannot persist a rule for this monitor's description"
    previous_mode=$(jq -r '"\(.width)x\(.height)@\(.refreshRate)"' <<< "$monitor")
    [[ $previous_mode =~ ^[0-9]+x[0-9]+@[0-9]+(\.[0-9]+)?$ ]] || fail 'Cannot read the current display mode'
    scale=$(jq -r '.scale' <<< "$monitor")
    position=$(jq -r '"\(.x)x\(.y)"' <<< "$monitor")
    [[ $scale =~ ^[0-9]+(\.[0-9]+)?$ && $position =~ ^-?[0-9]+x-?[0-9]+$ ]] || fail 'Invalid display geometry'
    entries=$(persisted)
    entry=$(jq -c --arg description "$description" --arg mode "$choice" --argjson scale "$scale" "$scale_jq"'
        (map(select(.description == $description)) | first // {description:$description,position:"auto",scale:$scale,scaleExplicit:false})
        | .mode = $mode
        | ($mode | capture("^(?<w>[0-9]+)x(?<h>[0-9]+)@")) as $size
        | if .scale != "auto" and (.scale | scale_fits($size.w | tonumber; $size.h | tonumber) | not)
        then .scale = 1 | .scaleExplicit = true else . end
    ' <<< "$entries")
    token=$(cat /proc/sys/kernel/random/uuid)
    deadline=$(( $(date +%s) + 20 ))
    staged=$(mktemp "$(blankweave_runtime_path .mode-preview.XXXXXX)")
    jq -n --arg token "$token" --arg connector "$connector" --arg description "$description" \
        --arg mode "$choice" --arg previousMode "$previous_mode" --argjson previousScale "$scale" \
        --arg previousPosition "$position" --argjson entry "$entry" --argjson deadline "$deadline" \
        '{token:$token,connector:$connector,description:$description,mode:$mode,previousMode:$previousMode,
          previousScale:$previousScale,previousPosition:$previousPosition,entry:$entry,deadline:$deadline}' > "$staged"
    mv -f "$staged" "$pending_file"
    # Detach before touching the screen. Closing/crashing Settings cannot kill
    # the watchdog, and its inherited lock fd must not keep our lock held.
    nohup setsid bash "$0" mode-watch "$token" </dev/null >"$(blankweave_runtime_path .mode-preview.log)" 2>&1 9>&- &
    scale=$(jq -r '.scale | if . == "auto" then "\"auto\"" else tostring end' <<< "$entry")
    if ! apply_mode "$description" "$choice" "$scale" "$position" || ! verify_mode "$description" "$choice"; then
        cmd_mode_revert "$token"
        fail 'The display did not accept this mode; the previous mode was restored'
    fi
}

cmd_mode_confirm() {
    local token=$1 pending entries description
    [ -r "$pending_file" ] || fail 'The display preview has already ended'
    pending=$(cat "$pending_file")
    if [ "$(jq -r '.kind // "mode"' <<< "$pending")" = layout ]; then
        setups confirm "$token"
        return
    fi
    [ "$(jq -r '.token' <<< "$pending")" = "$token" ] || fail 'This display preview has already ended'
    if [ "$(date +%s)" -ge "$(jq -r '.deadline' <<< "$pending")" ]; then
        cmd_mode_revert "$token"
        fail 'The display preview expired and was reverted'
    fi
    description=$(jq -r '.description' <<< "$pending")
    verify_mode "$description" "$(jq -r '.mode' <<< "$pending")" || fail 'The preview mode is no longer active'
    entries=$(persisted)
    entries=$(jq -c --arg description "$description" --argjson entry "$(jq '.entry' <<< "$pending")" \
        'map(select(.description != $description)) + [$entry]' <<< "$entries")
    write_entries "$entries"
    write_rules
    rm -f "$pending_file"
}

# The sleeper holds no lock. Token comparison prevents an old watchdog from
# reverting a newer preview. Retry briefly if the compositor is restarting.
if [ "${1:-}" = mode-watch ]; then
    [ $# -eq 2 ] || fail 'Missing preview token'
    sleep 20
    for ((attempt = 0; attempt < 5; attempt++)); do
        [ -r "$pending_file" ] || exit 0
        [ "$(jq -r '.token' "$pending_file")" = "$2" ] || exit 0
        bash "$0" mode-revert "$2" && exit 0
        sleep 2
    done
    exit 1
fi
lock_layout

# Also reconcile after an expired confirmation exits with an error: its revert
# may already have removed the preview token. The watchdog uses this same path.
reconcile_lid_after_preview() {
    if [ ! -e "$pending_file" ] && [ -n "${XDG_RUNTIME_DIR:-}" ]; then
        setups lid reconcile
    fi
}
case "${1:-}" in
    mode-confirm|mode-revert) trap reconcile_lid_after_preview EXIT ;;
esac

case "${1:-}" in
    status|lid|mode-confirm|mode-revert) ;;
    *) setups lid-guard ;;
esac

case "${1:-}" in
    lid)
        [ $# -eq 2 ] || fail 'Usage: monitor-layout.sh lid <closed|open|startup|reconcile>'
        setups lid "$2"
        ;;
    status)
        cmd_status
        ;;
    set)
        require_no_preview
        [ $# -eq 3 ] || fail 'Usage: monitor-layout.sh set <connector> <left|right|above|below|auto>'
        cmd_set "$2" "$3"
        ;;
    set-scale)
        require_no_preview
        [ $# -eq 3 ] || fail 'Usage: monitor-layout.sh set-scale <connector> <auto|scale>'
        cmd_set_scale "$2" "$3"
        ;;
    profile-import|profile-delete)
        require_no_preview
        [ $# -eq 2 ] || fail 'A profile file or ID is required'
        setups "$@"
        ;;
    profile-set)
        require_no_preview
        [ $# -eq 3 ] || fail 'A display connector and profile ID are required'
        setups "$@"
        ;;
    mirror-preview)
        require_no_preview
        [ $# -eq 3 ] || fail 'Usage: monitor-layout.sh mirror-preview <connector> <source|none>'
        setups "$@"
        ;;
    preset-save|preset-delete|preset-preview)
        require_no_preview
        [ $# -eq 2 ] || fail 'A setup name or ID is required'
        setups "$@"
        ;;
    mode-preview)
        [ $# -eq 3 ] || fail 'Usage: monitor-layout.sh mode-preview <connector> <mode>'
        cmd_mode_preview "$2" "$3"
        ;;
    mode-confirm|mode-revert)
        [ $# -eq 2 ] || fail 'A preview token is required'
        if [ "$1" = mode-confirm ]; then cmd_mode_confirm "$2"; else cmd_mode_revert "$2"; fi
        ;;
    apply)
        require_no_preview
        write_rules
        apply_rules
        ;;
    *)
        fail 'Usage: monitor-layout.sh {status|set <connector> <position>|set-scale <connector> <scale>|apply}'
        ;;
esac
