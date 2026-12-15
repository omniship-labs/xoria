"""Rough 3D layout of the blossom hills for painting over: three terraces, one row of fields each.

    /Applications/Blender.app/Contents/MacOS/Blender -b -P art/lands/blossom_hills/scripts/blossom_hills_layout.py

Nine squarish grass fields sit on three wide terraces that step up toward the back (north),
gently tilted with the hill. Terrace banks divide the rows, mossy paths the columns. Cherry
(pink) and almond (white) trees stand along the terrace edges and outside the board. The
Festival Tree is on the top terrace at the back left; a stream with a footbridge runs along
the bottom. Renders a flat-coloured slant view to ComfyUI's input folder as xoria_bh_layout.png.
"""
import math, os
import bpy, bmesh

# BH_LAYOUT=hills: rolling hills through the board instead of terraces (fields on slopes and crests)
# BH_LAYOUT=garden: the hills plus a stream winding between the fields, bridges and a pagoda
MODE = os.environ.get("BH_LAYOUT", "layout")
HILLS = MODE in ("hills", "garden")
GARDEN = MODE == "garden"
OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_bh_%s.png" % MODE)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m

GRASS, FIELD, BANK, PATH, WATER, TRUNK, CHERRY, ALMOND, LANTERN, WOOD = (
    mat("grass", (0.36, 0.55, 0.28)), mat("field", (0.62, 0.74, 0.44)),
    mat("bank", (0.55, 0.52, 0.45)), mat("path", (0.85, 0.66, 0.70)),
    mat("water", (0.45, 0.62, 0.72)), mat("trunk", (0.30, 0.20, 0.16)),
    mat("cherry", (0.95, 0.62, 0.72)), mat("almond", (0.97, 0.95, 0.92)),
    mat("lantern", (0.98, 0.85, 0.60)), mat("wood", (0.50, 0.36, 0.24)))

CELL, GAP = 6.0, 1.6
PITCH = CELL + GAP
HALF = 1.5 * PITCH
STEP = 2.2                      # height of each terrace step

def terrace(y):
    # smooth step per row of fields, rising toward the back (+y)
    h = 0.0
    for k in (-0.5, 0.5):
        h += STEP / (1 + math.exp(-(y - k * PITCH) / 0.28))
    return h

def hills(x, y):
    # soft rounded hills running through the board, with low saddles along the grid lines
    h = 1.4 * math.sin(x / 5.5 + 0.8) * math.cos(y / 6.5 - 0.4) + 0.9 * math.sin((x + 2 * y) / 7.5)
    h += 0.10 * y + 0.4 * math.sin(x / 2.7 - y / 3.3)
    return h

def height(x, y):
    h = hills(x, y) if HILLS else terrace(y) + 0.06 * y          # each terrace tilts gently down toward the front
    h += 0.25 * math.sin(x / 3.1 + y / 4.3)
    r = max(abs(x), abs(y)) - HALF
    if r > 0 and y > -HALF:            # hills rise behind and beside the board
        h += 0.10 * r + 0.8 * math.sin(x / 6.0) * min(1, r / 6)
    if y < -HALF:                      # lower orchard steps toward the front edge
        h -= 0.6 * math.floor((-HALF - y) / 3.0) + 0.4
    return h

def stream_x(y):
    return -PITCH / 2 + 0.5 * math.sin(y / 3.0)

def cell_of(x, y):
    if abs(y + HALF + 2.2) < 0.9:
        return "water"
    if GARDEN and y > -HALF - 2.2 and abs(x - stream_x(y)) < 0.65:
        return "water"
    for i in range(3):
        for j in range(3):
            cx, cy = (i - 1) * PITCH, (j - 1) * PITCH
            if abs(x - cx) < CELL / 2 and abs(y - cy) < CELL / 2:
                return "field"
    if abs(x) < HALF and abs(y) < HALF:
        # column paths between fields; row gaps are terrace banks
        if HILLS:
            return "path"
        return "path" if min(abs(abs(x) - PITCH / 2), 99) < GAP / 2 else "bank"
    return "grass"

