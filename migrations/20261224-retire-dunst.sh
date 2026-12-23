#!/usr/bin/env bash
# Notifications moved from Dunst into the shell. Dunst itself stays installed,
# because Blankweave never removes a package, so make sure it cannot take the
# notification name back from the shell.
set -euo pipefail

config=${XDG_CONFIG_HOME:-$HOME/.config}
data=${XDG_DATA_HOME:-$HOME/.local/share}/blankweave
managed=false

# Only the exact symlinks installed by Blankweave are ours, even if dangling.
# A personal dunstrc, a foreign link, and the override file all stay.
if [[ -L $config/dunst/dunstrc && $(readlink -- "$config/dunst/dunstrc") == "$data/dunst/dunstrc" ]]; then
    rm -- "$config/dunst/dunstrc"
    managed=true
fi
snippet=$config/dunst/dunstrc.d/99-blankweave-user.conf
if [[ -L $snippet && $(readlink -- "$snippet") == "$config/blankweave/overrides/dunst.conf" ]]; then
    rm -- "$snippet"
fi
# The generated mute rules; muting now lives in notifications.json alone.
rules=$config/dunst/dunstrc.d/90-blankweave-notifications.conf
if [[ -f $rules && ! -L $rules ]] \
    && [[ $(head -n 1 -- "$rules") == '# Managed by Blankweave notification settings.' ]]; then
    rm -- "$rules"
fi
rmdir -- "$config/dunst/dunstrc.d" "$config/dunst" 2> /dev/null || true

# A desktop that ran Blankweave's own Dunst configuration hands notifications
# to the shell. Dunst's unit is started by the session bus on demand, so mask
# it for this user; `systemctl --user unmask dunst.service` undoes that. A
# desktop with a personal dunstrc is left alone: there Dunst keeps the name.
[[ $managed == true ]] || exit 0
mask=$config/systemd/user/dunst.service
if [[ ! -e $mask && ! -L $mask ]]; then
    mkdir -p -- "$(dirname -- "$mask")"
    ln -s /dev/null "$mask"
fi

# Hand over now rather than at the next sign-in, so Do Not Disturb is never
# shown as on while the old daemon is still the one drawing. Only in the
# account's own session: an isolated HOME is a test or a sandbox, and must
# never reach a running desktop.
uid=$(id -u)
account_home=$(getent passwd "$uid" | cut -d: -f6)
if [[ -n $account_home && $HOME == "$account_home" && -d /run/user/$uid ]]; then
    XDG_RUNTIME_DIR=/run/user/$uid systemctl --user daemon-reload 2> /dev/null || true
    pkill -u "$uid" -x dunst 2> /dev/null || true
fi
