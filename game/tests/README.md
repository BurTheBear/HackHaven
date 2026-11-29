# Regression test maintenance

For executable setup and safe invocation, use the root
[regression-check instructions](../../README.md#regression-checks).
Run commands from the repository root, not this directory.

## Choose the existing suite

| File | Responsibility |
| --- | --- |
| `gameplay_checks.gd` | Game state, input/settings, player/trigger behavior and persistence regressions |
| `scene_smoke.gd` | Instantiate both playable levels, exercise ping/whisper and simulate player physics |
| `jumpscare_checks.gd` | Attack/respawn lifecycle with the jumpscare enabled and skipped |
| `dialogue_checks.gd` | Subtitle/voice-log behavior and layout fixtures |
| `audio_checks.gd` | Sound-bank fallback order, independent stream wrappers, stand-ins and WAV loop bounds |
| `test_run_checks.py` | Runner isolation, configuration encoding, diagnostics, failure propagation and cleanup |

Prefer a focused case in the relevant existing suite. A new `.gd` file is
**not discovered automatically**: register it in the script tuple in
`run_checks.py` and update the expected invocation list in
`test_run_checks.py`. The runner imports once, then launches each registered
script in a separate Godot process.

## Build a lasting regression

The Godot suites extend `SceneTree` and defer their `run()` entry point.
Follow the local fixture and cleanup patterns. Use the real production
behavior and an assertion that would fail without the fix, rather than
checking a copied implementation.

Gameplay, dialogue and audio suites collect labeled failures with `check()`,
print a final summary and exit nonzero when failures exist. The scene smoke
and jumpscare checks also use assertions; the runner treats `SCRIPT ERROR:`
as failure even if Godot exits zero. Keep failure labels specific enough to
identify the scenario.

For scene/input fixtures, allow the appropriate process or physics frames
before observing deferred changes or overlap state. Release synthetic input,
free fixture nodes and restore shared state before the next scenario.
Persistence fixtures must use the disposable runner project, never a
contributor's normal save directory; see [save ownership](../SAVE_FORMAT.md).

## Verification boundaries

Python runner tests mock copying and Godot subprocess execution. They verify
the runner contract, not game behavior; gameplay changes still need the real
isolated Godot run.

The headless scene smoke test deliberately disables the UI's automatic
pointer-loss pause because it cannot lock a desktop pointer. A passing run
does not validate real pointer capture, physical-controller behavior,
browser export, audible mix quality or rendered visual polish. Check the
affected interactive behavior separately when a change depends on it.

Expected malformed-record or blocked-save diagnostics are deliberate
fixtures, not permission to ignore new errors. Inspect their labels and
suite summaries alongside the runner's exit status.
