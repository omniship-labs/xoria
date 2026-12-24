"""Build the snowy ridge land to docs/import-format.md.

    Blender -b -P art/lands/snowy_ridge/scripts/snowy_ridge_land.py

Needs textures/ground.png (snowy_ridge_textures.py). Writes models/snowy_ridge.blend,
assets/art/snowy_ridge/snowy_ridge.glb and previews in renders/. The Ice Hall, the cut lake and
the peaks with their frozen fall stand beyond the north edge, which is the board's north rim.

Every colour and the ground picture go through the shared palette (art/tools/palette.py), solid
things shade smooth (kit.Shape), apart from the craggy peaks, which keep their facets. Its animals
live in assets/art/animals/ (art/animals/scripts/).
"""
import math, os, random, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parent))
from kit import Shape, blob, box, disc, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
sys.path.insert(0, os.path.join(repo, "art/tools"))
import palette  # noqa: E402

LAND = "snowy_ridge"
art = os.path.join(repo, "art/lands/snowy_ridge")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(84)


def linear(rgb):
    """Every colour picked in this script, pulled onto the shared palette."""
    return palette.linear(palette.grade(rgb, LAND))


# The ground picture, graded onto the palette; the .glb carries the graded copy.
os.makedirs(os.path.join(art, "textures/graded"), exist_ok=True)
palette.grade_image(os.path.join(art, "textures/ground.png"), os.path.join(art, "textures/graded/ground.png"), LAND)
GROUND = material("ground", os.path.join(art, "textures/graded/ground.png"))
PLAIN = material("plain-vcol")
NEEDLES = material("needles-vcol")  # the game sways these in the wind
GLOW = material("glow-vcol", emit=1.0)  # lantern light

SNOW, SNOW_SHADE = linear((244, 247, 252)), linear((206, 218, 238))
ICE, ICE_DEEP, WATER = linear((168, 208, 232)), linear((104, 156, 198)), linear((34, 74, 112))
SLATE, ROCK = linear((92, 100, 116)), linear((116, 122, 134))
WOOD, DARK_WOOD = linear((134, 92, 58)), linear((88, 62, 44))
WARM = linear((255, 186, 86))


def place(name, mesh, at=(0, 0, 0), turn=0.0, scale=(1, 1, 1)):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler, o.scale = at, (0, 0, turn), scale
    scene.collection.objects.link(o)
    return o


centres = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
for i, (x, y) in enumerate(centres):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, 0)
    scene.collection.objects.link(e)

# The ground: one painted picture, flat.
# The river (decision, 24 Dec): the glacier's meltwater leaves the cut lake and runs down the lane between
# the middle and right panes to the village green's river, and with it on to the lands beyond.
RIVER, RIVER_HALF, RIVER_Z = 2.0, 0.2, -0.03


def river(y):
    """The river's left and right bank at y."""
    x = RIVER + 0.05 * math.sin(1.9 * y + 0.6) + 0.03 * math.sin(4.3 * y)
    half = RIVER_HALF + 0.03 * math.sin(3.1 * y + 1.2)
    return x - half, x + half


g = Shape()
rows = [-6 + 0.25 * k for k in range(49)]
for y0, y1 in zip(rows, rows[1:]):
    (a0, b0), (a1, b1) = river(y0), river(y1)
    for quad in ([(-6, y0, 0), (a0, y0, 0), (a1, y1, 0), (-6, y1, 0)], [(b0, y0, 0), (6, y0, 0), (6, y1, 0), (b1, y1, 0)]):
        g.face(quad, GROUND, (1, 1, 1), [((x + 6) / 12, (y + 6) / 12) for x, y, _z in quad])
place("ground", g.mesh("ground"))

water = Shape()
STILL = material("water-vcol")  # the game ripples it
bed = Shape()
for y0, y1 in zip(rows, rows[1:]):  # clear water between banks of old ice
    (a0, b0), (a1, b1) = river(y0), river(y1)
    m0, m1 = (a0 + b0) / 2, (a1 + b1) / 2
    pale, deep_ = linear((126, 186, 208)), linear((58, 128, 166))
    water.face([(a0, y0, RIVER_Z), (m0, y0, RIVER_Z), (m1, y1, RIVER_Z), (a1, y1, RIVER_Z)], STILL, [pale, deep_, deep_, pale])
    water.face([(m0, y0, RIVER_Z), (b0, y0, RIVER_Z), (b1, y1, RIVER_Z), (m1, y1, RIVER_Z)], STILL, [deep_, pale, pale, deep_])
    bed.face([(a0, y0, 0), (a0, y0, -0.12), (a1, y1, -0.12), (a1, y1, 0)], PLAIN, ICE)
    bed.face([(b0, y0, -0.12), (b0, y0, 0), (b1, y1, 0), (b1, y1, -0.12)], PLAIN, ICE)
    bed.face([(a0, y0, -0.12), (b0, y0, -0.12), (b1, y1, -0.12), (a1, y1, -0.12)], PLAIN, ICE_DEEP)
