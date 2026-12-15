"""Rough 3D layout of the village green for painting over: grassy islands in a slow braided river.

    Blender -b -P art/lands/village_green/scripts/village_green_layout.py

Nine low, squarish grassy islands (gently domed, not flat) sit in a 3 by 3 grid; shallow
river channels between them are the grid lines, with plank bridges and fords across. Small
islets where the channels meet hold a well and lamps. Cottages and the water mill stand on
the river banks round the board. Renders a flat-coloured slant view to ComfyUI's input
folder as xoria_vg_layout.png.
"""
import math, os
import bpy, bmesh

OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_vg_layout.png")
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m

GRASS, FIELD, WATER, BANK, WHITE, THATCH, WOOD, STONE, PINE, SNOW, JUNGLE = (
    mat("grass", (0.30, 0.50, 0.16)), mat("field", (0.48, 0.66, 0.22)),
    mat("water", (0.55, 0.68, 0.72)), mat("bank", (0.52, 0.42, 0.26)),
    mat("white", (0.93, 0.90, 0.82)), mat("thatch", (0.72, 0.56, 0.28)),
    mat("wood", (0.40, 0.26, 0.14)), mat("stone", (0.62, 0.60, 0.55)),
    mat("pine", (0.10, 0.22, 0.12)), mat("snow", (0.92, 0.94, 0.97)),
    mat("jungle", (0.08, 0.30, 0.12)))

CELL, GAP = 6.0, 1.8           # island size and the channel between islands
PITCH = CELL + GAP
HALF = 1.5 * PITCH
WATER_Z = -0.25

def island(x, y):
    """Distance-like value: < 0 inside an island (rounded square), with its centre."""
    best = 9e9
    for i in range(3):
        for j in range(3):
            cx, cy = (i - 1) * PITCH, (j - 1) * PITCH
            dx, dy = max(abs(x - cx) - CELL / 2 + 1.2, 0), max(abs(y - cy) - CELL / 2 + 1.2, 0)
            d = math.hypot(dx, dy) - 1.2 + 0.25 * math.sin(3 * x + 2 * y) * 0.5
            best = min(best, d)
    return best

def height(x, y):
    r = max(abs(x), abs(y)) - HALF
    if r < 0.6:
        d = island(x, y)
        if d < 0:
            # low domed islands, each a little different
            dome = 0.35 + 0.25 * math.cos(x / 5.0) * math.cos(y / 4.0)
            return min(-d, 1.0) * dome + 0.15
        return WATER_Z - min(d, 0.6) * 0.5
    # banks round the board: river all round, then meadow rising north to foothills
    rise = max(0.0, r - 3.0)
    h = 0.2 + 0.25 * rise
    if y > HALF:
        h += 0.06 * (y - HALF) ** 1.6
    # the river leaves the board to the east, widening toward the cove
    if x > HALF and abs(y - 2.0) < 2.5 + 0.15 * (x - HALF):
        h = WATER_Z - 0.2
    edge = 1.3 + 0.9 * math.sin(x / 3.1) * math.cos(y / 2.7)
    if r < edge:
        return WATER_Z - 0.2
    return min(h, WATER_Z + 0.6 * (r - edge) + 0.1) if r < edge + 1.5 else h

