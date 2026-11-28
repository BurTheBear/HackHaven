from pathlib import Path
import runpy
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import MagicMock, Mock, patch


PREVIEW = Path(__file__).with_name('render_preview.py')


class RenderPreviewTests(unittest.TestCase):
    def run_preview(self, existing_frames, strip_types=('SOUND',), has_editor=True):
        strips = MagicMock()
        strips.__iter__.return_value = iter(
            SimpleNamespace(type=kind, channel=index + 1)
            for index, kind in enumerate(strip_types))
        editor = SimpleNamespace(strips=strips)
        scene = SimpleNamespace(
            sequence_editor=editor if has_editor else None,
            frame_set=Mock(),
            render=SimpleNamespace(filepath=''),
        )

        def create_editor():
            scene.sequence_editor = editor
            return editor

        scene.sequence_editor_create = Mock(side_effect=create_editor)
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

    def test_empty_existing_editor_gets_preview_audio(self):
        scene, _render = self.run_preview(set(range(1, 80)), strip_types=())
        scene.sequence_editor.strips.new_sound.assert_called_once_with(
            'CC0 jumpscare mix', str(PREVIEW.parent) + '/Jumpscare_Audio.wav',
            channel=1, frame_start=1)
        scene.sequence_editor_create.assert_not_called()

    def test_visual_strip_does_not_suppress_preview_audio(self):
        scene, _render = self.run_preview(set(range(1, 80)), strip_types=('IMAGE',))
        scene.sequence_editor.strips.new_sound.assert_called_once_with(
            'CC0 jumpscare mix', str(PREVIEW.parent) + '/Jumpscare_Audio.wav',
            channel=2, frame_start=1)

    def test_existing_audio_is_not_duplicated(self):
        scene, _render = self.run_preview(set(range(1, 80)))
        scene.sequence_editor.strips.new_sound.assert_not_called()

    def test_missing_editor_is_created_for_audio(self):
        scene, _render = self.run_preview(
            set(range(1, 80)), strip_types=(), has_editor=False)
        scene.sequence_editor_create.assert_called_once()
        scene.sequence_editor.strips.new_sound.assert_called_once()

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