(a0, b0), (a1, b1) = river(6), (1.62, 2.38)  # out of the lake, over its sill
water.face([(a0, 6, RIVER_Z), (b0, 6, RIVER_Z), (b0, 6.06, 0.012), (a0, 6.06, 0.012)], STILL, linear((168, 210, 224)))
water.face([(a0, 6.06, 0.012), (b0, 6.06, 0.012), (b1, 6.6, 0.024), (a1, 6.6, 0.024)], STILL, linear((92, 158, 190)))
place("river_water", water.mesh("river_water"))
for y in (-5.62, -2.0, 2.0, 5.55):  # slabs of ice from the lake, laid across where the lanes cross
    for k in range(2):
        box(bed, (RIVER + 0.02 * (-1) ** k, y - 0.17 + 0.34 * k, 0.03), (0.78, 0.31, 0.08), PLAIN, SNOW if k else ICE,
            Matrix.Rotation(0.05 * (-1) ** k, 3, "Z"), 0.015, rng)
for k in range(26):  # snow lies along the banks
    y = -5.8 + 0.45 * k
    side = k % 2
    blob(bed, (river(y)[side] + (0.05 if side else -0.05), y, -0.03), 0.08 + 0.03 * math.sin(k * 2.3), PLAIN, SNOW, 0.5, seed=900 + k, rough=0.2)
place("river_bed", bed.mesh("river_bed"))

nav = Shape()
for line in (-6, -2, 2, 6):
    lo, hi = max(-6, line - 0.4), min(6, line + 0.4)
    nav.face([(lo, -6, 0.01), (hi, -6, 0.01), (hi, 6, 0.01), (lo, 6, 0.01)], PLAIN, SNOW_SHADE)
    nav.face([(-6, lo, 0.011), (6, lo, 0.011), (6, hi, 0.011), (-6, hi, 0.011)], PLAIN, SNOW_SHADE)
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))


# --- Marker poles, rope and ice lanterns round the panes ------------------------
posts = [(x, y) for x in (-5.85, -2, 2.34, 5.85) for y in (-5.85, -2, 2, 5.85)]
poles = Shape()
for i, (x, y) in enumerate(posts):
    tube(poles, (x, y, -0.45), (x, y, 0.62), 0.055, 0.045, 6, PLAIN, WOOD)
    blob(poles, (x, y, 0.58), 0.085, PLAIN, SNOW, 0.6, seed=i, rough=0.12)
    if i % 2 == 0:
        sx = 0.14 if x < 0 else -0.14
        tube(poles, (x, y, 0.54), (x + sx, y, 0.54), 0.018, 0.018, 4, PLAIN, DARK_WOOD)
        box(poles, (x + sx, y, 0.41), (0.11, 0.11, 0.15), GLOW, WARM)
        box(poles, (x + sx, y, 0.5), (0.15, 0.15, 0.035), PLAIN, DARK_WOOD)
# Rope sags between the poles along the outer edge only, so nothing crosses a mark.
ROPE = linear((180, 146, 100))
for side in range(4):
    turn = Matrix.Rotation(side * math.pi / 2, 3, "Z")
    for a, b in ((-5.85, -2), (-2, 2), (2, 5.85)):
        pts = [turn @ Vector((a + (b - a) * k / 6, -5.85, 0.5 - 0.16 * math.sin(math.pi * k / 6))) for k in range(7)]
        for p, q in zip(pts, pts[1:]):
            tube(poles, p, q, 0.014, 0.014, 3, PLAIN, ROPE)
place("poles", poles.mesh("poles"))


