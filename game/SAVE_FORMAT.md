# Save compatibility

ECHO uses Godot `ConfigFile` data under `user://`, not files inside the
checkout. Keep backups before changing schemas or testing against real saves.
Use the isolated runner described in the [contributor quickstart](../README.md)
for save-writing tests.

## Files and owners

| File | Owner | Purpose |
| --- | --- | --- |
| `save.cfg` | `scripts/game_state.gd` | Current checkpoint, `[save]` section |
| `echo.cfg` | `scripts/game_state.gd` | Best time (`[run]`) and rank records (`[ranks]`) |
| `settings.cfg` | `scripts/settings.gd` | Options, `[settings]` section |
| `keys.cfg` | `scripts/ui_style.gd` | Keyboard/mouse bindings, `[keys]` section |

Winning clears the current checkpoint, not the records or preferences.
Best-time and rank writers share `echo.cfg` and retain each other's sections.
Rank keys include both level and challenge, such as `L0_none` or `L1_no_ping`.

## Checkpoint loading

Call `Game.load_save()` after a run reset so omitted fields retain fresh-run
defaults. `has_save()` and loading share a preflight: level index must be a
supported integer, position a finite `Vector3`, and yaw a finite number in
radians. Older saves can omit level index (defaults to `0`) and yaw (defaults
to `0.0`). Invalid preflight data is rejected before saved fields mutate state.

The checkpoint stores inventory/capacity, ping upgrades, discovery lists/text,
pickup identities, statistics, elapsed time, zone, challenge and dagger
ownership. `pebbles` in the file is the checkpoint inventory, not necessarily
the live count after later pickups or throws.

`checkpoint_loaded` is emitted after fields and inventory are restored.
Level triggers use it to restore consumed pickups, read-log indicators and
checkpoint route order. Do not apply saved identities in trigger `_ready()`:
the main scene creates level nodes before resetting the previous run.

## Stable collectible identities

Crystal and pebble-pile dictionary keys are
`"<level_index>:<absolute scene node path>"`. Preserve collectible node names,
parents and level numbering when editing scenes; changing those paths can make
an old collected pickup appear new.

Crystals cannot be identified only by upgrade type: separate crystals can
grant the same upgrade. Saved pile identities must correspond to stones
already committed to checkpoint inventory. Catch/manual restart restores
post-checkpoint piles and removes their provisional identities, but must not
reopen checkpoint-committed piles.

Legacy saves without exact pickup dictionaries still load their saved
inventory/upgrades. Their consumed nodes cannot be reconstructed safely from
aggregate counts, so retain old pickup availability rather than guessing.
Logs/journals use their existing discovery indices; preserve those indices
when editing level content.

Checkpoint route order is recovered by matching the saved respawn position
to a checkpoint trigger. Changes to checkpoint positions or floor offsets
therefore also affect old-save route recovery.

## Preferences and write failures

Settings loading rejects incompatible property types and non-finite float
values, while continuing to load valid fields. Integer values are accepted
for float options. Legacy `reduce_shake` is migrated when `camera_shake` is
absent. Keyboard/mouse rebinding preserves controller bindings.
Binding code/button fields must be integers; malformed fields are skipped with
a warning. An entirely unusable nonempty binding list retains working bindings,
while an explicit empty list clears keyboard/mouse bindings.

Checkpoint, settings and key-binding saves return a success Boolean and log filesystem
failures. A failed checkpoint write still retains the in-memory respawn;
reaching it shows a persistence-warning subtitle. Failed settings writes
still apply the live options, and failed key-binding writes retain the live
input mapping. None of these cases guarantees persistence across
restarting the game.

Keep compatibility changes covered by the existing disposable
`tests/gameplay_checks.gd` fixtures, including continuation into newly created
nodes, missing legacy fields and blocked save paths.
