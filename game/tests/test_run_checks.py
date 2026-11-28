from pathlib import Path
import io
import os
import runpy
import subprocess
import unittest
from unittest.mock import patch


RUNNER = Path(__file__).with_name('run_checks.py')


def copy_fixture(_source, destination, **_kwargs):
    destination.mkdir()
    (destination / 'project.godot').write_text('[application]\nconfig/name="ECHO"\n')


class RunChecksTests(unittest.TestCase):
    def test_preserves_utf8_configuration_on_legacy_locale(self):
        description = 'config/description="\u0441"\n'
        original_open = Path.open

        def copy_utf8_fixture(source, destination, **kwargs):
            copy_fixture(source, destination, **kwargs)
            with original_open(destination / 'project.godot', 'a', encoding='utf-8') as config:
                config.write(description)

        def legacy_open(path, mode='r', buffering=-1, encoding=None, errors=None, newline=None):
            if 'b' not in mode and encoding is None:
                encoding = 'cp1252'
            return original_open(path, mode, buffering, encoding, errors, newline)

        def run_fixture(command, **_kwargs):
            project = Path(command[command.index('--path') + 1])
            self.assertIn(description.rstrip().encode('utf-8'),
                          (project / 'project.godot').read_bytes().splitlines())
            return subprocess.CompletedProcess(command, 0, '', '')

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_utf8_fixture), \
                patch.object(Path, 'open', legacy_open), \
                patch('subprocess.run', side_effect=run_fixture):
            runpy.run_path(str(RUNNER))

    def test_runs_have_distinct_names_and_managed_user_data(self):
        environments = []
        names = []
        scripts = []
        original_environment = os.environ.copy()

        def run_fixture(command, **kwargs):
            environment = kwargs['env']
            environments.append(environment)
            if '--script' in command:
                scripts.append(command[command.index('--script') + 1])
            project = Path(command[command.index('--path') + 1])
            config = (project / 'project.godot').read_text()
            names.append(config.split('config/name="')[1].split('"')[0])
            self.assertIn('import/use_multiple_threads=false', config)
            userdata = Path(environment['APPDATA'])
            self.assertEqual(userdata.parent, project.parent)
            self.assertEqual(environment['XDG_DATA_HOME'], str(userdata))
            userdata.mkdir(exist_ok=True)
            (userdata / 'records.cfg').write_text('test fixture')
            return subprocess.CompletedProcess(command, 0, '', '')

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_fixture), \
                patch('subprocess.run', side_effect=run_fixture):
            runpy.run_path(str(RUNNER))
            runpy.run_path(str(RUNNER))

        self.assertEqual(len(environments), 12)
        self.assertEqual(scripts, [
            'res://tests/gameplay_checks.gd',
            'res://tests/scene_smoke.gd',
            'res://tests/jumpscare_checks.gd',
            'res://tests/dialogue_checks.gd',
            'res://tests/audio_checks.gd',
        ] * 2)
        self.assertEqual(len(set(names)), 2)
        for environment in environments:
            self.assertFalse(Path(environment['APPDATA']).exists())
        self.assertEqual(dict(os.environ), original_environment)

    def test_failed_check_still_cleans_user_data(self):
        user_directories = []

        def fail_check(command, **kwargs):
            userdata = Path(kwargs['env']['APPDATA'])
            userdata.mkdir(exist_ok=True)
            (userdata / 'records.cfg').write_text('test fixture')
            user_directories.append(userdata)
            if '--script' in command:
                raise subprocess.CalledProcessError(1, command)
            return subprocess.CompletedProcess(command, 0, '', '')

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_fixture), \
                patch('subprocess.run', side_effect=fail_check):
            with self.assertRaises(subprocess.CalledProcessError):
                runpy.run_path(str(RUNNER))

        self.assertEqual(len(user_directories), 2)
        self.assertTrue(all(not directory.exists() for directory in user_directories))

    def test_audio_failure_propagates_and_cleans_user_data(self):
        user_directories = []

        def fail_audio(command, **kwargs):
            userdata = Path(kwargs['env']['APPDATA'])
            userdata.mkdir(exist_ok=True)
            user_directories.append(userdata)
            if command[-1] == 'res://tests/audio_checks.gd':
                raise subprocess.CalledProcessError(1, command)
            return subprocess.CompletedProcess(command, 0, '', '')

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_fixture), \
                patch('subprocess.run', side_effect=fail_audio):
            with self.assertRaises(subprocess.CalledProcessError):
                runpy.run_path(str(RUNNER))

        self.assertEqual(len(user_directories), 6)
        self.assertTrue(all(not directory.exists() for directory in user_directories))

    def test_zero_exit_script_error_fails_and_preserves_diagnostics(self):
        stderr = io.StringIO()
        directories = []

        def runtime_error(command, **kwargs):
            directories.append(Path(kwargs['env']['APPDATA']).parent)
            diagnostic = 'SCRIPT ERROR: Invalid call.\n' if '--script' in command else ''
            return subprocess.CompletedProcess(command, 0, '', diagnostic)

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_fixture), \
                patch('subprocess.run', side_effect=runtime_error), \
                patch('sys.stderr', stderr):
            with self.assertRaisesRegex(RuntimeError, 'Godot reported script errors'):
                runpy.run_path(str(RUNNER))

        self.assertIn('SCRIPT ERROR: Invalid call.', stderr.getvalue())
        self.assertEqual(len(directories), 2)
        self.assertTrue(all(not directory.exists() for directory in directories))

    def test_nonzero_exit_preserves_stdout_and_stderr(self):
        stdout = io.StringIO()
        stderr = io.StringIO()

        def failed_import(command, **_kwargs):
            return subprocess.CompletedProcess(command, 1, 'Import started\n', 'Import failed\n')

        with patch('sys.argv', ['run_checks.py', 'fake-godot']), \
                patch('shutil.copytree', side_effect=copy_fixture), \
                patch('subprocess.run', side_effect=failed_import), \
                patch('sys.stdout', stdout), patch('sys.stderr', stderr):
            with self.assertRaises(subprocess.CalledProcessError):
                runpy.run_path(str(RUNNER))

        self.assertIn('Import started', stdout.getvalue())
        self.assertIn('Import failed', stderr.getvalue())


if __name__ == '__main__':
    unittest.main()