# --- Snowy pines --------------------------------------------------------------
def pine(seed, tiers=7):
    """About 8 m tall: a dark trunk and drooping tiers, each with snow lying on it."""
    r = random.Random(seed)
    s = Shape()
    tube(s, (0, 0, 0), (0, 0, 2.2), 0.3, 0.2, 7, PLAIN, linear((92, 62, 46)))
    for k in range(tiers):
        f = k / (tiers - 1)
        z = 1.5 + 5.6 * f
        radius = 2.3 * (1 - f) + 0.55
        n = 16
        rim = []
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * (k % 2)) / n + r.uniform(-0.08, 0.08)
            d = radius * (1.0 if i % 2 == 0 else 0.62) * r.uniform(0.86, 1.14)
            rim.append(Vector((math.cos(a) * d, math.sin(a) * d, z - (0.45 if i % 2 == 0 else 0.1))))
        tip = Vector((0, 0, z + 1.35))
        green = linear((52, 82, 66)) if k % 2 else linear((66, 98, 78))
        for i in range(n):
            a, b = rim[i], rim[(i + 1) % n]
            s.face([a, b, tip], NEEDLES, green)
            s.face([b, a, Vector((0, 0, z - 0.15))], NEEDLES, linear((34, 54, 46)))
            # Snow lies on the upper part of each tier, ragged at its lower edge.
            sa, sb = tip.lerp(a, 0.66 + r.uniform(-0.12, 0.14)), tip.lerp(b, 0.66 + r.uniform(-0.12, 0.14))
            lift = Vector((0, 0, 0.09))
            s.face([sa + lift, sb + lift, tip + lift], NEEDLES, SNOW if i % 3 else SNOW_SHADE)
    blob(s, (0, 0, 7.95), 0.2, NEEDLES, SNOW, 1.4, seed=seed)
    return s.mesh(f"pine{seed}")


kinds = [pine(3), pine(8, 8), pine(12, 6)]
spots = [(-5.45, 3.9), (-5.5, 0.6), (-5.35, -0.9), (-5.45, -3.4), (-5.4, -5.3), (5.45, 4.0), (5.5, -0.3),
         (5.35, -3.7), (5.4, -5.35), (-3.4, -5.55), (3.6, -5.55), (-0.6, -5.65), (5.55, 0.9), (-5.55, 1.7)]
# One scale for every land (#202): with a villager 1 m tall, the pines by the fields stand 2 to 3.5 m.
# They grow taller more than wider, as slim spruces, so they stay off the fields. The rng draws are
# the same as before, so nothing else on the land moves.
TALL, WIDE = 1.6, 1.2
for i, (x, y) in enumerate(spots):
    k = rng.uniform(0.17, 0.24) * (0.75 if y < -5 else 1)
    place(f"tree_{i}", kinds[i % 3], (x, y, 0), rng.uniform(0, 6.28),
          (k * WIDE, k * WIDE, k * TALL * rng.uniform(0.95, 1.2)))


# --- More pines: a thicker belt on both sides, and a stand behind the hall -------
def pine_at(name, x, y, k, tall=1.0, wide=1.0):
    place(name, kinds[rng.randrange(3)], (x, y, 0), rng.uniform(0, 6.28),
          (k * wide, k * wide, k * tall * rng.uniform(0.95, 1.2)))


for i, y in enumerate((5.6, 4.7, 3.1, 1.3, -1.4, -2.7, -4.3, -4.9)):
    pine_at(f"belt_w_{i}", -5.75 + rng.uniform(-0.15, 0.2), y + rng.uniform(-0.2, 0.2), rng.uniform(0.11, 0.18), 2.1, 1.3)
    pine_at(f"belt_e_{i}", 5.78 + rng.uniform(-0.15, 0.12), y + rng.uniform(-0.3, 0.3), rng.uniform(0.11, 0.18), 2.1, 1.3)
for i in range(34):  # behind and beside the hall and lake, at the foot of the peaks
    x = -6.0 + 12.0 * i / 33 + rng.uniform(-0.2, 0.2)
    y = rng.uniform(9.0, 10.1) if -5.8 < x < -1.2 else rng.uniform(10.0, 10.5)
    if 0.2 < x < 3.0:
        continue  # leave the frozen fall in view
    pine_at(f"back_{i}", x, y, rng.uniform(0.205, 0.34))


