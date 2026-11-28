"""Run with Blender --background --factory-startup --python test_echo_world.py."""
from pathlib import Path
import sys
import tempfile
import unittest

import bpy

sys.path.insert(0, str(Path(__file__).parent))
from echo_world import configure_echo_world


class EchoWorldTests(unittest.TestCase):
    def test_echo_background_renders_black_with_enabled_world_nodes(self):
        scene = bpy.context.scene
        scene.render.engine = 'CYCLES'
        scene.cycles.device = 'CPU'
        scene.cycles.samples = 1
        scene.render.resolution_x = 16
        scene.render.resolution_y = 16
        scene.render.resolution_percentage = 100
        scene.world.use_nodes = True
        background = scene.world.node_tree.nodes.get('Background')
        background.inputs[0].default_value = (.2, .2, .2, 1)
        background.inputs[1].default_value = 1
        for obj in scene.objects:
            if obj.type != 'CAMERA':
                obj.hide_render = True
        configure_echo_world(scene.world)
        with tempfile.TemporaryDirectory(prefix='echo-world-') as directory:
            scene.render.filepath = str(Path(directory) / 'preview.png')
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(scene.render.filepath)
            try:
                self.assertLess(max(image.pixels[:3]), 1e-6)
            finally:
                bpy.data.images.remove(image)


if __name__ == '__main__':
    result = unittest.TextTestRunner().run(
        unittest.defaultTestLoader.loadTestsFromTestCase(EchoWorldTests))
    if not result.wasSuccessful():
        raise RuntimeError('Echo world rendering regression')
