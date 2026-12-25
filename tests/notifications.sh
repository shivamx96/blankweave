#!/usr/bin/env bash
# The shell as notification daemon, end to end. Everything runs on a private
# session bus with isolated directories: the host's notification daemon, its
# Do Not Disturb state, and its preferences are never contacted.
set -euo pipefail
repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

if [[ ${1:-} != --inside ]]; then
    exec dbus-run-session -- "$0" --inside
fi

test_root=$(mktemp -d)
shell_pid=
monitor_pid=
cleanup() {
    [[ -z $monitor_pid ]] || kill "$monitor_pid" 2> /dev/null || true
    [[ -z $shell_pid ]] || kill "$shell_pid" 2> /dev/null || true
    wait 2> /dev/null || true
    rm -rf "$test_root"
}
trap cleanup EXIT

export HOME=$test_root/home XDG_CONFIG_HOME=$test_root/home/.config XDG_DATA_HOME=$test_root/data
export XDG_RUNTIME_DIR=$test_root/runtime XDG_STATE_HOME=$test_root/state
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software PYTHONDONTWRITEBYTECODE=1
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
shell=$XDG_DATA_HOME/blankweave/quickshell
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR" "$shell/Services"
chmod 700 "$XDG_RUNTIME_DIR"
cp "$repository/defaults/quickshell/Services/"{NotificationService.qml,NotificationCenter.qml,NotificationPolicy.js,ActivityPolicy.js} "$shell/Services/"
cp "$repository/tests/quickshell/notifications.qml" "$shell/shell.qml"
helper=$repository/defaults/shell/notification-settings.py
send() { python3 "$repository/tests/fixtures/notify.py" send "$1"; }
ipc() { qs ipc -n -p "$shell" call blankweave "$@"; }
field() { ipc dump | jq -c "$1"; }
fail() { printf 'notifications: %s\n' "$1" >&2; cat "$test_root/shell.log" >&2; exit 1; }
expect() { local actual; actual=$(field "$1"); [[ $actual == "$2" ]] || fail "$3: expected $2, got $actual"; }
# The shell follows files; give a change a moment to arrive, never a fixed sleep.
follow() {
    local attempt
    for attempt in $(seq 1 80); do
        [[ $(field "$1") == "$2" ]] && return 0
        sleep 0.1
    done
    fail "$3: expected $2, got $(field "$1")"
}

timeout 60 qs -n -p "$shell" > "$test_root/shell.log" 2>&1 &
shell_pid=$!
for attempt in $(seq 1 100); do
    # Ask the bus who owns the name. Calling the name itself would make the bus
    # start any installed daemon that is activatable, such as Dunst.
    [[ $(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.NameHasOwner org.freedesktop.Notifications 2> /dev/null) == '(true,)' ]] && break
    [[ $attempt != 100 ]] || fail 'the shell never claimed the notification name'
    sleep 0.1
done
gdbus monitor --session --dest org.freedesktop.Notifications > "$test_root/signals" 2>&1 &
monitor_pid=$!
sleep 0.3

# Capabilities are honest: no markup is promised, so none is expected back.
capabilities=$(gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \
    --method org.freedesktop.Notifications.GetCapabilities)
[[ $capabilities == *"'actions'"* && $capabilities == *"'body'"* && $capabilities != *markup* ]] || fail "capabilities: $capabilities"

first=$(send '{"app":"Mail","summary":"Hello <b>you</b>","body":"Tom &amp; Jerry","actions":["default","Open","later","Later"]}')
expect .popups '["Hello you"]' 'a notification appears'
expect .body '"Tom & Jerry"' 'markup is stripped'
expect .actions '["later"]' 'the default action is the click, the rest are buttons'

# A replacement updates the same card.
send "{\"app\":\"Mail\",\"replaces\":$first,\"summary\":\"Hello again\",\"actions\":[\"default\",\"Open\"]}" > /dev/null
expect .popups '["Hello again"]' 'a replacement reuses its card'

