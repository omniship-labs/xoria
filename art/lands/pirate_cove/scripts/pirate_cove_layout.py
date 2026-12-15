"""Rough 3D layout of the pirate cove for painting over.

    Blender -b -P art/lands/pirate_cove/scripts/pirate_cove_layout.py

A sheltered bay open to the sea on the east (right). Nine squarish rafts float in a
3 by 3 grid on turquoise water, joined by plank walkways. Pale sand rings the bay on the
west, north and south; the village green's grass starts past the west sand, the cliff
falls' slate ledge and its waterfall stand at the back right (north-east corner), the
jungle starts at the front. A ship lies beached on its side at the back left and a
lookout post stands on rocks at the mouth of the bay. Renders a flat-coloured slant view
to ComfyUI's input folder as xoria_pc_layout.png.
"""
import math, os
import bpy, bmesh

OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_pc_layout.png")
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m

WATER, DEEP, SAND, GRASS, PLANK, DARK, SLATE, FALL, PALM, JUNGLE, SAIL, ROCK = (
    mat("water", (0.20, 0.72, 0.70)), mat("deep", (0.05, 0.38, 0.52)),
    mat("sand", (0.93, 0.85, 0.66)), mat("grass", (0.36, 0.58, 0.22)),
    mat("plank", (0.62, 0.45, 0.28)), mat("dark", (0.35, 0.24, 0.15)),
    mat("slate", (0.38, 0.40, 0.42)), mat("fall", (0.92, 0.97, 0.98)),
    mat("palm", (0.18, 0.45, 0.16)), mat("jungle", (0.08, 0.30, 0.12)),
    mat("sail", (0.93, 0.89, 0.78)), mat("rock", (0.55, 0.52, 0.47)))

CELL, GAP = 6.0, 1.6
PITCH = CELL + GAP
HALF = 1.5 * PITCH

def height(x, y):
    """Ground under the water: a bay open to the east."""
    # distance into the shore: sand rises to the west, north and south, not the east
    west = -x - (HALF + 3.0)
    north = y - (HALF + 3.0)
    south = -y - (HALF + 3.0)
    d = max(west, north, south)
    h = -1.2 + 0.35 * d if d > -4 else -1.2 - 0.25 * max(0, x - HALF - 4)
    h = max(h, -3.5)
    if d > 0:
        h = 0.2 + 0.08 * d + 0.4 * math.sin(x / 4.0 + y / 5.0)
    # the village green's river comes in from the west and widens into the lagoon
    if x < -HALF:
        centre = 7.0 + 1.5 * math.sin(x / 6.0)
        width = 2.2 + 0.25 * max(0, x + 60) * 0.1 + 3.0 * max(0, (x + HALF + 12) / 12)
        if abs(y - centre) < width:
            h = min(h, -0.8)
    return h

def ground_mat(x, y, h):
    if h < -1.6:
        return 1
    if h < 0.05:
        return 0
    west, north = -x - (HALF + 3.0), y - (HALF + 3.0)
    if west > 9 and north < 6:
        return 3  # the village green past the west sand
    if -y - (HALF + 3.0) > 8:
        return 4  # jungle floor at the front
    return 2

