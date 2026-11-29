# HackHaven

Our Hack Club Haven game jam - Princeton entry: **ECHO**, a first-person stealth-horror game built in Godot 4 where the only way to see is to make noise.
Thank you to Hack Club Princeton for hosting us! :D

**Asset list: [ASSETS.md](ASSETS.md)**
**Design doc: [DESIGN](DESIGN)**

AI was used for some (minimal) GD-Script code debugging, organize

## Open and run

The Godot project lives in `game`, not the repository root. Use Godot 4.7
(the version declared in `game/project.godot`) and import that file in the
Godot project manager. Let the initial asset import finish, then press **F6**
to run the current scene or **F5** to run the game from `scenes/main.tscn`.

From a terminal at the repository root:

```powershell
$godot = 'D:\Tools\Godot\Godot.exe' # Replace with your Godot executable.
& $godot --editor --path .\game
```

To launch the game directly, omit `--editor`.
For the available options, comfort controls and distinct option/key resets,
see the [settings reference](game/SETTINGS.md).

## Regression checks

Install Python 3 and use the existing isolated runner:

```powershell
python .\game\tests\run_checks.py $godot
```

On Linux, the equivalent command is
`python3 game/tests/run_checks.py /path/to/godot`. The executable argument is
optional if `godot` is on `PATH`.

The runner imports a temporary project copy, isolates its save/settings data,
and runs gameplay, both-level scene smoke, jumpscare, dialogue and audio
checks. It removes the copy afterward. **Do not run the save-writing Godot
checks directly against your normal project/user-data directory.**

To place temporary verification files on a specific Windows drive, set
`TEMP` and `TMP` to an existing directory before running the command:

```powershell
$env:TEMP = 'D:\Temp'
$env:TMP = 'D:\Temp'
$env:PYTHONDONTWRITEBYTECODE = '1'
python .\game\tests\run_checks.py $godot
```

The runner's own Python unit tests do not require launching Godot:

```powershell
python -m unittest discover -s .\game\tests -p test_run_checks.py
```

A nonzero exit or `SCRIPT ERROR:` fails verification. Some regression fixtures
deliberately log ordinary `ERROR:` or warning diagnostics for unreadable
records, blocked save paths and navigation timeout; check the suite's failure
counts and runner result rather than treating those expected messages as a
successful or failed run by themselves.

Before changing checkpoint fields or level pickup paths, read the
[save compatibility notes](game/SAVE_FORMAT.md).
For scene/autoload responsibilities and reload boundaries, read the
[runtime ownership guide](game/ARCHITECTURE.md).
For choosing a suite and adding regression fixtures, see the
[test-maintenance guide](game/tests/README.md).
For procedural creature regeneration, see the
[Listener asset-tool workflow](assets/listener/README.md).

## Web export

Install the export templates matching your Godot editor version. The checked-in
`Web` preset uses the custom `game/web/shell.html` and exports to the repository's
`build/web/index.html` by default. Generated exports are ignored by Git.

From the repository root, using the `$godot` executable defined above:

```powershell
New-Item -ItemType Directory -Force .\build\web | Out-Null
& $godot --headless --path .\game --export-release Web
```

To keep output elsewhere, create that output directory first and pass an
absolute HTML filename after `Web`, for example `D:\Temp\ECHO-Web\index.html`.
Keep all generated files together, not just `index.html`.

Serve the export over HTTP instead of opening it as a `file://` page:

```powershell
python -m http.server 8000 --bind 127.0.0.1 --directory .\build\web
```

Open `http://127.0.0.1:8000/` and click into the game to let the browser capture
the pointer. Stop the local server with Ctrl+C when finished. This preset
disables Web threading; changing that option may require corresponding hosting
configuration. Do not assume a local preview reproduces every deployment's
browser or server behavior.
