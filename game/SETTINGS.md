# Settings reference

The in-game settings menu has six tabs. Switch with the tab buttons,
Page Up/Page Down or controller LB/RB. Controller names follow the game's
Xbox-style labels and may differ on your device.

| Tab | Available options |
| --- | --- |
| Gameplay | Damage mode, Easy/Normal/Hard difficulty, speedrun timer, skip intro, toggle sneak/run instead of holding |
| Controls | Mouse sensitivity, inverted Y look, controller look speed, mouse smoothing, vibration and keyboard/mouse rebinding |
| Video | Fullscreen, V-sync, FPS limit/counter, render scale, brightness, field of view and particles |
| Audio | Separate master, effects, ambience and voice volumes |
| HUD | Crosshair, HUD scale/opacity, presence bar, damage numbers/vignette, subtitles/size, captions and sound direction indicator |
| Accessibility | Camera shake, no flashing, head bob, landing dip, floor hint glow, skip jumpscare, assist mode and hard mode |

## Gameplay and comfort

**No Damage is not invincibility.** It disables health/dagger combat mode;
a Listener catch still returns the player to a checkpoint. Damage mode enables
health and daggers instead. Difficulty and the assist/hard switches are linked;
hard mode takes priority if both switches are enabled.

Subtitles and important-sound captions are separate options. The direction
indicator and floor hint glow provide additional visual information; they
do not remove the need to understand the game's sound/echo mechanics.

Camera shake, head bob and landing dip have separate controls. "No flashing"
suppresses selected scripted/combat flashes, not every change in brightness.
"Skip the jump scare" does not turn off every horror effect. Cave echoes,
menu rings and other visual/audio effects remain; these options are not a
guarantee that every effect will be comfortable for every player.

## Applying, saving and resetting

Option changes apply live. The menu saves after a short idle delay and when
closed; key rebinding saves separately. A disk-write failure is logged but
does not undo the live choice, so it may be lost after restarting.
See [save ownership](SAVE_FORMAT.md) for the files and compatibility rules.

**RESET TO DEFAULTS** resets options while retaining the warning acknowledgment.
It does not reset remapped keys or delete checkpoint/record files. Use
**Reset keys to default** in Controls for the input mappings. For default
bindings and rebind cancellation/limitations, see the
[existing controls reference](../DESIGN).

In Web exports, the menu disables desktop fullscreen and V-sync options; use
the browser's fullscreen control. Desktop window settings are also skipped by
the headless test runner, so passing those tests does not verify real window
behavior. See the [test-maintenance guide](tests/README.md) for other limits.

Implementation: [menu_settings.gd](scripts/menu_settings.gd) builds the tabs;
[settings.gd](scripts/settings.gd) owns option defaults/application, and
[ui_style.gd](scripts/ui_style.gd) owns remapped key persistence.