# Activation reaches the sender, then closes as dismissed.
ipc activate "n$first"
expect .popups '[]' 'activation closes the card'
expect .history '["Hello again"]' 'a closed notification is archived'
sleep 0.3
grep -Fq "ActionInvoked (uint32 $first, 'default')" "$test_root/signals" || fail 'the sender never saw its action'
grep -Fq "NotificationClosed (uint32 $first, uint32 2)" "$test_root/signals" || fail 'activation did not report a dismissal'

# Expiry reports "expired"; a transient notification is not archived.
passing=$(send '{"app":"Shot","summary":"Saved","hints":{"transient":["b",true]}}')
ipc advance 6000
expect .popups '[]' 'a notification expires'
expect .history '["Hello again"]' 'a transient notification is not archived'
sleep 0.3
grep -Fq "NotificationClosed (uint32 $passing, uint32 1)" "$test_root/signals" || fail 'expiry was not reported'

# The sender can close its own notification.
own=$(send '{"app":"Sync","summary":"Syncing","hints":{"urgency":["y",2]}}')
expect .popups '["Syncing"]' 'a critical notification appears'
python3 "$repository/tests/fixtures/notify.py" close "$own"
expect .popups '[]' 'a sender closes its own notification'

# The mute list offered by Settings comes from the running shell.
[[ $(python3 "$helper" status | jq -c .apps) == '["Mail","Sync"]' ]] || fail "apps: $(python3 "$helper" status)"

# Do Not Disturb is the helper's file, followed by the shell: first as a file
# that did not exist when the shell started, then through its watch.
python3 "$helper" toggle
follow .paused true 'Do Not Disturb is followed'
held=$(send '{"app":"Mail","summary":"Held"}')
send '{"app":"Backup","summary":"Backup failed","hints":{"urgency":["y",2]}}' > /dev/null
expect .popups '["Backup failed"]' 'critical alerts still appear'
expect .waiting 1 'everything else waits'
python3 "$helper" toggle
follow .paused false 'a later change arrives through the watch'
expect .popups '["Backup failed","Held"]' 'held notifications appear on resume'
[[ -n $held ]]

# Muting is a saved preference the shell follows; a muted app skips the screen.
python3 "$helper" status | jq -c '{revision, action: "app", app: "Mail", blocked: true}' | python3 "$helper" apply
follow .blocked '["Mail"]' 'the mute list is followed'
send '{"app":"Mail","summary":"Muted","hints":{"urgency":["y",2]}}' > /dev/null
expect .popups '["Backup failed","Held"]' 'a muted application stays off screen'
[[ $(field '.history[0]') == '"Muted"' ]] || fail 'a muted notification is still archived'

# Activities reach the same stack through the helper behind `blankweave
# activity`, against this isolated shell and never the developer's.
activity() { BLANKWEAVE_QUICKSHELL=$shell python3 "$repository/defaults/shell/activity.py" "$@"; }
ipc dismissAll
build=$(activity start 'Build "site" & more' --detail Compiling --progress 10)
[[ $build == a1 ]] || fail "start printed '$build'"
expect '.popups[0]' '"Build \"site\" & more"' 'an activity appears as a card, text intact'
expect .body '"Compiling"' 'an activity shows its detail'
activity update "$build" --detail Linking --progress 90
expect .body '"Linking"' 'an update reaches the card'
[[ $(activity list | jq -c '[.[] | {id, progress}]') == '[{"id":"a1","progress":90}]' ]] || fail "list: $(activity list)"
ipc advance 600000
expect .running '["Build \"site\" & more"]' 'running work does not expire'
activity finish "$build" --detail '3 warnings'
expect .body '"Finished · 3 warnings"' 'a result replaces the progress'
expect .running '[]' 'finished work is no longer running'
ipc advance 6000
[[ $(field '.history[0]') == '"Build \"site\" & more"' ]] || fail 'a result is archived when it leaves'
if activity update "$build" --progress 5 2> "$test_root/refused"; then fail 'an update to finished work succeeded'; fi
grep -Fq 'no such activity' "$test_root/refused" || fail "refusal: $(< "$test_root/refused")"