# --- The border with the pine wood (west): the snow breaks up into patches, the
# pines cross the line, and the wood's ferns and needles show through the snow.
# Reaches 1.2 m over the pine wood's edge, short of its fields.
border = Shape()
for i in range(190):
    y = rng.uniform(-6.0, 5.9)
    reach = rng.random() ** 1.5  # thick by the line, thinning westward
    x = -6.0 - 1.2 * reach + rng.uniform(-0.05, 0.2)
    size = (0.5 - 0.34 * reach) * rng.uniform(0.7, 1.2)
    # Low mounds, so they sit over the wood's grass and paths.
    blob(border, (x, y, -0.02), size, PLAIN, SNOW if i % 3 else SNOW_SHADE, 0.32, seed=400 + i, rough=0.3)
NEEDLE, FERN_GREEN = linear((150, 96, 52)), linear((92, 128, 66))
for i in range(260):  # fallen needles blown onto the ridge
    x = -6.0 + 1.3 * rng.random() ** 2
    y = rng.uniform(-5.9, 5.9)
    a = rng.uniform(0, 6.28)
    d, side = Vector((math.cos(a), math.sin(a), 0)) * 0.11, Vector((-math.sin(a), math.cos(a), 0)) * 0.016
    at = Vector((x, y, 0.04))
    border.face([at - d, at + side * 1.0 - d * 0.1, at + d, at - side - d * 0.1], PLAIN, NEEDLE)
for i in range(26):  # fern fronds poking through
    x = -6.0 + rng.uniform(-0.3, 0.55)
    y = rng.uniform(-5.7, 5.7)
    for k in range(5):
        a = k * 1.256 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * 0.05
        base = Vector((x, y, 0.02))
        tip = base + out * 0.3 + Vector((0, 0, 0.14))
        mid = base + out * 0.15 + Vector((0, 0, 0.14))
        for tri in ((base, mid - side, mid + side), (mid - side, tip, mid + side)):
            border.face(list(tri), NEEDLES, FERN_GREEN)
            border.face(list(tri)[::-1], NEEDLES, FERN_GREEN)
place("border_pine_wood", border.mesh("border"))
for i, y in enumerate((5.2, 2.2, -0.2, -2.9, -5.2)):
    pine_at(f"cross_{i}", -6.35 - rng.uniform(0, 0.45), y + rng.uniform(-0.3, 0.3), rng.uniform(0.15, 0.22), 1.6, 1.2)


# --- Slate rocks under snow caps -----------------------------------------------
def rock(seed, radius=0.45):
    s = Shape()
    blob(s, (0, 0, 0), radius, PLAIN, ROCK, 0.8, seed=seed, rough=0.28, above=0.55, snow=SNOW)
    return s.mesh(f"rock{seed}")


rocks = [rock(21), rock(34), rock(55)]
for i, (x, y, k) in enumerate(((-5.45, 2.6, 0.8), (5.5, 2.5, 0.95), (5.6, -2.2, 0.55), (-5.6, -2.1, 0.6), (-4.6, -5.6, 0.7),
                               (2.1, -5.65, 0.45), (4.8, -5.7, 0.8), (-5.65, 5.0, 0.6), (5.6, 5.2, 0.7))):
    place(f"rock_{i}", rocks[i % 3], (x, y, 0), rng.uniform(0, 6.28), (k, k, k))

# Snow drifts round the edge.
drifts = Shape()
for i in range(70):
    t = rng.uniform(-5.7, 5.7)
    edge = rng.uniform(5.68, 5.8)
    x, y = [(t, -edge), (edge, t), (-edge, t)][i % 3]
    if abs(x - RIVER) < 0.45:
        x += 0.9
    blob(drifts, (x, y, -0.04), rng.uniform(0.14, 0.28), PLAIN, SNOW, 0.45, seed=i, rough=0.15)
place("drifts", drifts.mesh("drifts"))


# --- The mason's things: a snowman, a sled of blocks, stacked blocks -------------
things = Shape()
for z, rr in ((0.0, 0.24), (0.3, 0.17), (0.54, 0.11)):
    blob(things, (1.95, -5.55, z), rr, PLAIN, SNOW, 1.0, seed=int(rr * 100), rough=0.06)
tube(things, (1.95, -5.62, 0.63), (1.95, -5.78, 0.61), 0.022, 0.004, 4, PLAIN, linear((230, 126, 48)))
tube(things, (1.95, -5.55, 0.69), (1.95, -5.55, 0.82), 0.075, 0.06, 8, PLAIN, DARK_WOOD)
for x in (-0.28, 0.28):
    tube(things, (-2.0 + x, -5.85, 0.06), (-2.0 + x, -5.15, 0.06), 0.03, 0.03, 4, PLAIN, DARK_WOOD)
