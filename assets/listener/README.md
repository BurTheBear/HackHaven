
# Listener asset tooling

These scripts run inside Blender's Python environment (`bpy`), not ordinary
`python`. Use a Blender version supporting the glTF/NLA export options used by
the scripts; the repository does not pin an exact Blender version.

## Regeneration

**Work on a scratch copy of this folder first.** Output paths are derived from
each script's location, so changing the shell's current directory does not
redirect output. The scripts overwrite the adjacent blend, GLB, texture and
preview files. `build_listener.py` also clears the active Blender scene.
Blender may keep numbered backups such as `Listener.blend1` when those source
files are saved, depending on its save-version preferences. Git ignores these
local backups, not the authoritative `.blend` files; do not substitute a backup
for a reviewed source/export update.

From the repository root, with Blender available on `PATH`:

```powershell
blender --background --factory-startup --python-exit-code 1 --python .\assets\listener\build_listener.py
blender --background --factory-startup --python-exit-code 1 --python .\assets\listener\finalize.py
```

For a scratch copy on another drive, replace each script path with its absolute
path in that copy. Keep `echo_world.py` beside `finalize.py` and `render_echo.py`
so their local imports work. Do not run both stages concurrently: finalization
opens the blend produced by the build.

| Stage | Inputs | Outputs |
| --- | --- | --- |
| `build_listener.py` | Procedural geometry/material/rig definitions | `Listener.blend`, `Listener.glb`, albedo atlas, manifest and beauty/front/back/side previews |
| `finalize.py` | Adjacent `Listener.blend` | Normal atlas, full and Web GLBs, updated blend and echo preview |
| `render_echo.py` | Adjacent `Listener.blend` | Echo preview only; it does not save the preview material back into the blend |

Finalization exports the Web mesh with a temporary decimation modifier and
removes it before saving the source blend. Review the resulting silhouette,
animations and texture mapping before replacing committed assets or copying
them into the game.

## Echo preview

`finalize.py` and `render_echo.py` use the same node-based black world for echo
previews. Setting only `World.color` does not darken a world with shader nodes.
The source blend and GLB are saved before preview-only world changes.

To refresh only the echo preview:

```powershell
blender --background --factory-startup --python-exit-code 1 --python .\assets\listener\render_echo.py
```

## Regression check

Run the background regression with Blender:
`blender --background --factory-startup --python-exit-code 1 --python assets/listener/test_echo_world.py`

`--python-exit-code 1` makes Python failures fail the command instead of leaving
a success-looking Blender process result. This check exercises the shared world
setup; it is not a full visual or rig-quality audit. The game's Godot regression
runner is separate; see the [root quickstart](../../README.md).
