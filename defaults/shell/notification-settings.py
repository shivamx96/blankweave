#!/usr/bin/env python3
"""Persistent notification policy shared by Settings and the desktop bar.

The shell shows notifications itself. This helper is the only writer of the
saved preferences and of the session's pause state, which the shell follows.
"""
from runtime_paths import runtime_path
import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from settings_support import file_refusal, atomic, check_revision, cli, config_home, digest, locked, read, restore, run

PATH = config_home() / 'blankweave/notifications.json'
STATE = runtime_path('notifications-state.json')
SHELL = Path(os.environ.get('XDG_DATA_HOME') or Path.home() / '.local/share') / 'blankweave/quickshell'
DEFAULT = dict(manual=False, schedule=False, start='22:00', end='08:00', blocked=[])


def policy():
    value = json.loads(read(PATH) or json.dumps(DEFAULT))
    if set(value) != set(DEFAULT) or any(type(value[k]) is not bool for k in ['manual', 'schedule']):
        raise ValueError('Invalid notification preferences.')
    for key in ['start', 'end']:
        if not isinstance(value[key], str) or not re.fullmatch(r'(?:[01][0-9]|2[0-3]):[0-5][0-9]', value[key]):
            raise ValueError('Use a time between 00:00 and 23:59.')
    if value['start'] == value['end']: raise ValueError('Quiet hours must have different start and end times.')
    if not isinstance(value['blocked'], list) or any(not valid_app(a) for a in value['blocked']):
        raise ValueError('Unsupported notification application name.')
    return value


def valid_app(name):
    return isinstance(name, str) and 0 < len(name) <= 200 and not any(c in name for c in '\n\r\t"\\')


def quiet(value, now=None):
    minute = (now or datetime.datetime.now()).strftime('%H:%M')
    start, end = value['start'], value['end']
    return value['schedule'] and (start <= minute < end if start < end else minute >= start or minute < end)


def ledger():
    """This login's pause state, or None before its first change.

    The shell is the notification daemon and follows this file, so the saved
    value is the actual one. It lives in the runtime directory: a shell restart
    keeps Do Not Disturb, and a new login starts from the saved preference.
    """
    raw = read(STATE)
    if raw is None: return None
    state = json.loads(raw)
    if not isinstance(state, dict) or set(state) != {'paused', 'quiet', 'owned'} or any(type(v) is not bool for v in state.values()):
        raise ValueError('Invalid notification session state.')
    return state


def seen_apps():
    """Application names the shell has shown; empty while it is not running."""
    try:
        names = json.loads(run(['qs', 'ipc', '-n', '-p', str(SHELL), 'call', 'blankweave', 'notificationApps'], timeout=3))
    except (ValueError, OSError, subprocess.SubprocessError):
        return []
    return [name for name in names if valid_app(name)] if isinstance(names, list) else []


def transition(state, actual, period):
    state = dict(state)
    wanted = actual
    if period and not state['quiet'] and not actual:
        wanted = True
        state['owned'] = True
    elif not period and state['quiet'] and state['owned']:
        wanted = False
        state['owned'] = False
    state.update(paused=wanted, quiet=period)
    return state


def reconcile(value):
    old = read(STATE)
    # Restore saved manual Do Not Disturb once per login, never enforce it again.
    state = ledger() or dict(paused=value['manual'], quiet=False, owned=False)
    state = transition(state, state['paused'], quiet(value))
    written = json.dumps(state) + '\n'
    if old != written: atomic(STATE, written)


def status():
    value = policy()
    state = ledger()
    apps = sorted(set(a for a in seen_apps() + value['blocked'] if valid_app(a)), key=str.casefold)
    return dict(revision=digest([read(PATH), read(STATE)]), policy=value,
                paused=bool(state and state['paused']), quiet=quiet(value), apps=apps,
                writable=not PATH.is_symlink() and not STATE.is_symlink())


def apply(request):
    with locked('notifications'):
        current = status()
        check_revision(request, current)
        if not current['writable']: raise file_refusal('Notification preferences are symlinked; edit their source.', PATH)
        value = dict(current['policy'])
        old_state = read(STATE)
        state = ledger() or dict(paused=current['paused'], quiet=current['quiet'], owned=False)
        # Before the first change of a login nothing is paused, whatever was saved.
        if old_state is None: value['manual'] = current['paused']
        action = request.get('action')
        if action == 'manual' and type(request.get('value')) is bool: value['manual'] = request['value']
        elif action == 'schedule':
            value.update(schedule=request.get('enabled'), start=request.get('start'), end=request.get('end'))
        elif action == 'app' and valid_app(request.get('app')) and type(request.get('blocked')) is bool:
            app = request['app']
            if app not in current['apps']: raise ValueError('Application is no longer in notification history.')
            value['blocked'] = sorted((set(value['blocked']) | {app}) if request['blocked'] else (set(value['blocked']) - {app}))
        else: raise ValueError('Invalid notification request.')
        # Validate the entire candidate before touching any file.
        old = read(PATH)
        written = json.dumps(value, indent=2) + '\n'
        validate(value)
        if action == 'manual':
            state.update(paused=value['manual'], quiet=quiet(value), owned=False)
        elif action == 'schedule':
            state = transition(state, current['paused'], quiet(value))
        else:
            state['paused'] = current['paused']
        written_state = json.dumps(state) + '\n'
        try:
            atomic(PATH, written)
            atomic(STATE, written_state)
        except Exception:
            restore(PATH, old, written); restore(STATE, old_state, written_state)
            raise


def validate(value):
    if type(value['schedule']) is not bool: raise ValueError('Invalid quiet-hours state.')
    for key in ['start', 'end']:
        if not isinstance(value[key], str) or not re.fullmatch(r'(?:[01][0-9]|2[0-3]):[0-5][0-9]', value[key]):
            raise ValueError('Use HH:MM in 24-hour time.')
    if value['start'] == value['end']: raise ValueError('Quiet hours need different start and end times.')


if __name__ == '__main__':
    if sys.argv[1:] in [['tick'], ['toggle']]:
        try:
            if sys.argv[1] == 'toggle':
                state = status()
                apply(dict(revision=state['revision'], action='manual', value=not state['paused']))
            elif PATH.exists():
                with locked('notifications'): reconcile(policy())
        except Exception as error:
            print(str(error), file=sys.stderr); sys.exit(1)
    else: cli(status, apply)
