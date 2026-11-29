# Runtime ownership

This describes the current Godot scene/script layout, not a proposed redesign.
Open `project.godot` as the project; `res://` paths resolve inside `game`.

## Persistent autoloads

The four autoloads registered in `project.godot` outlive a main-scene reload:

| Autoload | Source | Responsibility |
| --- | --- | --- |
| `Echo` | [echo_system.gd](scripts/echo_system.gd) | Ping/noise/lure signals, echo-slot timing and global shader parameters |
| `Game` | [game_state.gd](scripts/game_state.gd) | Run state, inventory/progress, checkpoint/record persistence and shared gameplay/UI signals |
| `Sfx` | [sfx.gd](scripts/sfx.gd) | Cached recordings/synthesis, playback helpers and sound-bank warming |
| `Settings` | [settings.gd](scripts/settings.gd) | Saved options, live application and the `changed` signal |

`ui_style.gd` is a shared `RefCounted` script, not a fifth autoload. It provides
menu styles/focus helpers and keyboard/mouse binding persistence. Read the
[save ownership and compatibility reference](SAVE_FORMAT.md) before changing
any of the four persistence files.

## Main scene and scene-local work

[main.tscn](scenes/main.tscn) contains `WorldEnvironment`, `Sun`, `Level`,
`Player` and `UI`. Its [main.gd](scripts/main.gd) orchestrates startup, level
selection, title/continue/restart actions and caught/won sequences.

The initial packed scene contains level one. `_load_level()` substitutes level
two when requested, retaining the child name `Level`. Startup then finds the
spawn, respawns the player, resets `Game`, clears `Echo`, connects run events
and creates a scene-local `Director` and optional `Cutscene`.

`auto_start` and `pending_continue` survive a reload in `Game`; `main.gd`
consumes them to start or resume without returning to the title. A continued
checkpoint is loaded after the new scene exists. Scene `_ready()` alone is
therefore not a persisted-pickup restoration boundary; use the checkpoint
signals described in the save reference.

| Scene-local source | Responsibility |
| --- | --- |
| [player.gd](scripts/player.gd) | Movement, camera/input, player actions and respawn |
| [listener.gd](scripts/listener.gd) | Listener behavior; subscribes to `Echo` ping/noise/lure and `Game` run events |
| [trigger.gd](scripts/trigger.gd) | Level interactions, pickups, checkpoints and discovery restoration |
| [level.gd](scripts/level.gd) | Prop loading, echo materials/arrows, daylight and cave particle effects |
| [director.gd](scripts/director.gd) | Scene-local tension, ambience/navigation helpers and false-scare coordination |
| [ui.gd](scripts/ui.gd) | HUD/dialogue and menu creation; reacts to `Game` and `Settings` signals |
| `menu_*.gd` | Individual title, pause, settings, credits and ending menus |
| [ui_cutscene.gd](scripts/ui_cutscene.gd) | Intro/scripted cutscene presentation, created by `main.gd` |

## Change boundaries

Use `Game`'s existing signals for shared run events instead of duplicating
inventory/progress in menus. Append new `Game.State` values rather than
inserting them between existing IDs. Keep scene-local node references scoped
to their scene lifetime; an autoload's lifetime does not make a referenced
player, menu or Listener survive a reload.

Echo visualization and hearing are separate from audible playback:
`Echo.make_noise()` emits a hearing event without lighting the cave, and
`Sfx` plays audio. When changing a sound-producing action, check its intended
visual/hearing/playback paths rather than assuming one API updates all three.

For adding focused regressions and understanding headless limits, see the
[test-maintenance guide](tests/README.md). For changing recordings, see the
[sound-bank integration guide](audio/freesound/README.md).
