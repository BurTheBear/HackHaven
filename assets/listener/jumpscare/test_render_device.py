from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

from render_device import configure_cycles


class RenderDeviceTests(unittest.TestCase):
    def configure(self, supported, devices):
        scene = SimpleNamespace(cycles=SimpleNamespace(device='GPU'))
        context = object()
        preferences = SimpleNamespace(
            get_device_types=Mock(return_value=[(name,) for name in supported]),
            get_devices=Mock(),
            devices=devices,
            compute_device_type='NONE',
        )
        with patch('builtins.print') as report:
            configure_cycles(scene, preferences, context)
        preferences.get_device_types.assert_called_once_with(context)
        return scene, preferences, report

    def test_unsupported_metal_uses_cpu_without_querying_devices(self):
        scene, preferences, report = self.configure(['NONE', 'CUDA'], [])
        self.assertEqual(preferences.compute_device_type, 'NONE')
        self.assertEqual(scene.cycles.device, 'CPU')
        preferences.get_devices.assert_not_called()
        report.assert_called_once()

    def test_metal_enables_only_metal_devices(self):
        gpu = SimpleNamespace(type='METAL', use=False)
        cpu = SimpleNamespace(type='CPU', use=True)
        scene, preferences, report = self.configure(['NONE', 'METAL'], [gpu, cpu])
        self.assertEqual(preferences.compute_device_type, 'METAL')
        self.assertEqual(scene.cycles.device, 'GPU')
        preferences.get_devices.assert_called_once()
        self.assertTrue(gpu.use)
        self.assertFalse(cpu.use)
        report.assert_not_called()

    def test_supported_backend_without_gpu_uses_cpu(self):
        scene, preferences, report = self.configure(
            ['NONE', 'METAL'], [SimpleNamespace(type='CPU', use=True)])
        self.assertEqual(preferences.compute_device_type, 'NONE')
        self.assertEqual(scene.cycles.device, 'CPU')
        report.assert_called_once()


if __name__ == '__main__':
    unittest.main()
