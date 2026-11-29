# ECHO — Freesound CC0 sound library

28 licensed source recordings, with full converted recordings and edited candidate cues for ECHO. See CREDITS.md for every creator and source link, manifest.json for exact edits and technical validation, and USAGE.csv for event mapping.

## Use in Godot

This library is stored in game/audio/freesound/. The current Sfx sound bank
actively maps event names to files here through `NAME_FILES` in
`game/scripts/sfx.gd`.

Loading checks the mapped library files first. If none loads, it tries
`res://audio/<event>.ogg`, then .wav, then .mp3, followed by a configured
stand-in or synthesized fallback. Copying a file into game/audio/ does **not**
override an available library mapping. To change a mapped cue, update its
`NAME_FILES` entry and test the mix. Keep credits and manifest edit records
consistent with changed recordings.

Do not use source_step or other full sequences as a single footstep. Use step.wav
or its alternate clips. `Sfx.play` and positional playback select a random
candidate for events with multiple `NAME_FILES` entries; `Sfx.stream` returns
the cached event stream instead. Only enable one fallback format per event name,
and check for an older .ogg that would take priority over a .wav. Restart the
game when testing changed files/mappings so cached streams do not hide the change.

All files are 44.1 kHz. Positional effects are mono; cave ambience, wind, birds, tape hiss and whisper ambience retain stereo. One-shots use 16-bit PCM WAV; long recordings use MP3. No external API or account is needed to play these files in-game.

## Looping and mix

Events in the sound bank's `LOOPS` list loop for Ogg, MP3 and nonempty WAV
streams: drone, breath, wind, birdsong, tape_hiss, shepard and whisper_ambience.
These flags are applied to duplicated stream wrappers, not the imported source
resources. Audition the joins; enabling a loop flag does not guarantee a
seamless recording. The supplied breath excerpt, tape noise, birds and cave
atmosphere are loop candidates; crossfade them if needed. Wind's source is
described as a seamless loop.

Keep the ping the clearest cue. Start cave ambience around -24 dB playback volume and adjust to taste, with dialogue and positional threat sounds above it. Peak targets in the manifest describe file mastering, not perceived loudness; in-game balancing is still needed. Do not play the full horror sting sequence for every catch: sting.wav is the short excerpt.

## What still needs team recording or design

Mara's scripted voice logs, intelligible Listener lines, and the whispered player name still need the team's own performances. whisper_ambience.mp3 is atmospheric texture, not a substitute for those lines. The existing sniff/exhale and Shepard-tone fallbacks remain available; no misleading replacements are supplied for them.

The source-library license and decode/probe checks are recorded in the credits
and manifest. They are not a complete in-game mix or web-build audit. Review the
transient-selected excerpts, especially footsteps, breathing, rope and sting
cues, in the current mix. Run the [isolated game checks](../../../README.md)
after changing mappings; the audio suite verifies stream-loop behavior, not
perceived loudness or artistic suitability.