N, SIZE = 200, 110.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = height(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
for m in (WATER, DEEP, SAND, GRASS, JUNGLE):
    me.materials.append(m)
for p in me.polygons:
    c = p.center
    p.material_index = ground_mat(c.x, c.y, c.z)
    p.use_smooth = True

def add(prim, loc, mat_, rot=(0, 0, 0), **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, rotation=rot, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o

# water surface
w = add("primitive_plane_add", (0, 0, 0), WATER, size=SIZE)
# trim the plane where sand is: a simple approach, raise the sand above it instead
w.location.z = 0.0

# nine squarish rafts, each a little tilted, with a barrel at two corners
for i in range(3):
    for j in range(3):
        x, y = (i - 1) * PITCH, (j - 1) * PITCH
        r = add("primitive_cube_add", (x, y, 0.25), PLANK, size=1.0,
                rot=(math.radians(2.5 * math.sin(i * 2 + j)), math.radians(2.5 * math.cos(i + j * 3)), math.radians(4 * (i - j))))
        r.scale = (CELL, CELL, 0.4)
        bpy.ops.object.transform_apply(scale=True)
        bevel = r.modifiers.new("b", "BEVEL"); bevel.width = 0.7; bevel.segments = 3
        bevel.limit_method = "ANGLE"
        for cx, cy in ((-1, -1), (1, 1)):
            add("primitive_cylinder_add", (x + cx * (CELL / 2 - 0.3), y + cy * (CELL / 2 - 0.3), 0.7), DARK, radius=0.4, depth=0.9)
# plank walkways between neighbouring rafts
for i in range(3):
    for j in range(3):
        x, y = (i - 1) * PITCH, (j - 1) * PITCH
        if i < 2:
            add("primitive_cube_add", (x + PITCH / 2, y, 0.3), PLANK, size=1.0).scale = (GAP + 0.6, 1.0, 0.12)
        if j < 2:
            add("primitive_cube_add", (x, y + PITCH / 2, 0.3), PLANK, size=1.0).scale = (1.0, GAP + 0.6, 0.12)
# a footbridge over the river on the west sand
add("primitive_cube_add", (-HALF - 10, 7.0 + 1.5 * math.sin((-HALF - 10) / 6.0), 0.6), PLANK, size=1.0).scale = (1.4, 9.0, 0.2)
# a jetty from the west sand to the middle-left raft
add("primitive_cube_add", (-HALF - 3.5, 0, 0.35), PLANK, size=1.0).scale = (6.0, 1.2, 0.15)

# the beached ship on its side, back left, on the sand
sx, sy = -17.0, 20.0
hull = add("primitive_uv_sphere_add", (sx, sy, 1.6), DARK, rot=(0, math.radians(55), math.radians(-30)), radius=1.0)
hull.scale = (2.8, 9.0, 2.6)
mast = add("primitive_cylinder_add", (sx + 5.0, sy + 2.0, 4.0), PLANK, rot=(0, math.radians(55), math.radians(-30)), radius=0.25, depth=12)
add("primitive_plane_add", (sx + 4.0, sy + 1.0, 5.0), SAIL, rot=(math.radians(80), math.radians(30), math.radians(-30)), size=5.0)

# the lookout post on rocks at the mouth of the bay, front right
lx, ly = 16.0, -13.0
add("primitive_ico_sphere_add", (lx, ly, 0.5), ROCK, radius=3.0, subdivisions=2).scale = (1.2, 1.0, 0.7)
add("primitive_cylinder_add", (lx, ly, 6.0), PLANK, radius=0.3, depth=11)
add("primitive_cube_add", (lx, ly, 10.0), DARK, size=1.6)
add("primitive_plane_add", (lx + 1.3, ly, 12.0), SAIL, rot=(math.radians(90), 0, 0), size=2.0)

# the cliff falls' slate ledge and waterfall at the back right (north-east corner)
cx, cy = 14.0, 27.0
for k, (dx, hh) in enumerate(((-12, 7), (-6, 9), (0, 11), (6, 12.5), (12, 10))):
    add("primitive_cube_add", (cx + dx, cy + 4 + (k % 2), hh / 2), SLATE, size=1.0,
        rot=(0, 0, math.radians(6 * (k - 2)))).scale = (6.5, 8.0, hh)
add("primitive_cube_add", (cx - 2, cy - 0.6, 3.0), FALL, size=1.0).scale = (3.0, 0.4, 6.5)
add("primitive_ico_sphere_add", (cx - 2, cy - 1.5, 0.3), FALL, radius=2.2).scale = (1.4, 1.0, 0.3)

# leaning palms on the sand round the bay
palms = [(-HALF - 6, -14), (-HALF - 7, -2), (-HALF - 5, 15), (-6, HALF + 6), (4, HALF + 5.5),
         (-14, -HALF - 9), (-3, -HALF - 10), (9, -HALF - 9.5)]
for k, (x, y) in enumerate(palms):
    tilt = math.radians(14 + 6 * (k % 3))
    z = height(x, y)
    add("primitive_cylinder_add", (x, y, z + 3.0), PLANK, rot=(tilt, 0, math.radians(40 * k)), radius=0.22, depth=6.5)
    add("primitive_ico_sphere_add", (x + 1.0 * math.sin(40 * k), y, z + 6.2), PALM, radius=1.6).scale = (1.4, 1.4, 0.5)

# jungle at the front corners
for k in range(10):
    x, y = -40 + k * 8.0, -44 - (k % 2) * 3
    add("primitive_ico_sphere_add", (x, y, height(x, y) + 3), JUNGLE, radius=4.0)

# sun from the west, slant camera from the south
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(-70))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 30
cam.location = (0, -40, 26)
cam.rotation_euler = (math.radians(60), 0, 0)
sc.collection.objects.link(cam); sc.camera = cam

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.62, 0.80, 0.92)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.resolution_x, sc.render.resolution_y = 1344, 768
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
