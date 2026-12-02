"""Identity and Mach-O address regressions for the application diagnostics."""

from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
import json
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch


loader = SourceFileLoader('app_session', str(Path(__file__).resolve().parents[2] / 'tools/app-session'))
session = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(session)
EXECUTABLE = '/Applications/Demo.app/Contents/MacOS/Demo'


class AppSessionTests(unittest.TestCase):
    def nested_session(self, scratch):
        profile = Path(scratch) / 'app.json'
        profile.write_text(json.dumps({
            'runtime': {'container': 'owned-app', 'environment': {'DISPLAY': ':177'}},
            'applications': {'desktop': 'nested'},
        }))
        return session.Session(profile)

    def test_nested_launch_reuses_the_app_without_host_desktop_commands(self):
        with tempfile.TemporaryDirectory() as scratch:
            subject = self.nested_session(scratch)
            expected = {'running': True, 'desktop': 'nested'}
            with patch.object(subject, 'current', return_value=(123, '/Applications/Demo.app/Contents/MacOS/Demo', '456')), \
                    patch.object(subject, 'status', return_value=expected), \
                    patch.object(session, 'output', side_effect=AssertionError('host desktop touched')), \
                    patch.object(session.subprocess, 'run') as reopen:
                self.assertEqual(subject.launch(None), expected)
            self.assertEqual(reopen.call_args.args[0][-3:], ['/usr/bin/open', '-a', '/Applications/Demo.app'])

    def test_hyprland_placement_requires_a_configured_workspace(self):
        with tempfile.TemporaryDirectory() as scratch:
            profile = Path(scratch) / 'app.json'
            settings = {'runtime': {'container': 'owned-app', 'environment': {}}, 'applications': {}}
            with patch.dict(session.os.environ, {'HYPRLAND_INSTANCE_SIGNATURE': 'owned'}), \
                    patch.object(session.shutil, 'which', return_value='/bin/hyprctl'):
                profile.write_text(json.dumps(settings))
                self.assertFalse(session.Session(profile).hyprland)
                settings['applications']['workspace'] = 'pomlet'
                profile.write_text(json.dumps(settings))
                self.assertTrue(session.Session(profile).hyprland)

    def test_user_bootstrap_preserves_uid_and_rejects_other_accounts(self):
        with tempfile.TemporaryDirectory() as scratch:
            subject = self.nested_session(scratch)
            subject.settings['user_bootstrap'] = True
            with patch.object(session, 'output', side_effect=['0\n', '0\n']):
                self.assertEqual(subject.user_bootstrap_uid(), 0)

            for effective, real in [('0\n', '501\n'), ('501\n', '501\n')]:
                with self.subTest(effective=effective, real=real), \
                        patch.object(session, 'output', side_effect=[effective, real]):
                    with self.assertRaisesRegex(RuntimeError, 'no UID change'):
                        subject.user_bootstrap_uid()

    def test_nested_status_lists_only_the_configured_x_display(self):
        with tempfile.TemporaryDirectory() as scratch:
            subject = self.nested_session(scratch)
            windows = [{'window': '0x123', 'size': [580, 672]}]
            listing = Mock(return_value=windows)
            info = {'State': {'Running': True}, 'HostConfig': {'NanoCpus': 2_000_000_000, 'Memory': 8 * 2**30}}
            with patch.object(subject, 'current', return_value=(123, '/Applications/Demo.app/Contents/MacOS/Demo', '456')), \
                    patch.object(subject, 'container_info', return_value=info), \
                    patch.object(Path, 'read_text', return_value='TracerPid:\t0\n'), \
                    patch.dict(session.sys.modules, {'app_x11': SimpleNamespace(list_windows=listing)}), \
                    patch.object(subject, 'clients', side_effect=AssertionError('host desktop touched')):
                result = subject.status()
            self.assertEqual(result['windows'], windows)
            self.assertEqual(result['display'], ':177')
            listing.assert_called_once_with('Demo', ':177')

    def test_unresponsive_display_does_not_report_the_app_as_stopped(self):
        with tempfile.TemporaryDirectory() as scratch:
            subject = self.nested_session(scratch)
            listing = Mock(side_effect=RuntimeError('X11 window observation timed out'))
            info = {'State': {'Running': True}, 'HostConfig': {'NanoCpus': 2_000_000_000, 'Memory': 8 * 2**30}}
            with patch.object(subject, 'current', return_value=(123, '/Applications/Demo.app/Contents/MacOS/Demo', '456')), \
                    patch.object(subject, 'container_info', return_value=info), \
                    patch.object(Path, 'read_text', return_value='TracerPid:\t0\n'), \
                    patch.dict(session.sys.modules, {'app_x11': SimpleNamespace(list_windows=listing)}):
                result = subject.status()
            self.assertTrue(result['running'])
            self.assertEqual(result['pid'], 123)
            self.assertEqual(result['starttime'], '456')
            self.assertEqual(result['window_observation_error'], 'X11 window observation timed out')

    def test_dev_profile_is_separate_from_fixture_fallback(self):
        with tempfile.TemporaryDirectory() as scratch:
            config = Path(scratch) / 'pomlet'
            config.mkdir()
            fixture = config / 'appkit-test.json'
            development = Path(scratch) / 'pomlet-dev' / 'app.json'
            fixture.write_text('{}')
            with patch.dict(session.os.environ, {'XDG_CONFIG_HOME': scratch}, clear=True):
                self.assertEqual(session.default_profile(), fixture)
                development.parent.mkdir()
                development.write_text('{}')
                self.assertEqual(session.default_profile(), development)
                development.unlink()
                development.mkdir()
                self.assertEqual(session.default_profile(), fixture)

    def test_explicit_profile_takes_precedence_over_the_default(self):
        with tempfile.TemporaryDirectory() as scratch:
            config = Path(scratch) / 'pomlet'
            config.mkdir()
            (config / 'appkit-test.json').write_text('{}')
            selected = Path(scratch) / 'explicit.json'
            with patch.dict(session.os.environ, {
                    'XDG_CONFIG_HOME': scratch, 'POMLET_TEST_PROFILE': str(selected)}, clear=True):
                self.assertEqual(session.default_profile(), selected)

    def test_identity_ignores_arguments_and_rejects_multiple_instances(self):
        with tempfile.TemporaryDirectory() as scratch:
            proc = Path(scratch)
            for pid, command in {
                11: b'/Applications/Demo.app/Contents/MacOS/Demo\0private-document\0',
                12: b'/usr/bin/editor\0/Applications/Demo.app/Contents/MacOS/Demo\0',
            }.items():
                (proc / str(pid)).mkdir()
                (proc / str(pid) / 'cmdline').write_bytes(command)
            self.assertEqual(session.find_app(EXECUTABLE, proc), (11, EXECUTABLE))
            (proc / '13').mkdir()
            (proc / '13' / 'cmdline').write_bytes(b'/Applications/Demo.app/Contents/MacOS/Demo\0')
            with self.assertRaisesRegex(RuntimeError, 'Multiple processes'):
                session.find_app(EXECUTABLE, proc)

    def test_the_app_in_another_container_is_not_a_candidate(self):
        with tempfile.TemporaryDirectory() as scratch:
            proc = Path(scratch)
            for pid, cgroup in {11: b'0::/machine/libpod-mine\n', 12: b'0::/machine/libpod-theirs\n'}.items():
                (proc / str(pid)).mkdir()
                (proc / str(pid) / 'cmdline').write_bytes(b'/Applications/Demo.app/Contents/MacOS/Demo\0')
                (proc / str(pid) / 'cgroup').write_bytes(cgroup)
            self.assertEqual(session.find_app(EXECUTABLE, proc, '0::/machine/libpod-mine\n')[0], 11)
            self.assertIsNone(session.find_app(EXECUTABLE, proc, '0::/machine/libpod-other\n'))

    def test_host_app_matches_an_unnormalized_server_prefix(self):
        with tempfile.TemporaryDirectory() as scratch:
            proc = Path(scratch) / 'proc'
            prefix = Path(scratch) / 'host' / 'prefix'
            prefix.mkdir(parents=True)
            for pid, parent, command in [(10, 1, f'darlingserver\0{scratch}/work/../host/prefix\0'.encode()),
                                         (11, 10, b'/Applications/Demo.app/Contents/MacOS/Demo\0')]:
                (proc / str(pid)).mkdir(parents=True)
                (proc / str(pid) / 'cmdline').write_bytes(command)
                (proc / str(pid) / 'stat').write_text(f'{pid} (mldr) S {parent} 0 0')
            (Path(scratch) / 'work').mkdir()
            self.assertEqual(session.find_app(EXECUTABLE, proc, prefix=prefix)[0], 11)
            self.assertIsNone(session.find_app(EXECUTABLE, proc, prefix=Path(scratch) / 'other'))

    def test_fat_slice_file_offsets_are_not_runtime_offsets(self):
        rows = [(0x70000000, 0x70001000, 0x4000, '/prefix/Library/Test'),
                (0x70001000, 0x70003000, 0x5000, '/prefix/Library/Test'),
                (0x60000000, 0x60001000, 0, '/different-image')]
        self.assertEqual(session.image_base(rows, '/prefix/Library/Test') + 0x1234, 0x70001234)

    def test_low_function_addresses_and_undefined_symbols(self):
        symbols = '''0000000000000200 g F __TEXT,__text _SCNetworkReachabilityGetFlags
0000000000000000         *UND* _SecItemAdd
0000000000001234 l F __TEXT,__text -[NSURLSessionTask resume]
'''
        self.assertEqual(session.resolve_probes(symbols, 0x70000000), {
            '_SCNetworkReachabilityGetFlags': 0x70000200,
            '-[NSURLSessionTask resume]': 0x70001234,
        })

    def test_profile_symbols_use_vm_slide_and_keep_objc_names(self):
        symbols = '''0000000100001234 g F __TEXT,__text _encode
0000000100002000 l F __TEXT,__text -[NSImage TIFFRepresentation]
0000000100003000 g O __DATA,__data _not_code
0000000000000000         *UND* _missing
'''
        headers = 'segname __TEXT\n vmaddr 0x100000000\n fileoff 16384\n'
        self.assertEqual(session.profile_symbols(symbols, headers, 0x70000000), [
            (0x70001234, '_encode'),
            (0x70002000, '-[NSImage TIFFRepresentation]'),
        ])

    def test_profile_rejects_missing_text_segment(self):
        with self.assertRaisesRegex(RuntimeError, '__TEXT'):
            session.profile_symbols('', 'segname __DATA\n vmaddr 0x1000', 0)


if __name__ == '__main__':
    unittest.main()
