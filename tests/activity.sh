#!/usr/bin/env bash
# `blankweave activity` as a command line: what it asks the shell, what it
# prints, and what it returns. The shell is a stub `qs` that records each
# request; tests/notifications.sh covers the same helper against a real one.
set -euo pipefail
repository=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT

export HOME=$test_root/home PYTHONDONTWRITEBYTECODE=1
mkdir -p "$HOME/.local/share/blankweave/shell" "$test_root/bin"
cp "$repository/defaults/shell/activity.py" "$HOME/.local/share/blankweave/shell/"
# The stub answers with $QS_REPLY, or fails like a shell that is not running.
cat > "$test_root/bin/qs" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$QS_LOG"
[[ -n ${QS_REPLY:-} ]] || exit 1
printf '%s\n' "$QS_REPLY"
STUB
chmod +x "$test_root/bin/qs"
export PATH=$test_root/bin:$PATH QS_LOG=$test_root/qs.log
cli=$repository/bin/blankweave
fail() { printf 'activity: %s\n' "$1" >&2; exit 1; }
# The JSON request of the newest call, with keys sorted for comparison.
request() { tail -n 1 "$QS_LOG" | sed 's/^.* call blankweave activity //' | jq -cS .; }
expect_request() { [[ $(request) == "$1" ]] || fail "$2: sent $(request)"; }
# Run a command expected to fail; leave its status and stderr for inspection.
refused() { status=0; "$@" > "$test_root/out" 2> "$test_root/err" || status=$?; }

export QS_REPLY='{"ok":true,"id":"a7"}'
[[ $("$cli" activity start 'Build site') == a7 ]] || fail 'start did not print the id'
expect_request '{"action":"start","title":"Build site"}' 'a bare start'
[[ $(< "$QS_LOG") == "ipc -n -p $HOME/.local/share/blankweave/quickshell call blankweave activity "* ]] \
    || fail "the request did not go to the deployed shell: $(< "$QS_LOG")"
"$cli" activity start Deploy --id deploy:web --detail 'Step "one"' --progress 0 --pid 4242 --timeout 60 > /dev/null
expect_request '{"action":"start","detail":"Step \"one\"","id":"deploy:web","pid":4242,"progress":0,"timeout":60,"title":"Deploy"}' 'a full start'

"$cli" activity update a7 --progress 55
expect_request '{"action":"update","id":"a7","progress":55}' 'an update sends only what was given'
"$cli" activity update a7 --title Renamed --detail ''
expect_request '{"action":"update","detail":"","id":"a7","title":"Renamed"}' 'an empty detail clears it'
"$cli" activity finish a7
expect_request '{"action":"finish","failed":false,"id":"a7"}' 'a plain finish'
"$cli" activity finish a7 --failed --detail 'Exit status 2'
expect_request '{"action":"finish","detail":"Exit status 2","failed":true,"id":"a7"}' 'a failed finish'

QS_REPLY='{"ok":true,"activities":[{"id":"a7","title":"Build site","progress":55}]}'
[[ $("$cli" activity list | jq -c '.[0].id') == '"a7"' ]] || fail 'list did not print the activities'

# A refusal is the shell's own sentence; an unreachable shell says so.
QS_REPLY='{"ok":false,"error":"no such activity"}'
refused "$cli" activity update ghost --progress 1
[[ $status == 1 && $(< "$test_root/err") == 'blankweave: no such activity' ]] || fail "refusal: $status $(< "$test_root/err")"
QS_REPLY=
refused "$cli" activity start Offline
[[ $status == 1 && ! -s $test_root/out && $(< "$test_root/err") == *'could not reach the desktop shell'* ]] \
    || fail "unreachable shell: $status $(< "$test_root/err")"
QS_REPLY='not json'
refused "$cli" activity list
[[ $status == 1 ]] || fail 'a malformed reply was accepted'

# Bad input never reaches the shell.
QS_REPLY='{"ok":true,"id":"a7"}'
: > "$QS_LOG"
for arguments in 'start' 'start x --progress 101' 'start x --progress half' 'start x --pid 0' 'start x --timeout -5' \
    'update a7' 'update' 'finish' 'run' 'run --title Empty --'; do
    # shellcheck disable=SC2086 # each entry is a deliberate argument list
    refused "$cli" activity $arguments
    [[ $status != 0 ]] || fail "accepted: activity $arguments"
done
[[ ! -s $QS_LOG ]] || fail "bad input reached the shell: $(< "$QS_LOG")"
refused "$cli" activity erase
[[ $status == 2 && $(< "$test_root/err") == *'did you mean'* ]] || fail 'an unknown subcommand was not explained'
[[ $("$cli" help activity) == *'blankweave activity run [--title <text>] -- <command>'* ]] || fail 'help does not show run'
[[ $("$cli" activity) == 'Usage: blankweave activity start'* ]] || fail 'a bare command does not show usage'
[[ $("$cli" activity run --help) == 'Usage: blankweave activity start'* ]] || fail '--help after a subcommand does not show usage'

# run owns the activity with its own process and reports the command's result.
: > "$QS_LOG"
status=0
output=$("$cli" activity run -- sh -c 'echo out; echo err >&2; exit 4' 2> "$test_root/err") || status=$?
[[ $status == 4 && $output == out && $(< "$test_root/err") == err ]] || fail "run: $status '$output' '$(< "$test_root/err")'"
[[ $(wc -l < "$QS_LOG") == 2 ]] || fail "run made $(wc -l < "$QS_LOG") requests"
first=$(head -n 1 "$QS_LOG" | sed 's/^.* call blankweave activity //')
[[ $(jq -c '{action, title, owned: (.pid > 1)}' <<< "$first") == '{"action":"start","title":"sh -c echo out; echo err >&2; exit 4","owned":true}' ]] \
    || fail "run start: $first"
expect_request '{"action":"finish","detail":"Exit status 4","failed":true,"id":"a7","title":"sh -c echo out; echo err >&2; exit 4"}' 'a failed run'
"$cli" activity run --title 'Unit tests' -- true
expect_request '{"action":"finish","failed":false,"id":"a7","title":"Unit tests"}' 'a successful run'
# Options after the command belong to the command.
[[ $("$cli" activity run -- printf '%s|' --title --failed) == '--title|--failed|' ]] || fail 'run consumed options meant for the command'

# A command that cannot start is reported, and a signal becomes 128 + n.
refused "$cli" activity run -- "$test_root/missing-command"
[[ $status == 127 ]] || fail "a missing command returned $status"
expect_request '{"action":"finish","detail":"Could not start","failed":true,"id":"a7","title":"'"$test_root"'/missing-command"}' 'a command that cannot start'
refused "$cli" activity run -- sh -c 'kill -TERM $$'
[[ $status == 143 ]] || fail "a signalled command returned $status"

# Without a shell the command still runs, silently, with its own status.
QS_REPLY=
status=0
output=$("$cli" activity run -- sh -c 'echo still; exit 6' 2> "$test_root/err") || status=$?
[[ $status == 6 && $output == still && ! -s $test_root/err ]] || fail "run without a shell: $status '$output' '$(< "$test_root/err")'"

# Before the helper is deployed, the command says how to get it.
mv "$HOME/.local/share/blankweave/shell/activity.py" "$test_root/"
refused "$cli" activity list
[[ $status != 0 && $(< "$test_root/err") == *'blankweave update --reapply'* ]] || fail 'a missing helper was not explained'
printf 'Activity command tests passed.\n'
