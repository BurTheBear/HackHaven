"""Run ECHO checks in a temporary copy with per-run Godot user data.
Usage: python3 game/tests/run_checks.py /path/to/godot
Windows/Linux data roots are temporary; other platforms use a unique project name.
Project configuration retains Godot's UTF-8 encoding regardless of system locale.
Runs gameplay, scene, jumpscare, dialogue, and audio regression checks.
Script runtime errors fail verification even when Godot exits successfully.
Runner unit checks: python3 -m unittest discover -s game/tests -p test_run_checks.py
"""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

game = Path(__file__).resolve().parents[1]
godot = sys.argv[1] if len(sys.argv) > 1 else shutil.which('godot')
if not godot:
    raise SystemExit('Pass your Godot executable as the first argument.')


def run_godot(arguments, environment):
    result = subprocess.run([godot, *arguments], env=environment,
                            capture_output=True, text=True, encoding='utf-8')
    print(result.stdout, end='')
    print(result.stderr, end='', file=sys.stderr)
    result.check_returncode()
    if 'SCRIPT ERROR:' in result.stdout or 'SCRIPT ERROR:' in result.stderr:
        raise RuntimeError('Godot reported script errors: ' + ' '.join(arguments))


with tempfile.TemporaryDirectory(prefix='echo-checks-') as directory:
    project = Path(directory) / 'game'
    shutil.copytree(game, project, ignore=shutil.ignore_patterns('.godot', '*.tmp', '__pycache__'))
    config = project / 'project.godot'
    name = f'ECHO Verification {Path(directory).name}'
    config.write_text(config.read_text(encoding='utf-8').replace('config/name="ECHO"', f'config/name="{name}"')
                      + '\n[editor]\nimport/use_multiple_threads=false\n', encoding='utf-8')
    environment = os.environ.copy()
    environment['APPDATA'] = str(Path(directory) / 'userdata')
    environment['XDG_DATA_HOME'] = environment['APPDATA']
    run_godot(['--headless', '--editor', '--path', str(project), '--import'], environment)
    for script in ('gameplay_checks.gd', 'scene_smoke.gd', 'jumpscare_checks.gd', 'dialogue_checks.gd', 'audio_checks.gd'):
        run_godot(['--headless', '--path', str(project), '--script', 'res://tests/' + script], environment)
