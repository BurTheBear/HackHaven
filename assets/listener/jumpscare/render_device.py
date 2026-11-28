"""Keep Metal previews on supported Macs, using CPU on other Blender builds.
Used by animate_jumpscare.py and render_preview.py.
Checks: python -m unittest discover -s assets/listener/jumpscare -p test_render_device.py
"""


def configure_cycles(scene, preferences, context):
    supported = {item[0] for item in preferences.get_device_types(context)}
    if 'METAL' in supported:
        preferences.compute_device_type = 'METAL'
        preferences.get_devices()
        for device in preferences.devices:
            device.use = device.type == 'METAL'
        if any(device.use for device in preferences.devices):
            scene.cycles.device = 'GPU'
            return
    preferences.compute_device_type = 'NONE'
    scene.cycles.device = 'CPU'
    print('JUMPSCARE_RENDER: Metal GPU unavailable; using Cycles CPU.')
