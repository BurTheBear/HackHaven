from pathlib import Path
import runpy
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch


PREVIEW = Path(__file__).with_name('render_preview.py')


class RenderPreviewTests(unittest.TestCase):
    def run_preview(self, existing_frames):
        scene = SimpleNamespace(
            sequence_editor=True,
            frame_set=Mock(),
            render=SimpleNamespace(filepath=''),
        )
        render = Mock()
        bpy = SimpleNamespace(
            context=SimpleNamespace(
                scene=scene,
                preferences=SimpleNamespace(addons={
                    'cycles': SimpleNamespace(preferences=object()),
                }),
            ),
            ops=SimpleNamespace(
                wm=SimpleNamespace(open_mainfile=Mock(), save_as_mainfile=Mock()),
                file=SimpleNamespace(pack_all=Mock()),
                render=SimpleNamespace(render=render),
            ),
        )
        device = SimpleNamespace(configure_cycles=Mock())
        with patch.dict(sys.modules, {'bpy': bpy, 'render_device': device}), \
                patch.object(sys, 'path', sys.path.copy()), \
                patch('os.path.exists', side_effect=lambda path: int(Path(path).stem) in existing_frames), \
                patch('builtins.print'):
            runpy.run_path(str(PREVIEW))
        return scene, render

    def test_completed_preview_does_not_render_past_last_frame(self):
        scene, render = self.run_preview(set(range(1, 80)))
        render.assert_not_called()
        self.assertLessEqual(scene.frame_start, scene.frame_end)
        self.assertEqual(scene.frame_end, 79)

    def test_resume_starts_at_first_missing_frame(self):
        scene, render = self.run_preview(set(range(1, 41)) | {42})
        self.assertEqual((scene.frame_start, scene.frame_end), (41, 79))
        render.assert_called_once_with(animation=True)

    def test_fresh_preview_renders_full_range(self):
        scene, render = self.run_preview(set())
        self.assertEqual((scene.frame_start, scene.frame_end), (1, 79))
        render.assert_called_once_with(animation=True)


if __name__ == '__main__':
    unittest.main()
