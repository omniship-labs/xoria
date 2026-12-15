"""Rough 3D layout of the jungle falls for painting over, in metres as the game has it.

    /Applications/Blender.app/Contents/MacOS/Blender -b -P art/lands/jungle_falls/scripts/jungle_falls_layout.py

The 12 m land, bottom centre of the board. Nine loose clearings (fields) at their own heights,
set a little west of the grid so the east strip can carry the village green's river branch south
to the pool. One slim, tall jungle mountain stands at the south-east corner, mostly past the
board's south edge, and a tall thin fall drops from high on it into the pool. The pool spills off
the island's south edge. Dense jungle crowns everywhere else, never on a field.
JF_VIEW=slant (default, low from the north-west) or top. Renders flat colours to ComfyUI's input
folder as xoria_jf_<view>.png.
"""
import math, os, random
import bpy, bmesh

VIEW = os.environ.get("JF_VIEW", "slant")
OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_jf_%s.png" % VIEW)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


FLOOR, FIELD, LANE, WATER, ROCK, TRUNK, CANOPY, CANOPY2, FALL, NEIGH = (
    mat("floor", (0.16, 0.34, 0.18)), mat("field", (0.50, 0.62, 0.34)),
    mat("lane", (0.46, 0.38, 0.26)), mat("water", (0.20, 0.66, 0.66)),
    mat("rock", (0.42, 0.40, 0.36)), mat("trunk", (0.30, 0.22, 0.16)),
    mat("canopy", (0.12, 0.42, 0.20)), mat("canopy2", (0.22, 0.52, 0.22)),
    mat("fall", (0.95, 0.98, 1.0)), mat("neigh", (0.55, 0.62, 0.45)))

# Field middles and heights (x east, y north, z up), loose and a little west of the grid.
FIELDS = [(-4.2, 4.1, 0.9), (-0.6, 4.4, 1.3), (2.9, 3.9, 0.7),
          (-4.4, 0.5, 0.4), (-0.9, 0.7, 0.9), (2.6, 0.3, 0.3),
          (-4.0, -3.4, 0.1), (-0.5, -3.2, 0.5), (2.4, -3.0, 0.2)]
FIELD_R = 1.5
POOL = (4.4, -4.6, 1.35)            # x, y, radius
PEAK = (5.2, -9.0, 17.0)            # the mountain's top, past the south edge
FALL_TOP = (5.0, -7.9, 12.5)


def river_x(y):
    """The village green's south branch: in at the north edge, x 5.7, down the east strip to the pool."""
    return 5.6 - 0.35 * math.sin(y * 0.7) - max(0.0, (1.0 - y) * 0.12)


def mountain(x, y):
    dx, dy = (x - PEAK[0]) / 2.7, (y - PEAK[1]) / 2.4
    return PEAK[2] * math.exp(-(dx * dx + dy * dy) ** 0.85)


def ground(x, y):
    h = 0.35 * math.sin(x * 0.7 + 1.0) * math.cos(y * 0.55) + 0.25
    for fx, fy, fz in FIELDS:
        d = math.hypot(x - fx, y - fy)
        w = max(0.0, 1 - max(0.0, d - FIELD_R) / 1.3)
        h = h * (1 - w) + fz * w
    h = max(h, mountain(x, y))
    if abs(x) > 6 or abs(y) > 6:          # neighbours stay low; past the south edge, the island drops
        if y < -6 and not (2 < x < 9):
            h -= 3.0 * min(1.0, (-6 - y) / 0.6)
    return h


def kind(x, y):
    if mountain(x, y) > 1.2:
        return "floor"
    if math.hypot(x - POOL[0], y - POOL[1]) < POOL[2]:
        return "water"
    if -4.6 < y < 6.5 and abs(x - river_x(y)) < 0.35:
        return "water"
    if 3.6 < x < 4.6 and -7.5 < y < -5.8:        # the pool's spill toward the south edge
        return "water"
    for fx, fy, _ in FIELDS:
        if math.hypot(x - fx, y - fy) < FIELD_R:
            return "field"
    for fx, fy, _ in FIELDS:
        if math.hypot(x - fx, y - fy) < FIELD_R + 0.55:
            return "lane"
    if abs(x) > 6.2 or abs(y) > 6.2:
        return "neigh" if y > -6 else "floor"
    return "floor"


N, SIZE = 260, 40.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = ground(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
order = ["floor", "field", "lane", "water", "rock", "neigh"]
for m in (FLOOR, FIELD, LANE, WATER, ROCK, NEIGH):
    me.materials.append(m)
for p in me.polygons:
    c = p.center
    k = kind(c.x, c.y)
    if k == "floor" and mountain(c.x, c.y) > 6 and (c.x - PEAK[0]) < 0.6 and abs(c.x - FALL_TOP[0]) < 2.6:
        k = "rock"                              # bare rock behind the fall
    p.material_index = order.index(k)
    p.use_smooth = True


def add(prim, loc, mat_, **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o


def clear(x, y, r):
    if math.hypot(x - POOL[0], y - POOL[1]) < POOL[2] + r:
        return False
    if -5 < y < 6.5 and abs(x - river_x(y)) < 0.4 + r * 0.6:
        return False
    return all(math.hypot(x - fx, y - fy) > FIELD_R + 0.4 + r * 0.7 for fx, fy, _ in FIELDS)


def tree(x, y, s):
    z = ground(x, y)
    add("primitive_cylinder_add", (x, y, z + 1.5 * s), TRUNK, radius=0.12 * s, depth=3.0 * s)
    o = add("primitive_ico_sphere_add", (x, y, z + 3.1 * s), random.choice((CANOPY, CANOPY2)),
            radius=1.1 * s, subdivisions=2)
    o.scale = (1.25, 1.25, 0.6)


random.seed(11)
placed = 0
for k in range(2600):
    x, y = random.uniform(-9, 10), random.uniform(-11, 9)
    s = random.uniform(0.75, 1.05)
    if mountain(x, y) > 9 or not clear(x, y, 1.1 * s):
        continue
    tree(x, y, s); placed += 1
    if placed > 120:
        break

# the tall thin fall: a ribbon from high on the mountain down into the pool
fx, fy, fz = FALL_TOP
px, py = POOL[0], POOL[1] - 0.5
L = math.hypot(fz - 0.3, fy - py)
fall = add("primitive_cube_add", ((fx + px) / 2, (fy + py) / 2, (fz + 0.3) / 2), FALL, size=1)
fall.scale = (0.7, 0.12, L)
fall.rotation_euler = (-math.atan2(py - fy, fz - 0.3), 0, 0)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 4; sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam); sc.camera = cam
if VIEW == "top":
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 15.5
    cam.location = (0, 0, 40); cam.rotation_euler = (0, 0, 0)
    sc.render.resolution_x = sc.render.resolution_y = 1024
else:
    # low from the north-west, as from the village green: the board in front, the mountain behind
    cam.data.lens = 26
    cam.location = (-15.0, 19.0, 21.0)
    aim = bpy.data.objects.new("aim", None); sc.collection.objects.link(aim)
    aim.location = (1.0, -2.5, 4.0)
    t = cam.constraints.new("TRACK_TO"); t.target = aim
    t.track_axis = "TRACK_NEGATIVE_Z"; t.up_axis = "UP_Y"
    sc.render.resolution_x, sc.render.resolution_y = 1344, 768

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.80, 0.88, 0.90)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
