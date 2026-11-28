
# Jumpscare preview tooling

Run `render_preview.py` through Blender to regenerate the PNG preview frames.
It packs `Jumpscare_Audio.wav` into the saved scene if the sequence editor has no
sound strip, including when an empty editor or only visual strips already exist.
Existing sound strips are preserved without adding a duplicate recording.
New recordings use a channel above existing visual strips to avoid overlap.

Rendering resumes at the first missing frame within frames 1-79 and skips a
completed preview. Metal GPU rendering is retained when available; other builds
explicitly use Cycles CPU rendering.

Run the tooling checks without Blender:
`python -m unittest discover -s assets/listener/jumpscare -p "test_*.py"`
