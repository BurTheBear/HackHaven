"""Configure the same unlit black world for both Listener echo preview scripts."""


def configure_echo_world(world):
    world.color = (0, 0, 0)
    world.use_nodes = True
    background = world.node_tree.nodes.get('Background')
    background.inputs[0].default_value = (0, 0, 0, 1)
    background.inputs[1].default_value = 0
