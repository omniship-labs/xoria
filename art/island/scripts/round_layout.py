"""Layout for the round-island concepts: the board's nine lands in a round island, each outer land's
ground filling out to the circle, over a tapering rock. Painted over with Z-Image-Turbo.

    Blender -b -P art/island/scripts/round_layout.py      (ROUND_R=29 sets the radius)

Writes ComfyUI's input xoria_round_<R>.png.
"""
import math, os, random
import bmesh, bpy
from mathutils import Vector

R = float(os.environ.get("ROUND_R", "29"))
OUT = os.path.expanduser(f"~/dev/ComfyUI/input/xoria_round_{int(R)}.png")
HALF = 18.0
rng = random.Random(5)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# Land colours, top left to bottom right, and a slightly paler fill for its ground past the board.
COL = [(0.20, 0.42, 0.18), (0.92, 0.95, 1.0), (0.55, 0.58, 0.62), (0.80, 0.42, 0.22), (0.45, 0.70, 0.30),
       (0.15, 0.62, 0.70), (0.95, 0.65, 0.78), (0.12, 0.45, 0.20), (0.55, 0.42, 0.70)]


def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*[c ** 2.2 for c in rgb], 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    return m


def land_of(x, y):
    col = min(2, max(0, int((x + HALF) // 12)))
    row = min(2, max(0, int((HALF - y) // 12)))
    return row * 3 + col


def add(name, me, m):
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(m)
    scene.collection.objects.link(ob)
    return ob


mats = [mat(f"land{i}", c) for i, c in enumerate(COL)]
fills = [mat(f"fill{i}", tuple(min(1, c * 0.85 + 0.08) for c in COL[i])) for i in range(9)]
lane = mat("lane", (0.82, 0.72, 0.52))

# The ground: one top-down map on a disc, each point coloured by its land, lanes between the board's lands.
N = 1024
img = bpy.data.images.new("map", N, N)
px = [0.0] * (N * N * 4)
for j in range(N):
    for i in range(N):
        x, y = (i + 0.5) / N * 2 * R - R, (j + 0.5) / N * 2 * R - R
        k = (j * N + i) * 4
        if math.hypot(x, y) > R:
            continue
        inside = abs(x) < HALF and abs(y) < HALF
        c = COL[land_of(x, y)]
        if not inside:
            c = tuple(v * 0.85 for v in c)
        elif abs((x + HALF) % 12 - 6) > 5.5 or abs((y + HALF) % 12 - 6) > 5.5:
            c = (0.82, 0.72, 0.52)
        px[k:k + 4] = [v ** 2.2 for v in c] + [1.0]
img.pixels = px
ground = bpy.data.materials.new("ground")
ground.use_nodes = True
t = ground.node_tree.nodes.new("ShaderNodeTexImage")
t.image = img
bsdf = ground.node_tree.nodes["Principled BSDF"]
ground.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 1
bpy.ops.mesh.primitive_circle_add(vertices=96, radius=R, fill_type="NGON", location=(0, 0, 0.05))
disc = bpy.context.object
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.uv.project_from_view(orthographic=True) if False else None
bpy.ops.object.mode_set(mode="OBJECT")
uv = disc.data.uv_layers.new()
for loop in disc.data.loops:
    v = disc.data.vertices[loop.vertex_index].co
    uv.data[loop.index].uv = ((v.x + R) / (2 * R), (v.y + R) / (2 * R))
disc.data.materials.append(ground)

# A few shapes so each land reads: pines, peaks, stacks, dunes, sea, blossom, jungle mountain, stones.
def cone(x, y, r, h, m):
    bpy.ops.mesh.primitive_cone_add(radius1=r, depth=h, location=(x, y, h / 2), vertices=7)
    bpy.context.object.data.materials.append(m)


for k in range(160):
    a, d = rng.uniform(0, 2 * math.pi), rng.uniform(4, R - 0.8)
    x, y = math.cos(a) * d, math.sin(a) * d
    i = land_of(x, y)
    inside = abs(x) < HALF - 1 and abs(y) < HALF - 1
    if inside and rng.random() < 0.85:
        continue
    if i == 0:
        cone(x, y, 0.8, rng.uniform(2.5, 4), mat("pine", (0.10, 0.30, 0.14)))
    elif i == 1 and not inside:
        cone(x, y, rng.uniform(2, 3.5), rng.uniform(4, 9), mat("peak", (0.95, 0.97, 1.0)))
    elif i == 2 and not inside:
        bpy.ops.mesh.primitive_cylinder_add(radius=rng.uniform(1, 2), depth=rng.uniform(4, 10), location=(x, y, 3), vertices=6)
        bpy.context.object.data.materials.append(mat("slate", (0.5, 0.52, 0.56)))
    elif i == 3:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=rng.uniform(1.5, 3), location=(x, y, -0.6))
        bpy.context.object.scale.z = 0.4
        bpy.context.object.data.materials.append(mat("dune", (0.85, 0.48, 0.26)))
    elif i == 6:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=rng.uniform(1.0, 1.6), location=(x, y, 2.2))
        bpy.context.object.data.materials.append(mat("blossom", (1.0, 0.72, 0.85)))
    elif i == 7:
        cone(x, y, 1.0, rng.uniform(2, 3), mat("jungle", (0.08, 0.40, 0.16)))
    elif i == 8:
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, 1))
        bpy.context.object.scale = (0.4, 0.3, 1.0)
        bpy.context.object.data.materials.append(mat("stone", (0.7, 0.7, 0.72)))

# The rock below: a tapering cone with rings.
bpy.ops.mesh.primitive_cone_add(radius1=R, radius2=1.0, depth=26, location=(0, 0, -13.1), vertices=48,
                                rotation=(math.pi, 0, 0))
bpy.context.object.data.materials.append(mat("rock", (0.55, 0.45, 0.36)))

# Light, sky, camera: the title view's slant from the south.
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.72, 0.82, 0.92, 1)
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 2.2
sun.rotation_euler = (math.radians(45), 0, math.radians(30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 30
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (0, -64, 30)
d = Vector((0, 0, -6)) - cam.location
cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1344, 768
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("WROTE", OUT)