N, SIZE = 260, 96.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = height(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
for m in (GRASS, FIELD, BANK, SNOW):
    me.materials.append(m)
for p in me.polygons:
    c = p.center
    inner = max(abs(c.x), abs(c.y)) < HALF + 0.6
    if inner and island(c.x, c.y) < -0.5:
        p.material_index = 1
    elif c.z < 0.25:
        p.material_index = 2
    elif c.y > HALF + 18:
        p.material_index = 3
    else:
        p.material_index = 0
    p.use_smooth = True

def add(prim, loc, mat_, rot=(0, 0, 0), **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, rotation=rot, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o

# water plane
add("primitive_plane_add", (0, 0, 0.0), WATER, size=SIZE)

# plank bridges across the channels, one per inner edge, offset so none sits mid-field
for i in range(3):
    for j in range(2):
        x, y = (i - 1) * PITCH + (1.2 if i != 1 else -1.4), (j - 0.5) * PITCH
        add("primitive_cube_add", (x, y, 0.35), WOOD, size=1).scale = (0.9, GAP + 1.4, 0.12)
        add("primitive_cube_add", (y, x, 0.35), WOOD, size=1).scale = (GAP + 1.4, 0.9, 0.12)

# islets where the channels meet: the well with bunting, and iron lamps
for k, (i, j) in enumerate(((-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5))):
    x, y = i * PITCH, j * PITCH
    add("primitive_cylinder_add", (x, y, 0.1), GRASS, radius=0.9, depth=0.5)
    if k == 2:
        add("primitive_cylinder_add", (x, y, 0.6), STONE, radius=0.45, depth=0.6)
        add("primitive_cone_add", (x, y, 1.6), WOOD, radius1=0.6, depth=0.6)
    else:
        add("primitive_cylinder_add", (x, y, 1.1), WOOD, radius=0.06, depth=1.8)

def cottage(x, y, rot=0.0):
    add("primitive_cube_add", (x, y, 0.9), WHITE, rot=(0, 0, rot), size=1).scale = (2.2, 1.6, 1.4)
    roof = add("primitive_cone_add", (x, y, 2.2), THATCH, rot=(0, 0, rot + math.pi / 4), radius1=1.9, depth=1.3, vertices=4)
    roof.scale = (1.0, 0.8, 1.0)

# cottages on the banks round the board (none inside the grid)
for x, y, r in ((-HALF - 4.5, 6, 0.2), (-HALF - 5, -7, -0.1), (-6, HALF + 4.2, 0.1),
                (7, HALF + 4.5, -0.2), (HALF + 4.5, -7, 0.3), (-8, -HALF - 4.5, 0.0),
                (8.5, -HALF - 5, 0.2), (-HALF - 6, HALF + 5, 0.4)):
    cottage(x, y, r)

# the water mill at the river's bend, north-east bank, with its wheel in the race
mx, my = HALF + 5.0, HALF + 3.5
add("primitive_cube_add", (mx, my, 1.4), WHITE, size=1).scale = (3.0, 2.4, 2.6)
add("primitive_cone_add", (mx, my, 3.4), THATCH, rot=(0, 0, math.pi / 4), radius1=2.6, depth=1.6, vertices=4)
add("primitive_cylinder_add", (mx - 1.8, my - 1.6, 1.2), WOOD, rot=(0, math.radians(90), 0), radius=1.4, depth=0.4)
add("primitive_cube_add", (mx + 0.8, my + 0.5, 4.6), WOOD, size=1).scale = (0.6, 0.6, 1.4)  # bell cote

# trees: a few round orchard trees on the banks, pines and snow to the north, jungle to the south
for k in range(10):
    x, y = -24 + k * 5.0, -HALF - 9 - (k % 3) * 2.0
    add("primitive_ico_sphere_add", (x, y, 2.4), JUNGLE, radius=1.9)
for k in range(6):
    x, y = -HALF - 9 + (k % 2) * 3.0, -12 + k * 5.0
    add("primitive_ico_sphere_add", (x, y, 1.6), GRASS, radius=1.2)
for k in range(9):
    x, y = -30 + k * 7.0, HALF + 22 + (k % 3) * 2.5
    add("primitive_cone_add", (x, y, height(x, y) + 3.5), PINE, radius1=1.5, depth=7)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4; sun.rotation_euler = (math.radians(64), 0, math.radians(-70))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 30
cam.location = (0, -33, 19)
cam.rotation_euler = (math.radians(64), 0, 0)
sc.collection.objects.link(cam); sc.camera = cam

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.95, 0.78, 0.50)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.resolution_x, sc.render.resolution_y = 1344, 768
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
