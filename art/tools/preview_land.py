"""Render a land as the game loads it: its .glb, a few of its marks and its villagers.

    python3 -c "import bpy, runpy, sys; sys.argv = sys.argv[1:]; runpy.run_path(sys.argv[0])" \
        art/tools/preview_land.py pine_wood [out_folder] [--views play,low,high] [--scale 0.5]
    or: Blender -b -P art/tools/preview_land.py -- pine_wood

Writes <land>_game_<view>.png to art/lands/<land>/renders/ (or out_folder): the play view
(30 degrees down, the land filling the frame, as the game frames it), a low flight
through the land, and a high view from the drone over the board. Sun and sky only: the
game adds its own mist, sky and light, so these show the models and their colours, not
the final picture.
"""
import math, os, sys
import bpy
from mathutils import Vector

repo = next(p for p in map(str, __import__("pathlib").Path(__file__).resolve().parents)
            if os.path.exists(os.path.join(p, "project.godot")))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
views, scale = ["play", "low", "high"], 0.5
if "--views" in args:
    i = args.index("--views")
    views = args[i + 1].split(",")
    del args[i:i + 2]
if "--scale" in args:
    i = args.index("--scale")
    scale = float(args[i + 1])
    del args[i:i + 2]
land = args[0]
out = args[1] if len(args) > 1 else os.path.join(repo, f"art/lands/{land}/renders")
os.makedirs(out, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


art = os.path.join(repo, "assets/art", land)
load(os.path.join(art, f"{land}.glb"))
fields = {o.name: o.matrix_world.translation.copy() for o in bpy.data.objects if o.name.startswith("field_")}

# A few marks, as in a game under way.
marks_glb = os.path.join(art, f"{land}_marks.glb")
if os.path.exists(marks_glb):
    new = load(marks_glb)
    roots = {o.name.split(".")[0]: o for o in new if o.name.split(".")[0] in ("cross", "ring")}
    for field, kind in (("field_0", "cross"), ("field_4", "ring"), ("field_8", "cross"), ("field_2", "ring")):
        if kind in roots and field in fields:
            top = bpy.data.objects.new("mark", None)
            top.location = fields[field]
            scene.collection.objects.link(top)
            for child in roots[kind].children:
                c = child.copy()
                c.parent = top
                scene.collection.objects.link(c)
    for o in new:
        o.hide_render = True

# Its villagers, standing about on the ways, as the game's stand-ins would.
villagers_glb = os.path.join(repo, "assets/art/villagers/villagers.glb")
if os.path.exists(villagers_glb):
    new = load(villagers_glb)
    folk = sorted((o for o in new if o.parent is None and o.name.startswith(land + "_")), key=lambda o: o.name)
    spots = [(-2.0, -0.9, 0.4), (2.1, 3.1, 3.4), (-4.9, -4.1, 1.0), (0.2, -2.0, 2.6), (4.1, -3.4, 5.3), (-0.6, 5.0, 3.0)]
    for o in new:
        if o.parent is None and o not in folk:
            o.hide_render = True
            for c in o.children_recursive:
                c.hide_render = True
    for o, (x, y, turn) in zip(folk, spots):
        o.location, o.rotation_euler = (x, y, 0.0), (0, 0, turn)
for o in bpy.data.objects:
    if o.name.endswith("-navmesh") or "navmesh" in o.name:
        o.hide_render = True

scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("sky")
scene.world = world
world.use_nodes = True
nodes, link = world.node_tree.nodes, world.node_tree.links.new
sky = nodes.new("ShaderNodeTexCoord")
grad = nodes.new("ShaderNodeSeparateXYZ")
ramp = nodes.new("ShaderNodeValToRGB")
link(sky.outputs["Generated"], grad.inputs[0])
link(grad.outputs["Z"], ramp.inputs["Fac"])
ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.45, (0.62, 0.66, 0.66, 1)
ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.75, (0.32, 0.45, 0.6, 1)
link(ramp.outputs["Color"], nodes["Background"].inputs["Color"])
nodes["Background"].inputs["Strength"].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.0, (1.0, 0.9, 0.74), 0.05
sun.rotation_euler = (math.radians(50), 0, math.radians(-40))
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
cam.sensor_fit, cam.clip_end = "VERTICAL", 400
cam.angle = math.radians(50)  # the game's vertical field of view

# view: (pitch below the horizon in degrees, distance from the land's centre, look-at height, size)
VIEWS = {
    "play": (30, 18.0, 0.0, (1600, 1000)),
    "low": (14, 11.5, 0.6, (1600, 1000)),
    "high": (58, 42.0, 0.0, (1600, 1000)),
}
for name in views:
    pitch, dist, look, size = VIEWS[name]
    p = math.radians(pitch)
    camera.location = Vector((0, -dist * math.cos(p), look + dist * math.sin(p)))
    camera.rotation_euler = (math.radians(90 - pitch), 0, 0)
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.resolution_percentage = int(scale * 100)
    scene.render.filepath = os.path.join(out, f"{land}_game_{name}.png")
    bpy.ops.render.render(write_still=True)
    print("WROTE", scene.render.filepath)
