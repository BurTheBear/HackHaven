
# Jumpscare preview tooling

Run `render_preview.py` through Blender to regenerate the PNG preview frames.
From the repository root:

```powershell
blender --background --factory-startup --python-exit-code 1 --python .\assets\listener\jumpscare\render_preview.py
```

The script requires adjacent `Listener_Jumpscare.blend`, `Jumpscare_Audio.wav`
and `render_device.py` files. It writes beside the script, not beside the
current working directory. **Use a scratch copy of this folder when
experimenting:** it saves the packed scene back over `Listener_Jumpscare.blend`
and writes PNGs under `frames`.

It packs `Jumpscare_Audio.wav` into the saved scene if the sequence editor has no
sound strip, including when an empty editor or only visual strips already exist.
Existing sound strips are preserved without adding a duplicate recording.
New recordings use a channel above existing visual strips to avoid overlap.

Rendering resumes at the first missing frame within frames 1-79 and skips a
completed preview. Metal GPU rendering is retained when available; other builds
explicitly use Cycles CPU rendering.

The resume check tests file existence, not PNG validity or whether frames match
the current scene. After changing the animation/materials, move old frames out
of the way to request a fresh render. If there is a gap, rendering begins there
and continues through frame 79, including later frames that may already exist.
Keep only one renderer writing a given `frames` directory at a time.

This command renders PNG frames; it does not assemble or refresh the committed
MP4. `animate_jumpscare.py` is a separate source-animation generator, not the
resume command. For base creature regeneration, read the
[Listener workflow](../README.md).

Run the tooling checks without Blender:
`python -m unittest discover -s assets/listener/jumpscare -p "test_*.py"`

Those tests cover device fallback, audio-strip preservation/channel selection
and missing-frame resume logic using fixtures. They do not verify actual GPU
availability, rendered image quality or audio/video synchronization. Use
`--python-exit-code 1` for real Blender runs so a script failure fails the
command instead of appearing successful.
