import datetime
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

SHELL = Path(__file__).resolve().parents[1] / 'defaults/shell'
sys.path.insert(0, str(SHELL))


class Notifications(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.env = patch.dict(os.environ, XDG_CONFIG_HOME=self.tmp.name, XDG_CONFIG_DIRS=self.tmp.name, XDG_RUNTIME_DIR=self.tmp.name)
        self.env.start(); self.addCleanup(self.env.stop)
        spec = importlib.util.spec_from_file_location('notifications', SHELL / 'notification-settings.py')
        self.module = importlib.util.module_from_spec(spec); spec.loader.exec_module(self.module)
        self.apps = ['Mail [Work]']
        self.calls = []
        def command(args, **kwargs):
            # The only command left is the read-only question to the shell.
            self.calls.append(args)
            if self.apps is None: raise ValueError('No running shell')
            return json.dumps(self.apps)
        self.mock = patch.object(self.module, 'run', command); self.mock.start(); self.addCleanup(self.mock.stop)

    @property
    def paused(self):
        # What the shell follows: this login's pause state.
        return self.module.STATE.exists() and json.loads(self.module.STATE.read_text())['paused']

    def apply(self, **request):
        self.module.apply(dict(revision=self.module.status()['revision'], **request))

    def test_overnight_boundaries(self):
        value = dict(self.module.DEFAULT, schedule=True)
        for hour, minute, expected in [(21,59,False),(22,0,True),(7,59,True),(8,0,False)]:
            self.assertEqual(self.module.quiet(value, datetime.datetime(2026,1,1,hour,minute)), expected)
        value.update(start='09:00',end='17:00')
        self.assertTrue(self.module.quiet(value,datetime.datetime(2026,1,1,12)))

    def test_manual_muting_and_stale_revision(self):
        stale = self.module.status()['revision']
        self.assertFalse(self.module.status()['paused'])
        self.apply(action='manual', value=True)
        self.assertTrue(self.paused)
        self.assertTrue(self.module.status()['paused'])
        with self.assertRaises(ValueError): self.module.apply(dict(revision=stale, action='manual', value=False))
        self.apply(action='app', app='Mail [Work]', blocked=True)
        self.assertEqual(self.module.policy()['blocked'], ['Mail [Work]'])
        self.apply(action='app', app='Mail [Work]', blocked=False)
        self.assertEqual(self.module.policy()['blocked'], [])
        with self.assertRaises(ValueError): self.apply(action='app', app='Never seen', blocked=True)

    def test_shell_is_asked_read_only_and_may_be_absent(self):
        self.assertEqual(self.module.status()['apps'], ['Mail [Work]'])
        self.assertEqual(self.calls[-1][:2] + self.calls[-1][-3:], ['qs', 'ipc', 'call', 'blankweave', 'notificationApps'])
        self.apply(action='app', app='Mail [Work]', blocked=True)
        self.apps = None
        # A muted application stays listed, and can be unmuted, with no shell.
        self.assertEqual(self.module.status()['apps'], ['Mail [Work]'])
        self.apply(action='app', app='Mail [Work]', blocked=False)
        self.assertEqual(self.module.status()['apps'], [])
        self.apps = ['ok', 'bad\nname', 7]
        self.assertEqual(self.module.status()['apps'], ['ok'])
        self.assertTrue(all(call[0] == 'qs' for call in self.calls))

    def test_invalid_schedule_writes_nothing(self):
        self.apply(action='manual', value=True)
        before = self.module.PATH.read_bytes(), self.module.STATE.read_bytes()
        with self.assertRaises(ValueError): self.apply(action='schedule', enabled=True, start='25:00', end='08:00')
        with self.assertRaises(ValueError): self.apply(action='schedule', enabled=True, start='08:00', end='08:00')
        self.assertEqual(before, (self.module.PATH.read_bytes(), self.module.STATE.read_bytes()))
        self.assertTrue(self.paused)

    def test_symlinked_preferences_are_refused(self):
        personal = Path(self.tmp.name) / 'elsewhere.json'
        self.apply(action='manual', value=True)
        personal.write_text(self.module.PATH.read_text())
        self.module.PATH.unlink(); self.module.PATH.symlink_to(personal)
        self.assertFalse(self.module.status()['writable'])
        with self.assertRaises(ValueError): self.apply(action='manual', value=False)
        self.assertTrue(json.loads(personal.read_text())['manual'])

    def tick(self, active):
        with patch.object(self.module, 'quiet', return_value=active):
            self.module.reconcile(self.module.policy())

    def test_app_edit_preserves_pause(self):
        self.apply(action='manual', value=True)
        self.apply(action='app', app='Mail [Work]', blocked=True)
        self.assertTrue(self.paused)
        self.tick(False)
        self.assertTrue(self.paused)

    def test_toggle_uses_actual_state_in_both_directions(self):
        for expected in [True, False, True]:
            state = self.module.status()
            self.module.apply(dict(revision=state['revision'], action='manual', value=not state['paused']))
            self.assertEqual(self.paused, expected)
            self.assertEqual(self.module.policy()['manual'], expected)

    def test_schedule_releases_only_its_own_pause(self):
        self.apply(action='manual', value=False)
        self.tick(True)
        self.assertTrue(self.paused)
        self.tick(False)
        self.assertFalse(self.paused)
        self.apply(action='manual', value=True)
        self.tick(False)
        self.tick(True)
        self.tick(False)
        self.assertTrue(self.paused)

    def test_manual_resume_overrides_current_window_not_next_window(self):
        self.apply(action='manual', value=False)
        self.tick(True)
        with patch.object(self.module, 'quiet', return_value=True):
            self.apply(action='manual', value=False)
        self.tick(True)
        self.tick(True)
        self.assertFalse(self.paused)
        self.tick(False)
        self.tick(True)
        self.assertTrue(self.paused)

    def test_schedule_disable_releases_its_pause(self):
        self.apply(action='manual', value=False)
        self.tick(True)
        self.assertTrue(self.paused)
        with patch.object(self.module, 'quiet', side_effect=[True, True, False]):
            self.apply(action='schedule', enabled=False, start='22:00', end='08:00')
        self.assertFalse(self.paused)

    def test_session_restore_and_failed_state_write_rollback(self):
        self.apply(action='manual', value=True)
        # A new login: the runtime ledger is gone, the saved preference is not.
        self.module.STATE.unlink()
        self.assertFalse(self.module.status()['paused'])
        self.tick(False)
        self.assertTrue(self.paused)
        self.tick(False)
        self.assertTrue(self.paused)
        before = self.module.PATH.read_bytes(), self.module.STATE.read_bytes()
        original = self.module.atomic
        def write(path, text):
            if path == self.module.STATE: raise OSError('Session state unavailable')
            original(path, text)
        with patch.object(self.module, 'atomic', side_effect=write):
            with self.assertRaises(OSError): self.apply(action='manual', value=False)
        self.assertTrue(self.paused)
        self.assertEqual(before, (self.module.PATH.read_bytes(), self.module.STATE.read_bytes()))

    def test_tick_never_rewrites_an_unchanged_ledger(self):
        self.apply(action='manual', value=False)
        self.tick(False)
        stamp = self.module.STATE.stat().st_mtime_ns
        self.tick(False)
        self.assertEqual(stamp, self.module.STATE.stat().st_mtime_ns)


if __name__ == '__main__': unittest.main()