box(things, (-2.0, -5.5, 0.14), (0.66, 0.55, 0.05), PLAIN, WOOD)
for dx, dz in ((-0.16, 0.28), (0.16, 0.28), (0.0, 0.5)):
    box(things, (-2.0 + dx, -5.5, dz), (0.27, 0.34, 0.22), PLAIN, ICE, jitter=0.02, rng=rng)
for i, (x, y, z) in enumerate(((5.55, 1.7, 0.13), (5.2, 1.75, 0.13), (5.38, 1.72, 0.37))):
    box(things, (x, y, z), (0.32, 0.38, 0.24), PLAIN, ICE, Matrix.Rotation(0.1 * i, 3, "Z"), 0.02, rng)
place("masons_things", things.mesh("things"))


# --- North rim: the Ice Hall, the cut lake, the peaks and the frozen fall --------
hall = Shape()
HX, HY = -3.6, 7.3
for row in range(5):
    for side_y, tone in ((-0.8, ICE), (0.8, ICE_DEEP)):
        x = -2.0 + (0.25 if row % 2 else 0)
        while x < 2.0:
            if not (side_y < 0 and row < 3 and abs(x + 0.25) < 0.42):  # the doorway
                box(hall, (HX + x + 0.25, HY + side_y, 0.18 + row * 0.33), (0.47, 0.22, 0.31), PLAIN,
                    ICE if rng.random() < 0.7 else ICE_DEEP, jitter=0.015, rng=rng)
            x += 0.5
    for side_x in (-2.0, 2.0):
        for y in (-0.45, 0.0, 0.45):
            box(hall, (HX + side_x, HY + y, 0.18 + row * 0.33), (0.22, 0.43, 0.31), PLAIN, ICE, jitter=0.015, rng=rng)
box(hall, (HX + 0.0, HY - 0.72, 0.52), (0.8, 0.06, 1.0), GLOW, WARM)  # light through the door
for wx in (-1.35, -0.75, 0.95, 1.5):
    box(hall, (HX + wx, HY - 0.93, 0.95), (0.26, 0.05, 0.42), GLOW, WARM)
ridge = 2.35
for a, b in (((HY - 1.05), HY), ((HY + 1.05), HY)):
    quad = [(HX - 2.25, a, 1.68), (HX + 2.25, a, 1.68), (HX + 2.25, b, ridge), (HX - 2.25, b, ridge)]
    hall.face(quad if a < b else quad[::-1], PLAIN, SNOW if a < b else SNOW_SHADE)
    under = [(x_, y_, z_ - 0.03) for x_, y_, z_ in quad]  # the eaves from below
    hall.face(under[::-1] if a < b else under, PLAIN, ICE_DEEP)
for x in (-2.25, 2.25):
    tri = [(HX + x, HY - 1.05, 1.68), (HX + x, HY + 1.05, 1.68), (HX + x, HY, ridge)]
    hall.face(tri if x > 0 else tri[::-1], PLAIN, ICE_DEEP)
for i in range(30):  # icicles under the front eave
    x = HX - 2.15 + 4.3 * i / 29 + rng.uniform(-0.04, 0.04)
    tube(hall, (x, HY - 1.03, 1.68), (x, HY - 1.03, 1.68 - rng.uniform(0.1, 0.32)), 0.028, 0.002, 4, PLAIN, ICE)
for i in range(24):
    blob(hall, (HX + rng.uniform(-2.6, 2.6), HY + rng.choice((-1.05, 1.05)) + rng.uniform(-0.1, 0.1), -0.05),
         rng.uniform(0.18, 0.32), PLAIN, SNOW, 0.5, seed=200 + i, rough=0.12)
place("ice_hall", hall.mesh("hall"))

lake = Shape()
LX, LY, RX, RY = 2.0, 8.1, 3.3, 1.7
disc(lake, (LX, LY, 0.012), RX, RY, PLAIN, ICE_DEEP, 36, 0.03, 3)
disc(lake, (LX - 0.2, LY + 0.1, 0.018), RX * 0.66, RY * 0.66, PLAIN, linear((66, 116, 164)), 28, 0.1, 4)
for gx in range(3):  # the masons' cut squares: a small echo of the board
    for gy in range(3):
        x, y = LX - 0.3 + gx * 0.55, LY - 0.55 + gy * 0.5
        lake.face([(x, y, 0.03), (x + 0.38, y, 0.03), (x + 0.38, y + 0.34, 0.03), (x, y + 0.34, 0.03)], PLAIN, WATER)