# run wraps one command, passes its output through, and returns its status.
status=0
output=$(activity run --title Tests -- sh -c 'echo ran; exit 3') || status=$?
[[ $status == 3 && $output == ran ]] || fail "run returned $status with '$output'"
expect '.popups[0]' '"Tests"' 'run reports under its title'
expect .body '"Failed · Exit status 3"' 'run reports the exit status'
ipc dismissAll

# An owner that exits without finishing ends its activity.
sleep 30 &
owner=$!
activity start Owned --id owned --pid "$owner" > /dev/null
expect .running '["Owned"]' 'owned work is running'
kill "$owner"
wait "$owner" 2> /dev/null || true
follow .running '[]' 'the activity ends with its owner'
expect .body '"Stopped without reporting a result"' 'a lost activity says so'
ipc dismissAll

# The hand-over migration touches only Blankweave's own Dunst entry points, and
# from an isolated HOME it never signals a process or the user manager.
migration=$repository/migrations/20261224-retire-dunst.sh
mkdir -p "$test_root/stubs"
for name in pkill systemctl; do
    # shellcheck disable=SC2016 # the stub expands these, not this script
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$0 $*" >> "%s"\n' "$test_root/live-calls" > "$test_root/stubs/$name"
    chmod +x "$test_root/stubs/$name"
done
migrate() { PATH=$test_root/stubs:$PATH HOME=$1 XDG_CONFIG_HOME=$1/.config XDG_DATA_HOME=$1/.local/share "$migration"; }

managed=$test_root/managed
mkdir -p "$managed/.config/dunst/dunstrc.d" "$managed/.config/blankweave/overrides"
ln -s "$managed/.local/share/blankweave/dunst/dunstrc" "$managed/.config/dunst/dunstrc"
printf '[global]\nwidth = 400\n' > "$managed/.config/blankweave/overrides/dunst.conf"
ln -s "$managed/.config/blankweave/overrides/dunst.conf" "$managed/.config/dunst/dunstrc.d/99-blankweave-user.conf"
printf '# Managed by Blankweave notification settings.\n' > "$managed/.config/dunst/dunstrc.d/90-blankweave-notifications.conf"
migrate "$managed"
migrate "$managed"
[[ ! -e $managed/.config/dunst && ! -L $managed/.config/dunst/dunstrc ]] || fail 'managed Dunst entry points remain'
[[ $(readlink "$managed/.config/systemd/user/dunst.service") == /dev/null ]] || fail 'Dunst is still bus-activatable'
grep -Fxq 'width = 400' "$managed/.config/blankweave/overrides/dunst.conf" || fail 'the personal override was touched'

personal=$test_root/personal
mkdir -p "$personal/.config/dunst/dunstrc.d" "$personal/elsewhere"
printf '# mine\n' > "$personal/.config/dunst/dunstrc"
printf '# mine too\n' > "$personal/.config/dunst/dunstrc.d/90-blankweave-notifications.conf"
ln -s "$personal/elsewhere/rules.conf" "$personal/.config/dunst/dunstrc.d/99-blankweave-user.conf"
migrate "$personal"
[[ $(< "$personal/.config/dunst/dunstrc") == '# mine' ]] || fail 'a personal dunstrc was changed'
[[ $(< "$personal/.config/dunst/dunstrc.d/90-blankweave-notifications.conf") == '# mine too' ]] || fail 'a personal rule file was removed'
[[ -L $personal/.config/dunst/dunstrc.d/99-blankweave-user.conf ]] || fail 'a foreign link was removed'
[[ ! -e $personal/.config/systemd/user/dunst.service && ! -L $personal/.config/systemd/user/dunst.service ]] \
    || fail 'Dunst was masked for a desktop that configures it personally'
[[ ! -e $test_root/live-calls ]] || fail "the migration reached a live session: $(< "$test_root/live-calls")"

if grep -Eq '(TypeError|ReferenceError|Binding loop|Unable to assign|Failed to load)' "$test_root/shell.log"; then
    fail 'the shell reported a QML error'
fi
printf 'Shell notification tests passed.\n'