N, SIZE = 240, 90.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = height(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
order = ["grass", "field", "bank", "path", "water"]
for m in (GRASS, FIELD, BANK, PATH, WATER):
    me.materials.append(m)
for p in me.polygons:
    p.material_index = order.index(cell_of(p.center.x, p.center.y))
    p.use_smooth = True

def add(prim, loc, mat_, **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o

def tree(x, y, crown, size=1.0):
    z = height(x, y)
    add("primitive_cylinder_add", (x, y, z + 0.9 * size), TRUNK, radius=0.18 * size, depth=1.8 * size)
    o = add("primitive_ico_sphere_add", (x, y, z + 2.3 * size), crown, radius=1.3 * size, subdivisions=2)
    o.scale = (1.15, 1.15, 0.8)

# trees along the terrace edges, outside the field squares (both side margins and the back)
import random
random.seed(7)
for x in (-HALF - 2.5, HALF + 2.5, -HALF - 6, HALF + 6):
    for y in (-PITCH, 0, PITCH):
        tree(x + random.uniform(-0.6, 0.6), y + random.uniform(-1.5, 1.5),
             random.choice((CHERRY, ALMOND)), random.uniform(0.9, 1.2))
for k in range(10):
    x = -HALF + 2 + k * 2.4
    if x > -HALF + 7:   # leave room for the Festival Tree at the back left
        tree(x, HALF + 2.8 + (k % 2) * 2.5, (CHERRY, ALMOND)[k % 2], 1.1)
# the first almond trees on the north seam, beyond the back row
for k in range(6):
    tree(-20 + k * 7.5, HALF + 9, ALMOND, 1.2)

# the Festival Tree: huge, wide, low, with lanterns
fx, fy = -HALF + 1.5, HALF + 4.5
fz = height(fx, fy)
add("primitive_cylinder_add", (fx, fy, fz + 2.0), TRUNK, radius=0.9, depth=4.0)
c = add("primitive_ico_sphere_add", (fx, fy, fz + 5.2), CHERRY, radius=4.6, subdivisions=3)
c.scale = (1.3, 1.1, 0.6)
for a in range(10):
    t = a / 10 * math.tau
    add("primitive_uv_sphere_add", (fx + 4.8 * math.cos(t), fy + 3.8 * math.sin(t), fz + 3.4), LANTERN, radius=0.3)

# beehives on the lowest step at the front left, footbridge over the stream
for k in range(4):
    x, y = -HALF + 1 + k * 1.6, -HALF - 5.0
    add("primitive_cube_add", (x, y, height(x, y) + 0.4), WOOD, size=0.8)
bx, by = PITCH, -HALF - 2.2
b = add("primitive_cube_add", (bx, by, height(bx, by) + 0.5), WOOD, size=1.0)
b.scale = (1.4, 3.0, 0.15)

if GARDEN:
    # arched bridges where the cross paths meet the stream, and a five-storey pagoda at the back right
    for yb in (-PITCH / 2, PITCH / 2):
        xb = stream_x(yb)
        a = add("primitive_torus_add", (xb, yb, height(xb, yb) + 0.1), mat("bridge", (0.70, 0.18, 0.12)),
                major_radius=1.0, minor_radius=0.12, rotation=(math.radians(90), 0, 0))
        a.scale = (1.0, 2.0, 1.0)
    px, py = HALF + 5.5, HALF + 6.0
    pz = height(px, py)
    for k in range(5):
        w = 3.0 - 0.4 * k
        add("primitive_cube_add", (px, py, pz + 0.8 + k * 1.6), WOOD, size=1.0).scale = (w * 0.6, w * 0.6, 1.2)
        add("primitive_cone_add", (px, py, pz + 1.6 + k * 1.6), mat("roof", (0.22, 0.22, 0.25)),
            radius1=w * 0.75, depth=0.6, vertices=4, rotation=(0, 0, math.radians(45)))
    add("primitive_cylinder_add", (px, py, pz + 9.5), TRUNK, radius=0.08, depth=2.0)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4; sun.rotation_euler = (math.radians(55), 0, math.radians(70))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 30
cam.location = (0, -35, 20)
cam.rotation_euler = (math.radians(65), 0, 0)
sc.collection.objects.link(cam); sc.camera = cam

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.80, 0.86, 0.94)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.resolution_x, sc.render.resolution_y = 1344, 768
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
