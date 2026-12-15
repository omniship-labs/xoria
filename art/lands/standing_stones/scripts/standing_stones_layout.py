"""Rough 3D layout of the standing stones for painting over, in metres as the game has it.

    SS_LAYOUT=grid SS_VIEW=slant /Applications/Blender.app/Contents/MacOS/Blender -b -P art/lands/standing_stones/scripts/standing_stones_layout.py

The 12 m land, bottom right of the board: a windswept heath at dusk. North is the pirate cove
(its sand, and the path off its south bridge at x 0.6), west the jungle falls (its slim mountain
stands just past the west edge at y -5), east and south the island's cliff edge.

SS_LAYOUT=grid (default): nine round turf fields in a loose 3 by 3, with a great ring of tall
stones round the whole board. SS_LAYOUT=henge: the centre field with the other eight round it in a
circle, inside a bank and ditch, a great stone in each gap between the outer fields.
Both: a dark tarn in the south-east corner, and a burn from it running north into the cove's bay.
SS_VIEW=slant (default, low from the north-west) or top. Renders flat colours to ComfyUI's input
folder as xoria_ss_<layout>_<view>.png.
"""
import math, os, random
import bpy, bmesh

LAYOUT = os.environ.get("SS_LAYOUT", "grid")
VIEW = os.environ.get("SS_VIEW", "slant")
OUT = os.path.expanduser("~/dev/ComfyUI/input/xoria_ss_%s_%s.png" % (LAYOUT, VIEW))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


HEATH, FIELD, PATH, WATER, STONE, CLIFF, SAND, JUNGLE, MOUNT, BANK = (
    mat("heath", (0.36, 0.24, 0.40)), mat("field", (0.50, 0.66, 0.32)),
    mat("path", (0.50, 0.44, 0.34)), mat("water", (0.10, 0.14, 0.26)),
    mat("stone", (0.55, 0.55, 0.58)), mat("cliff", (0.40, 0.36, 0.34)),
    mat("sand", (0.86, 0.80, 0.62)), mat("jungle", (0.12, 0.36, 0.18)),
    mat("mount", (0.36, 0.40, 0.28)), mat("bank", (0.44, 0.40, 0.30)))

FIELD_R = 1.35
if LAYOUT == "henge":
    FIELD_R = 1.15
    # centre field, the other eight round it, the corners pulled in to make a circle
    FIELDS = [(0.0, 0.0, 0.25)]
    for k, (gx, gy) in enumerate([(-1, 1), (0, 1), (1, 1), (-1, 0), (1, 0), (-1, -1), (0, -1), (1, -1)]):
        a = math.atan2(gy, gx)
        FIELDS.append((3.75 * math.cos(a), 3.75 * math.sin(a), 0.15 + 0.08 * (k % 3)))
    FIELDS = [FIELDS[i] for i in (1, 2, 3, 4, 0, 5, 6, 7, 8)]
    RING_R, RING_N = 5.45, 8
    RING_A0 = math.pi / 8                     # a great stone in each gap between outer fields
else:
    FIELDS = [(-4.0, 3.9, 0.35), (-0.2, 4.2, 0.25), (3.6, 3.8, 0.15),
              (-4.1, 0.1, 0.30), (-0.1, 0.0, 0.45), (3.7, 0.2, 0.25),
              (-3.8, -3.9, 0.20), (0.0, -4.1, 0.30), (3.5, -3.6, 0.15)]
    RING_R, RING_N, RING_A0 = 5.75, 14, 0.1

TARN = (4.7, -4.9, 1.0)


def burn_x(y):
    """The burn from the tarn north to the cove, down the east strip."""
    return 5.25 + 0.3 * math.sin(y * 0.9)


def mountain(x, y):                         # the jungle falls' slim mountain, past the west edge
    dx, dy = (x + 7.0) / 1.6, (y + 4.95) / 1.6
    return 12.5 * math.exp(-(dx * dx + dy * dy) ** 0.8)


def ground(x, y):
    h = 0.25 + 0.22 * math.sin(x * 0.6 + 0.4) * math.cos(y * 0.5 - 0.3)
    if LAYOUT == "henge":                   # the bank and ditch round the circle
        r = math.hypot(x, y)
        h += 0.45 * math.exp(-((r - 5.0) / 0.35) ** 2) - 0.25 * math.exp(-((r - 4.55) / 0.2) ** 2)
    for fx, fy, fz in FIELDS:
        d = math.hypot(x - fx, y - fy)
        w = max(0.0, 1 - max(0.0, d - FIELD_R) / 0.8)
        h = h * (1 - w) + fz * w
    if y > 6:                               # the cove's beach, down to the sand
        h *= max(0.0, 1 - (y - 6) / 1.5)
    h = max(h, mountain(x, y))
    if x > 6 or y < -6:                     # the island's cliff edge
        h -= 4.0 * min(1.0, max(x - 6, -6 - y) / 0.5)
    return h


def kind(x, y):
    if mountain(x, y) > 0.9:
        return "mount"
    if x < -6.3:
        return "jungle"
    if y > 6.4:
        return "sand"
    if x > 6.05 or y < -6.05:
        return "cliff"
    if math.hypot(x - TARN[0], y - TARN[1]) < TARN[2]:
        return "water"
    if TARN[1] < y < 6.6 and abs(x - burn_x(y)) < 0.22:
        return "water"
    for fx, fy, _ in FIELDS:
        if math.hypot(x - fx, y - fy) < FIELD_R:
            return "field"
    if abs(x - 0.6) < 0.35 and y > 4.4:     # the path in from the cove's south bridge
        return "path"
    for fx, fy, _ in FIELDS:
        if math.hypot(x - fx, y - fy) < FIELD_R + 0.4:
            return "path"
    if LAYOUT == "henge" and 4.75 < math.hypot(x, y) < 5.25:
        return "bank"
    return "heath"


