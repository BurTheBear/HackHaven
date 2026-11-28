
# Listener asset tooling

`finalize.py` and `render_echo.py` use the same node-based black world for echo
previews. Setting only `World.color` does not darken a world with shader nodes.
The source blend and GLB are saved before preview-only world changes.

Run the background regression with Blender:
`blender --background --factory-startup --python-exit-code 1 --python assets/listener/test_echo_world.py`