for i in range(20):  # white cracks
    a = rng.uniform(0, 6.28)
    p = Vector((LX, LY, 0.026)) + Vector((math.cos(a) * RX, math.sin(a) * RY, 0)) * rng.uniform(0.3, 0.9)
    q = p + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.4, 0.4), 0))
    side = (q - p).normalized().cross(Vector((0, 0, 1))) * 0.018
    lake.face([p - side, q - side * 0.2, q + side * 0.2, p + side], PLAIN, SNOW)
for i in range(30):  # cut blocks ringed round it
    a = 2 * math.pi * i / 30
    x, y = LX + math.cos(a) * (RX + 0.14), LY + math.sin(a) * (RY + 0.12)
    if abs(x - RIVER) < 0.5 and y < LY:  # open where the river leaves
        continue
    turn = Matrix.Rotation(math.atan2(math.cos(a) * RY, -math.sin(a) * RX), 3, "Z")
    box(lake, (x, y, 0.13), (0.44, 0.3, 0.26), PLAIN, ICE, turn, 0.025, rng)
    box(lake, (x, y, 0.29), (0.4, 0.27, 0.07), PLAIN, SNOW, turn, 0.03, rng)
place("cut_lake", lake.mesh("lake"))


# The peaks themselves are art/island/scripts/peaks.py: one mass of rock out to the island's rim, which
# the island's fill carries (decision, 24 Dec), so it can be flown round. Their front lies behind this fall:
fall = Shape()
steps = [(1.1, 11.0, 3.5, 0.28), (1.2, 10.35, 2.7, 0.34), (1.35, 9.95, 1.5, 0.42), (1.5, 9.75, 0.5, 0.56), (1.6, 9.45, 0.03, 0.9)]
for (x0, y0, z0, w0), (x1, y1, z1, w1) in zip(steps, steps[1:]):
    for k in range(4):
        u0, u1 = k / 4 - 0.5, (k + 1) / 4 - 0.5
        bulge = -0.08 if k % 2 else 0.0
        fall.face([(x0 + u0 * w0 * 2, y0 + bulge, z0), (x1 + u0 * w1 * 2, y1 + bulge, z1),
                   (x1 + u1 * w1 * 2, y1, z1), (x0 + u1 * w0 * 2, y0, z0)], PLAIN, SNOW if k % 2 else ICE)
for i in range(16):
    x = 1.2 + rng.uniform(-0.5, 0.5)
    z = rng.uniform(1.4, 3.2)
    y = 10.5 - (3.0 - z) * 0.3
    tube(fall, (x, y - 0.15, z), (x, y - 0.18, z - rng.uniform(0.25, 0.7)), 0.06, 0.004, 4, PLAIN, ICE)
for i in range(14):
    blob(fall, (1.6 + rng.uniform(-1.1, 1.1), 9.5 + rng.uniform(-0.25, 0.3), -0.05), rng.uniform(0.16, 0.34),
         PLAIN, SNOW, 0.6, seed=300 + i, rough=0.15)
place("frozen_fall", fall.mesh("fall"))

# Snow field under the north rim.
rim = Shape()
rim.face([(-6, 6, -0.005), (6, 6, -0.005), (6, 12.6, -0.005), (-6, 12.6, -0.005)], PLAIN, linear((226, 233, 246)))
place("north_snow", rim.mesh("north_snow"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/snowy_ridge")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/snowy_ridge.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/snowy_ridge/snowy_ridge.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False)
# Godot takes the ground picture out of the .glb as snowy_ridge_ground.png; keep it in step.
import shutil  # noqa: E402
shutil.copyfile(os.path.join(art, "textures/graded/ground.png"), os.path.join(repo, "assets/art/snowy_ridge/snowy_ridge_ground.png"))
if "--no-previews" in sys.argv:
    raise SystemExit(0)

# Previews: the play view's slant and the view from straight above.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.45, 0.56, 0.74, 1)
bg.inputs["Strength"].default_value = 0.75
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 2.4, (1.0, 0.86, 0.74), 0.03
sun.rotation_euler = (math.radians(55), 0, math.radians(68))  # low dawn sun from the east
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 34),
                                     ("painting", 74, (1600, 912), 2.0, 27)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 12.3, 68 if name == "slant" else 40
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/snowy_ridge_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