N, SIZE = 240, 36.0
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=N, y_segments=N, size=SIZE / 2)
for v in bm.verts:
    v.co.z = ground(v.co.x, v.co.y)
me = bpy.data.meshes.new("ground"); bm.to_mesh(me); bm.free()
ob = bpy.data.objects.new("ground", me); sc.collection.objects.link(ob)
order = ["heath", "field", "path", "water", "stone", "cliff", "sand", "jungle", "mount", "bank"]
for m in (HEATH, FIELD, PATH, WATER, STONE, CLIFF, SAND, JUNGLE, MOUNT, BANK):
    me.materials.append(m)
for p in me.polygons:
    p.material_index = order.index(kind(p.center.x, p.center.y))
    p.use_smooth = True
bm = bmesh.new(); bm.from_mesh(me)            # nothing past the island's edge: clouds below
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().x > 6.6 or f.calc_center_median().y < -6.6],
                 context="FACES")
bm.to_mesh(me); bm.free()


def add(prim, loc, mat_, **kw):
    getattr(bpy.ops.mesh, prim)(location=loc, **kw)
    o = bpy.context.object; o.data.materials.append(mat_)
    return o


random.seed(7)
# the great ring: tall grey slabs, broad faces turned to the middle
for k in range(RING_N):
    a = RING_A0 + 2 * math.pi * k / RING_N
    x, y = RING_R * math.cos(a), RING_R * math.sin(a)
    if abs(x) > 5.9 or abs(y) > 5.9:
        x, y = max(-5.85, min(5.85, x)), max(-5.85, min(5.85, y))
    hgt = random.uniform(1.9, 2.7) if LAYOUT == "henge" else random.uniform(1.6, 2.4)
    if random.random() < 0.15:          # one or two have fallen
        o = add("primitive_cube_add", (x, y, ground(x, y) + 0.2), STONE, size=1)
        o.scale = (hgt, 0.55, 0.35); o.rotation_euler = (0, 0, a + 0.4)
        continue
    o = add("primitive_cube_add", (x, y, ground(x, y) + hgt / 2 - 0.1), STONE, size=1)
    o.scale = (0.32, 0.7, hgt); o.rotation_euler = (random.uniform(-0.06, 0.06), random.uniform(-0.06, 0.06), a)

# a few lone stones and low gorse bushes on the heath, never on a field
for _ in range(400):
    x, y = random.uniform(-6, 6), random.uniform(-6, 6.3)
    if kind(x, y) != "heath":
        continue
    if all(math.hypot(x - fx, y - fy) > FIELD_R + 0.6 for fx, fy, _ in FIELDS):
        o = add("primitive_ico_sphere_add", (x, y, ground(x, y) + 0.1), JUNGLE if random.random() < 0.3 else BANK,
                radius=random.uniform(0.15, 0.3), subdivisions=1)
        o.scale = (1.3, 1.3, 0.6)

# the jungle past the west edge, and the cove's palms past the north
for _ in range(60):
    x, y = random.uniform(-14, -6.6), random.uniform(-7, 8)
    if mountain(x, y) > 3:
        continue
    o = add("primitive_ico_sphere_add", (x, y, ground(x, y) + 2.2), JUNGLE, radius=1.0, subdivisions=2)
    o.scale = (1.2, 1.2, 0.6)
for _ in range(14):
    x, y = random.uniform(-5, 6), random.uniform(9.5, 13)
    add("primitive_cylinder_add", (x, y, 1.2), BANK, radius=0.08, depth=2.4)
    o = add("primitive_ico_sphere_add", (x, y, 2.5), JUNGLE, radius=0.7, subdivisions=1)
    o.scale = (1.3, 1.3, 0.4)
# the cove's water past the beach
sea = add("primitive_plane_add", (0, 13.5, 0.02), mat("sea", (0.25, 0.62, 0.66)), size=1)
sea.scale = (30, 9, 1)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3; sun.rotation_euler = (math.radians(75), 0, math.radians(-100))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam); sc.camera = cam
if VIEW == "top":
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 15.5
    cam.location = (0, 0, 40); cam.rotation_euler = (0, 0, 0)
    sc.render.resolution_x = sc.render.resolution_y = 1024
else:
    # low from the north, as from the pirate cove: the board in front, the island's corner and
    # the clouds behind on the left, the jungle mountain behind on the right
    cam.data.lens = 26
    cam.location = (-3.0, 17.0, 13.0)
    aim = bpy.data.objects.new("aim", None); sc.collection.objects.link(aim)
    aim.location = (0.3, -1.2, 0.8)
    t = cam.constraints.new("TRACK_TO"); t.target = aim
    t.track_axis = "TRACK_NEGATIVE_Z"; t.up_axis = "UP_Y"
    sc.render.resolution_x, sc.render.resolution_y = 1344, 768

world = bpy.data.worlds.new("w"); sc.world = world
world.color = (0.42, 0.38, 0.55)
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_shadows = True; sh.show_cavity = True
sh.background_type = "WORLD"
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("wrote", OUT)
