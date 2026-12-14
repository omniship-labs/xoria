"""Rough 3D layout of the rust wastes for painting over: dunes running through the board.

    Blender -b -P art/lands/rust_wastes/scripts/rust_wastes_layout.py

Nine squarish fields lie over rolling dunes (on slopes, in hollows, on crests), edged by
pale stone walls; dune ridges form the grid lines. The Old Engine sits on a dune at the back
right. Renders a flat-coloured slant view to ComfyUI's input folder as xoria_rw_layout.png.
"""
import math, os
import bpy, bmesh

OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_rw_layout.png")
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m

DUNE, FIELD, WALL, ENGINE, RUST, PINE, BLOSSOM = (
    mat("dune", (0.55, 0.16, 0.06)), mat("field", (0.78, 0.36, 0.18)),
    mat("wall", (0.80, 0.72, 0.58)), mat("engine", (0.32, 0.33, 0.35)),
    mat("rust", (0.40, 0.14, 0.05)), mat("pine", (0.10, 0.22, 0.12)),
    mat("blossom", (0.95, 0.93, 0.90)))

CELL, GAP = 6.0, 1.6           # field size and the dune ridge between fields
PITCH = CELL + GAP
HALF = 1.5 * PITCH

def height(x, y):
    # long dunes running roughly north-west to south-east, plus a slow swell
    u = 0.8 * x + 0.6 * y
    h = 1.6 * math.sin(u / 4.2) + 0.9 * math.sin((x - 1.3 * y) / 6.5 + 1.0)
    h += 0.5 * math.sin(x / 2.3 + y / 3.1)
    # ridges along the grid lines between fields
    for k in (-0.5, 0.5):
        for d in (abs(x - k * PITCH), abs(y - k * PITCH)):
            if abs(x) < HALF + 1 and abs(y) < HALF + 1:
                h += 1.1 * math.exp(-(d / 1.0) ** 2)
    # tall dunes outside the board
    r = max(abs(x), abs(y)) - HALF
    if r > 0:
        h += 0.12 * r + 1.6 * math.sin(x / 5.0) * math.cos(y / 6.0) * min(1, r / 6)
    return h

def cell_of(x, y):
    for i in range(3):
        for j in range(3):
            cx, cy = (i - 1) * PITCH, (j - 1) * PITCH
            dx, dy = abs(x - cx), abs(y - cy)
            if dx < CELL / 2 and dy < CELL / 2:
                return "field" if max(dx, dy) < CELL / 2 - 0.45 else "wall"
    return "dune"

# ground
N, SIZE = 220, 90.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = height(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
for m in (DUNE, FIELD, WALL):
    me.materials.append(m)
for p in me.polygons:
    c = p.center
    k = cell_of(c.x, c.y)
    p.material_index = {"dune": 0, "field": 1, "wall": 2}[k]
    p.use_smooth = True
# raise the walls a little so they read as low stone edges
wall_verts = {i for p in me.polygons if p.material_index == 2 for i in p.vertices}
for i in wall_verts:
    me.vertices[i].co.z += 0.35

def add(prim, loc, mat_, rot=(0, 0, 0), **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, rotation=rot, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o

# the Old Engine: a big tilted boiler with wheels and a chimney, at the back right
ex, ey = 12.0, 17.0
ez = height(ex, ey)
add("primitive_cylinder_add", (ex, ey, ez + 2.6), ENGINE, rot=(0, math.radians(84), math.radians(-25)), radius=3.2, depth=11)
for dx in (-3.5, 3.5):
    add("primitive_cylinder_add", (ex + dx * 0.9, ey - 3.3 + dx * 0.4, ez + 2.2), RUST, rot=(math.radians(90), 0, math.radians(-25)), radius=2.6, depth=0.6)
add("primitive_cylinder_add", (ex - 1.5, ey + 0.5, ez + 8.0), RUST, rot=(0, math.radians(-6), 0), radius=0.7, depth=9)
add("primitive_cube_add", (ex + 3.5, ey - 4.5, ez + 3.0), RUST, size=1.0).scale = (0.15, 0.15, 6)  # crane mast

# gears and column stumps at the field corners
for i in (-0.5, 0.5):
    for j in (-0.5, 0.5):
        x, y = i * PITCH, j * PITCH
        add("primitive_cylinder_add", (x, y, height(x, y) + 0.9), WALL, radius=0.45, depth=1.8)

# dry pines at the back (north), blossom at the front (south)
for k in range(9):
    x, y = -26 + k * 6.0, 24 + (k % 3) * 2.5
    add("primitive_cone_add", (x, y, height(x, y) + 4), PINE, radius1=1.6, depth=8)
for k in range(5):
    x, y = -16 + k * 3.0, -17 - (k % 2) * 1.5
    add("primitive_ico_sphere_add", (x, y, height(x, y) + 1.5), BLOSSOM, radius=0.5)

# low warm sun from the west, slant camera from the south
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4; sun.rotation_euler = (math.radians(62), 0, math.radians(-75))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 30
cam.location = (0, -33, 19)
cam.rotation_euler = (math.radians(66), 0, 0)
sc.collection.objects.link(cam); sc.camera = cam

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.85, 0.55, 0.38)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.resolution_x, sc.render.resolution_y = 1344, 768
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
