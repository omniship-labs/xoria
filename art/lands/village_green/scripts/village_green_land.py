"""Build the village green land to docs/import-format.md.

    Blender -b -P art/lands/village_green/scripts/village_green_land.py

Needs the textures from village_green_textures.py. Writes models/village_green.blend,
assets/art/village_green/village_green.glb and previews in renders/.

The picked concept is vg-farm-free s101 (decision, 15 Dec): nine farm plots between stone-edged
canals, in the warmest gold light. The canals are the grid lines. Wheat with a standing fringe,
vegetable rows and hay meadow, and one plot is the mill yard: the Bell Mill stands on its outer
corner (north-east), where the snowmelt river splits (decision, 15 Dec): the main branch leaves
east for the pirate cove and a smaller branch runs south along the east edge to the jungle falls.
The snowmelt comes in from the snowy ridge at the north end of the west inner canal. Field
middles stay flat at height 0 until fields can carry their own heights (#185).
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/village_green")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(27)

GROUND = material("ground", os.path.join(tex, "ground.png"))
STONE_T = material("stone", os.path.join(tex, "stone.png"))
THATCH_T = material("thatch", os.path.join(tex, "thatch.png"))
PLAIN = material("plain-vcol")
WATER = material("water-vcol")  # the game swaps in its still-water shader
CROP = material("fern-vcol")  # standing wheat, hedges and leaves: the game sways these

WHITE, WHITE_SHADE = linear((236, 228, 210)), linear((206, 196, 178))
WOOD, WOOD_DARK, WOOD_PALE = linear((122, 86, 54)), linear((86, 60, 40)), linear((176, 140, 98))
IRON = linear((44, 42, 40))
STONE, STONE_DARK = linear((176, 166, 146)), linear((130, 122, 108))
WHEAT = [linear((214, 170, 78)), linear((226, 186, 92)), linear((198, 150, 66))]
HAY = [linear((198, 170, 96)), linear((182, 154, 84))]
LEAF = [linear((86, 132, 60)), linear((104, 148, 70)), linear((74, 118, 54))]
CABBAGE = [linear((120, 168, 98)), linear((98, 150, 90))]
BARLEY = [linear((224, 206, 150)), linear((210, 192, 136)), linear((232, 216, 166))]
PUMPKIN = [linear((222, 120, 44)), linear((206, 104, 36))]
BERRY = linear((196, 40, 44))
FLOWERS = [linear((210, 54, 48)), linear((90, 120, 200)), linear((244, 240, 230)), linear((240, 204, 60))]
WOOL = linear((232, 226, 212))
SILVER = linear((70, 190, 200))  # bright clear turquoise, as in cliff falls: a dark water colour only shows the warm sky
BUNTING = [linear((196, 72, 56)), linear((236, 198, 90)), linear((232, 226, 212)), linear((92, 128, 168))]
SACK = linear((206, 186, 150))


def both(s, pts, mat, colour, uvs=None):
    """A face seen from both sides (roofs and gables, whatever their winding)."""
    s.face(pts, mat, colour, uvs)
    s.face(pts[::-1], mat, colour, uvs[::-1] if uvs else None)


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


CENTRES = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
# Decision (15 Dec): every plot a different crop. 0 wheat, 1 cabbage rows, 2 pumpkins;
# 3 farmyard, 4 sheep meadow, 5 carrots; 6 strawberries, 7 wildflowers, 8 barley
CROPS = ["wheat", "rows", "pumpkin", "yard", "meadow", "carrots", "berries", "flowers", "barley"]
FLAT = 1.75  # the clear circle in each field's middle stays at height 0
HW = 0.32  # half the width of a canal
# The board's rock island tops out at -0.05 under every land, so nothing below that shows:
# the canals sit shallow, and the plots and stone lips rise round them instead.
WATER_Z, BED_Z = -0.03, -0.045


def canals():
    """The canals as segments (x0, y0, x1, y1): the inner grid lines, the north edge from the
    snowmelt inlet to the mill, and the east edge from the mill south to the jungle falls."""
    out = []
    for line in (-2.0, 2.0):
        out.append((line, -6.0, line, 6.0))      # north-south inner canals
        out.append((-5.3, line, 6.0, line))      # east-west inner canals, from a sluice by the west lane
    out.append((-2.0, 6.0 - HW, 6.0, 6.0 - HW))  # the river along the north edge
    out.append((6.0 - HW, 6.0, 6.0 - HW, -6.0))  # the south branch along the east edge
    return out


CANALS = canals()


def canal_dist(x, y):
    best = 9.0
    for x0, y0, x1, y1 in CANALS:
        (xa, xb), (ya, yb) = sorted((x0, x1)), sorted((y0, y1))
        if xa == xb:
            d = abs(x - xa) + max(0.0, ya - y, y - yb)
        else:
            d = abs(y - ya) + max(0.0, xa - x, x - xb)
        best = min(best, d)
    return best


def height(x, y):
    """Plots rise a little from their flat middles toward their edges; the canals cut down
    between them with a stone lip either side."""
    d = min(math.hypot(x - cx, y - cy) for cx, cy in CENTRES)
    swell = smoothstep(FLAT, 2.5, d) * (0.14 + 0.05 * math.sin(0.9 * x + 0.4) * math.cos(0.7 * y))
    c = canal_dist(x, y)
    lip = 0.16 * math.exp(-((c - HW - 0.08) / 0.09) ** 2)
    cut = 1 - smoothstep(HW - 0.06, HW + 0.02, c)
    h = swell + lip
    return h * (1 - cut) + BED_Z * cut


def ground_mesh(name, x0, x1, y0, y1, step, mat, uv_of):
    bm = bmesh.new()
    nx, ny = round((x1 - x0) / step), round((y1 - y0) / step)
    grid = [[bm.verts.new((x0 + i * step, y0 + j * step, height(x0 + i * step, y0 + j * step)))
             for j in range(ny + 1)] for i in range(nx + 1)]
    uv = bm.loops.layers.uv.new()
    for i in range(nx):
        for j in range(ny):
            f = bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
            f.smooth = True
            for loop in f.loops:
                loop[uv].uv = uv_of(loop.vert.co)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


# --- Field empties: on the ground at each field's centre. ---------------------
# Decision (15 Dec): the farmhouse stands on field 3, and the mark played there leans against its
# wall. Field 3's empty carries the tilt, and the game leans the mark with it (#203).
LEAN = math.radians(18)  # keeps the raised middle under 0.5 m, so the land is still framed as flat
for i, (x, y) in enumerate(CENTRES):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, 0)
    if i == 3:  # tilted up toward the farmhouse wall on the west, its low edge on the ground
        e.rotation_euler = (0, LEAN, 0)  # surface turned to face east, so its west edge rises against the wall
        e["field_offset"] = [0.35, 0.0]
        e["field_height"] = 1.5 * math.sin(LEAN)
    scene.collection.objects.link(e)

# --- Ground: one painted picture over the whole 12 m land. ----------------------------------
place("ground", ground_mesh("ground", -6, 6, -6, 6, 0.125, GROUND, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))

# Where the north and east canals meet the land's edge, a stone wall closes the cut, so the
# neighbours' ground (at height 0) never shows a gap.
edge = Shape()
for t in range(48):
    a, b = -6 + t * 0.25, -6 + (t + 1) * 0.25
    if a >= -2.0 - HW:
        edge.face([(a, 6, BED_Z), (b, 6, BED_Z), (b, 6, 0.02), (a, 6, 0.02)], STONE_T, STONE, [(a / 2, 0), (b / 2, 0), (b / 2, 0.25), (a / 2, 0.25)])
    edge.face([(6, b, BED_Z), (6, a, BED_Z), (6, a, 0.02), (6, b, 0.02)], STONE_T, STONE, [(b / 2, 0), (a / 2, 0), (a / 2, 0.25), (b / 2, 0.25)])
for line in (-2.0, 2.0):  # the inner canals end in a stone culvert at the south edge
    a, b = line - HW - 0.05, line + HW + 0.05
    edge.face([(b, -6, BED_Z), (a, -6, BED_Z), (a, -6, 0.02), (b, -6, 0.02)], STONE_T, STONE, [(0, 0), (0.4, 0), (0.4, 0.25), (0, 0.25)])
    edge.face([(a, -6, BED_Z), (b, -6, BED_Z), (b, -6, 0.02), (a, -6, 0.02)], STONE_T, STONE, [(0, 0), (0.4, 0), (0.4, 0.25), (0, 0.25)])
place("canal_ends", edge.mesh("canal_ends"))

# Water in every canal, a little below the banks.
water = Shape()
for x0, y0, x1, y1 in CANALS:
    if x0 == x1:
        lo, hi = sorted((y0, y1))
        water.face([(x0 - HW, lo, WATER_Z), (x0 + HW, lo, WATER_Z), (x0 + HW, hi, WATER_Z), (x0 - HW, hi, WATER_Z)], WATER, SILVER)
    else:
        lo, hi = sorted((x0, x1))
        water.face([(lo, y0 - HW, WATER_Z), (hi, y0 - HW, WATER_Z), (hi, y0 + HW, WATER_Z), (lo, y0 + HW, WATER_Z)], WATER, SILVER)
place("water", water.mesh("water"))

# The villagers' lanes: the west edge and the south edge, and the canal banks.
nav = Shape()
for k in range(24):
    t0, t1 = -6 + k * 0.5, -6 + (k + 1) * 0.5
    for quad in (((-6, t0), (-5.6, t0), (-5.6, t1), (-6, t1)), ((t0, -6), (t1, -6), (t1, -5.6), (t0, -5.6))):
        nav.face([(x, y, height(x, y) + 0.02) for x, y in quad], PLAIN, WOOD_PALE)
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))


# --- Plank bridges and sluices across the canals, near the crossings, never mid-field. -----
bridges = Shape()


def bridge(x, y, along_x):
    """Three planks across a canal, the canal running along x (along_x) or along y."""
    for k in (-1, 0, 1):
        o = k * 0.17
        if along_x:
            box(bridges, (x + o, y, 0.05), (0.15, 2 * HW + 0.3, 0.05), PLAIN, rng.choice((WOOD, WOOD_PALE)), jitter=0.01, rng=rng)
        else:
            box(bridges, (x, y + o, 0.05), (2 * HW + 0.3, 0.15, 0.05), PLAIN, rng.choice((WOOD, WOOD_PALE)), jitter=0.01, rng=rng)


for line in (-2.0, 2.0):
    for at in (-3.0, 0.9, 3.1):  # across the north-south canals
        bridge(line, at if line < 0 else -at, False)
    for at in (-3.1, -0.9, 3.0):  # across the east-west canals
        bridge(at if line > 0 else -at, line, True)
bridge(-1.0, 6.0 - HW, True)  # over the north river by the inlet
bridge(6.0 - HW, -2.9, False)  # over the south branch


def sluice(x, y, along_x):
    """A little wooden sluice gate: two posts and a board, with a wheel to raise it."""
    a, b = (Vector((x, y - HW - 0.05, 0)), Vector((x, y + HW + 0.05, 0))) if along_x else \
           (Vector((x - HW - 0.05, y, 0)), Vector((x + HW + 0.05, y, 0)))
    for p in (a, b):
        tube(bridges, p + Vector((0, 0, BED_Z)), p + Vector((0, 0, 0.45)), 0.05, 0.05, 5, PLAIN, WOOD_DARK)
    tube(bridges, a + Vector((0, 0, 0.45)), b + Vector((0, 0, 0.45)), 0.04, 0.04, 5, PLAIN, WOOD_DARK)
    mid = (a + b) / 2
    box(bridges, mid + Vector((0, 0, -0.02)), ((0.05, 2 * HW, 0.2) if along_x else (2 * HW, 0.05, 0.2)), PLAIN, WOOD)


sluice(-5.3, 2.0, True)
sluice(-5.3, -2.0, True)
sluice(-2.0, 5.3, False)  # where the snowmelt enters
place("bridges", bridges.mesh("bridges"))


# --- The crossings: the old well with bunting, and iron lamps. -------------------------------
def lamp(s, x, y):
    tube(s, (x, y, 0), (x, y, 1.5), 0.04, 0.03, 6, PLAIN, IRON)
    tube(s, (x, y, 1.5), (x + 0.22, y, 1.62), 0.025, 0.025, 4, PLAIN, IRON)
    box(s, (x + 0.24, y, 1.48), (0.14, 0.14, 0.2), PLAIN, linear((232, 196, 120)))
    box(s, (x + 0.24, y, 1.6), (0.18, 0.18, 0.04), PLAIN, IRON)


crossings = Shape()
wx, wy = 2.0 + 0.62, 2.0 - 0.62  # the well, on the bank in the corner of four fields
# (the well and lamps keep off the north-west to south-east diagonal, where the drone flies low)
for k in range(10):
    a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
    for r0, r1, z0, z1 in ((0.32, 0.32, 0, 0.42), (0.32, 0.22, 0.42, 0.42)):
        p = lambda a, r, z: (wx + math.cos(a) * r, wy + math.sin(a) * r, z)
        crossings.face([p(a0, r0, z0), p(a1, r0, z0), p(a1, r1, z1), p(a0, r1, z1)], STONE_T, STONE,
                       [(k / 10, z0 / 2), ((k + 1) / 10, z0 / 2), ((k + 1) / 10, z1 / 2), (k / 10, z1 / 2)])
for sx in (-0.3, 0.3):
    tube(crossings, (wx + sx, wy, 0.4), (wx + sx, wy, 1.0), 0.03, 0.03, 5, PLAIN, WOOD_DARK)
tube(crossings, (wx - 0.32, wy, 0.92), (wx + 0.32, wy, 0.92), 0.025, 0.025, 5, PLAIN, WOOD)
for side in (-1, 1):  # a little shingle roof
    crossings.face([(wx - 0.42, wy, 1.12), (wx + 0.42, wy, 1.12), (wx + 0.42, wy + side * 0.36, 0.9), (wx - 0.42, wy + side * 0.36, 0.9)][::side],
                   PLAIN, WOOD_DARK)
for x, y in ((2.0 - 0.6, 2.0 + 0.6), (-2.0 + 0.6, -2.0 - 0.6), (-2.0 - 0.6, -2.0 - 0.6)):  # clear of the farmhouse field
    lamp(crossings, x, y)
place("well_and_lamps", crossings.mesh("well_and_lamps"))

# Bunting from the well's roof to the nearest lamp.
bunting = Shape()
a, b = Vector((wx - 0.4, wy, 1.05)), Vector((1.4 + 0.24, 2.6, 1.55))
n = 14
for k in range(n):
    t0, t1 = k / n, (k + 0.6) / n
    sag = lambda t: a + (b - a) * t - Vector((0, 0, 0.35 * math.sin(math.pi * t)))
    p0, p1 = sag(t0), sag(t1)
    tip = (p0 + p1) / 2 - Vector((0, 0, 0.16))
    col = BUNTING[k % len(BUNTING)]
    bunting.face([p0, p1, tip], PLAIN, col)
    bunting.face([p1, p0, tip], PLAIN, col)
place("bunting", bunting.mesh("bunting"))


# --- Crops at the edges of their plots (the middles stay clear). ----------------------------
def ring_spots(cx, cy, r0, r1, count, seed):
    """Spots in the band between the clear circle and the plot's edge."""
    r = random.Random(seed)
    out = []
    while len(out) < count:
        x, y = cx + r.uniform(-1.62, 1.62), cy + r.uniform(-1.62, 1.62)
        d = math.hypot(x - cx, y - cy)
        if r0 < d < r1 and canal_dist(x, y) > HW + 0.18:
            out.append((x, y))
    return out


wheat = Shape()
leaves = Shape()
hay = Shape()
for i, (cx, cy) in enumerate(CENTRES):
    kind = CROPS[i]
    if kind in ("wheat", "barley"):  # a fringe of standing grain round the stubble
        golds = WHEAT if kind == "wheat" else BARLEY
        for x, y in ring_spots(cx, cy, 1.85, 9, 70, 100 + i):
            h = rng.uniform(0.38, 0.55) * (1 if kind == "wheat" else 0.8)
            tube(wheat, (x, y, height(x, y) - 0.02), (x + rng.uniform(-0.04, 0.04), y, height(x, y) + h), 0.13, 0.09, 5, CROP, rng.choice(golds))
        for x, y in ring_spots(cx, cy, 1.85, 2.2, 3, 400 + i):  # stooks of cut sheaves
            tube(hay, (x, y, 0), (x, y, 0.5), 0.2, 0.05, 6, PLAIN, rng.choice(golds))
    elif kind == "rows":  # cabbages along the plot's edge
        for x, y in ring_spots(cx, cy, 1.8, 9, 46, 200 + i):
            blob(leaves, (x, y, height(x, y) - 0.03), rng.uniform(0.09, 0.13), CROP, rng.choice(CABBAGE), 0.8, seed=rng.randrange(9999), rough=0.3)
    elif kind == "carrots":  # feathery tops
        for x, y in ring_spots(cx, cy, 1.8, 9, 60, 210 + i):
            tube(leaves, (x, y, height(x, y) - 0.02), (x, y, height(x, y) + rng.uniform(0.16, 0.24)), 0.07, 0.02, 4, CROP, rng.choice(LEAF))
    elif kind == "pumpkin":  # broad leaves and a few pumpkins
        for x, y in ring_spots(cx, cy, 1.8, 9, 22, 220 + i):
            blob(leaves, (x, y, height(x, y) - 0.04), rng.uniform(0.14, 0.2), CROP, rng.choice(LEAF), 0.5, seed=rng.randrange(9999), rough=0.35)
        for x, y in ring_spots(cx, cy, 1.85, 9, 7, 230 + i):
            blob(hay, (x, y, height(x, y) - 0.03), rng.uniform(0.12, 0.17), PLAIN, rng.choice(PUMPKIN), 0.75, seed=rng.randrange(9999), rough=0.1)
    elif kind == "berries":  # low strawberry plants with a few red berries
        for x, y in ring_spots(cx, cy, 1.8, 9, 40, 240 + i):
            blob(leaves, (x, y, height(x, y) - 0.03), rng.uniform(0.07, 0.1), CROP, rng.choice(LEAF), 0.6, seed=rng.randrange(9999), rough=0.3)
            if rng.random() < 0.5:
                blob(hay, (x + 0.06, y, height(x, y) + 0.02), 0.03, PLAIN, BERRY, 0.9, seed=rng.randrange(9999), rough=0.1)
    elif kind == "flowers":  # wildflowers in clumps round the edge
        for x, y in ring_spots(cx, cy, 1.8, 9, 50, 250 + i):
            tube(leaves, (x, y, height(x, y) - 0.02), (x, y, height(x, y) + 0.2), 0.05, 0.02, 4, CROP, rng.choice(LEAF))
            blob(leaves, (x, y, height(x, y) + 0.18), 0.05, CROP, rng.choice(FLOWERS), 0.8, seed=rng.randrange(9999), rough=0.2)
    elif kind == "meadow":  # haycocks at the corners
        for x, y in ring_spots(cx, cy, 1.95, 9, 4, 300 + i):
            tube(hay, (x, y, height(x, y) - 0.02), (x, y, 0.42), 0.26, 0.02, 8, PLAIN, rng.choice(HAY))
place("standing_wheat", wheat.mesh("standing_wheat"))
place("vegetables", leaves.mesh("vegetables"))
place("haycocks", hay.mesh("haycocks"))


# --- Sheep on the meadows, at the edges. ----------------------------------------------------
def sheep(name, x, y, turn, seed):
    s = Shape()
    r = random.Random(seed)
    blob(s, (0, 0, 0.16), 0.17, PLAIN, WOOL, 0.85, seed=seed, rough=0.18)
    box(s, (0.2, 0, 0.3), (0.12, 0.09, 0.1), PLAIN, linear((48, 42, 40)))
    for lx in (-0.08, 0.1):
        for ly in (-0.07, 0.07):
            tube(s, (lx, ly, 0), (lx, ly, 0.14), 0.025, 0.025, 4, PLAIN, linear((48, 42, 40)))
    return place(name, s.mesh(name), (x, y, height(x, y)), turn + r.uniform(-0.3, 0.3))


for k, (x, y) in enumerate(ring_spots(0, 0, 1.9, 2.25, 4, 77)):
    sheep(f"sheep_{k}", x, y, rng.uniform(0, 6.28), 500 + k)


# --- Buildings: whitewash and golden thatch, at the scale of the pine wood's trees. --------
def cottage(name, x, y, turn, w, d, wall_h, roof_h, chimney=False):
    s = Shape()
    rot = Matrix.Rotation(turn, 3, "Z")
    at = lambda v: Vector((x, y, 0)) + rot @ Vector(v)
    hw, hd = w / 2, d / 2
    corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
    for k in range(4):  # walls
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        col = WHITE if k % 2 == 0 else WHITE_SHADE
        s.face([at((ax, ay, -0.1)), at((bx, by, -0.1)), at((bx, by, wall_h)), at((ax, ay, wall_h))], PLAIN, col)
    gable = [at((-hw, -hd, wall_h)), at((-hw, hd, wall_h)), at((-hw, 0, wall_h + roof_h))]
    both(s, gable, PLAIN, WHITE_SHADE)
    both(s, [at((hw, hd, wall_h)), at((hw, -hd, wall_h)), at((hw, 0, wall_h + roof_h))], PLAIN, WHITE)
    over = 0.16  # thatch hangs over the walls
    for side in (-1, 1):
        q = [at((-hw - over, side * (hd + over), wall_h - 0.12)), at((hw + over, side * (hd + over), wall_h - 0.12)),
             at((hw + over, 0, wall_h + roof_h + 0.04)), at((-hw - over, 0, wall_h + roof_h + 0.04))]
        if side > 0:
            q = q[::-1]
        both(s, q, THATCH_T, (1, 1, 1), [(0, 0), (w, 0), (w, 1), (0, 1)] if side < 0 else [(0, 1), (w, 1), (w, 0), (0, 0)])
    # the door: a 1 m villager walks in without ducking (#202)
    box(s, at((0, -hd - 0.01, wall_h * 0.4)), (0.42, 0.04, wall_h * 0.8), PLAIN, WOOD_DARK, turn=rot)
    for wx_ in (-hw * 0.7, hw * 0.7):
        box(s, at((wx_, -hd - 0.01, wall_h * 0.62)), (0.22, 0.04, 0.2), PLAIN, linear((70, 82, 90)), turn=rot)
    top = None
    if chimney:
        base = at((hw * 0.5, hd * 0.2, wall_h))
        top = base + Vector((0, 0, roof_h + 0.35))
        box(s, (base + top) / 2, (0.24, 0.24, (top - base).z), PLAIN, STONE, turn=rot)
    place(name, s.mesh(name))
    return top


# The bakery on the west lane, north of the farmhouse; the north-west corner stays open, as the
# drone comes in low across it from the pine wood.
smoke_top = cottage("bakery", -5.75, 3.4, math.radians(-8), 1.25, 0.85, 1.3, 0.75, chimney=True)
print("CHIMNEY_TOP_GODOT", (round(smoke_top.x, 2), round(smoke_top.z, 2), round(-smoke_top.y, 2)))
# A cottage at the south-west corner, by the hedge with the rust wastes.
cottage("cottage", -5.8, -5.75, math.radians(12), 1.1, 0.8, 1.25, 0.7)
# The farmhouse on field 3's west side, on the lane: the mark played on field 3 leans on its wall.
cottage("farmhouse", -5.55, 0.0, math.radians(90), 1.7, 0.9, 1.35, 0.8, chimney=True)

# The Bell Mill on the mill yard's outer corner, where the river splits.
MX, MY = 6.15, 6.15
mill = Shape()
rot = Matrix.Rotation(math.radians(45), 3, "Z")
at = lambda v: Vector((MX, MY, 0)) + rot @ Vector(v)
hw, hd, wall_h, roof_h = 0.8, 0.65, 1.6, 0.95
corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
for k in range(4):
    (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
    mill.face([at((ax, ay, BED_Z)), at((bx, by, BED_Z)), at((bx, by, wall_h)), at((ax, ay, wall_h))], PLAIN, WHITE if k % 2 else WHITE_SHADE)
both(mill, [at((-hw, -hd, wall_h)), at((-hw, hd, wall_h)), at((-hw, 0, wall_h + roof_h))], PLAIN, WHITE_SHADE)
both(mill, [at((hw, hd, wall_h)), at((hw, -hd, wall_h)), at((hw, 0, wall_h + roof_h))], PLAIN, WHITE)
for side in (-1, 1):
    q = [at((-hw - 0.18, side * (hd + 0.18), wall_h - 0.12)), at((hw + 0.18, side * (hd + 0.18), wall_h - 0.12)),
         at((hw + 0.18, 0, wall_h + roof_h + 0.05)), at((-hw - 0.18, 0, wall_h + roof_h + 0.05))]
    both(mill, q, THATCH_T, (1, 1, 1), [(0, 0), (1.6, 0), (1.6, 1), (0, 1)] if side < 0 else [(0, 1), (1.6, 1), (1.6, 0), (0, 0)])
# the bell cote on the ridge, with its bell
bc = at((0.35, 0, wall_h + roof_h))
for dx in (-0.12, 0.12):
    for dy in (-0.12, 0.12):
        tube(mill, bc + rot @ Vector((dx, dy, 0)), bc + rot @ Vector((dx, dy, 0.42)), 0.025, 0.025, 4, PLAIN, WOOD_DARK)
box(mill, bc + Vector((0, 0, 0.47)), (0.32, 0.32, 0.06), PLAIN, WOOD_DARK, turn=rot)
tube(mill, bc + Vector((0, 0, 0.14)), bc + Vector((0, 0, 0.34)), 0.1, 0.04, 8, PLAIN, linear((168, 132, 64)))
box(mill, at((0, -hd - 0.01, 0.55)), (0.48, 0.04, 1.1), PLAIN, WOOD_DARK, turn=rot)  # door to the yard
place("bell_mill", mill.mesh("bell_mill"))

# The wheel turns in the north river, on the mill's west side.
wheel = Shape()
WX, WY, WR = 5.05, 6.0 - HW, 0.62
axis = Vector((0, 1, 0))
n = 16
for k in range(n):
    a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
    p = lambda a, r, side: Vector((WX + math.cos(a) * r, WY + side, 0.12 + math.sin(a) * r))
    for side in (-0.12, 0.12):
        q = [p(a0, WR, side), p(a1, WR, side), p(a1, WR * 0.86, side), p(a0, WR * 0.86, side)]
        wheel.face(q if side > 0 else q[::-1], PLAIN, WOOD)
    # a paddle every other step
    if k % 2 == 0:
        wheel.face([p(a0, WR * 1.08, -0.13), p(a0, WR * 1.08, 0.13), p(a0, WR * 0.7, 0.13), p(a0, WR * 0.7, -0.13)], PLAIN, WOOD_PALE)
        wheel.face([p(a0, WR * 0.7, -0.13), p(a0, WR * 0.7, 0.13), p(a0, WR * 1.08, 0.13), p(a0, WR * 1.08, -0.13)], PLAIN, WOOD_PALE)
for k in range(4):
    a = math.pi * k / 4
    tube(wheel, (WX - math.cos(a) * WR * 0.86, WY, 0.12 - math.sin(a) * WR * 0.86), (WX + math.cos(a) * WR * 0.86, WY, 0.12 + math.sin(a) * WR * 0.86), 0.03, 0.03, 4, PLAIN, WOOD_DARK)
axle = Shape()
tube(axle, (WX, WY - 0.2, 0.12), (WX + 0.9, WY + 0.5, 0.12), 0.05, 0.05, 6, PLAIN, WOOD_DARK)  # the axle into the mill
place("mill_axle", axle.mesh("mill_axle"))
mesh = wheel.mesh("mill_wheel")
for v in mesh.vertices:  # origin on the axle, so the game can turn the wheel round it
    v.co -= Vector((WX, WY, 0.12))
place("mill_wheel", mesh, (WX, WY, 0.12))
print("MILL_WHEEL_GODOT", (WX, 0.12, -WY))

# By the mill: flour sacks and a hand cart at the edge of field 2; hens in the farmyard (field 3).
yard = Shape()
for k, (x, y) in enumerate(((5.55, 4.0), (5.6, 3.6), (5.45, 3.25), (4.2, 5.6))):
    blob(yard, (x, y, 0.0), 0.16, PLAIN, SACK, 1.15, seed=600 + k, rough=0.12)
cx_, cy_ = 2.65, 5.45  # the cart, by the bridge to the wheat
box(yard, (cx_, cy_, 0.36), (0.7, 0.42, 0.06), PLAIN, WOOD)
for side in (-0.24, 0.24):
    box(yard, (cx_, cy_ + side, 0.46), (0.7, 0.04, 0.16), PLAIN, WOOD_PALE)
for x in (cx_ - 0.2, cx_ + 0.2):
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        yard.face([(x + math.cos(a0) * 0.22, cy_ - 0.26, 0.22 + math.sin(a0) * 0.22), (x + math.cos(a1) * 0.22, cy_ - 0.26, 0.22 + math.sin(a1) * 0.22),
                   (x, cy_ - 0.26, 0.22)], PLAIN, WOOD_DARK)
for k in range(4):  # hens
    x, y = -4.9 + rng.uniform(-0.25, 0.2), -1.75 + rng.uniform(-0.15, 0.15)
    blob(yard, (x, y, 0), 0.06, PLAIN, linear((196, 128, 70)) if k % 2 else WOOL, 0.9, seed=700 + k)
place("mill_yard", yard.mesh("mill_yard"))

# --- The west lane: a hedge where the rust wastes' scrap fence turns green. ------------------
hedge = Shape()
for k in range(16):
    y = -4.9 + 9.6 * k / 15
    if abs(y) < 1.15 or abs(y - 3.4) < 0.8 or abs(y + 2.8) < 0.7:  # the farmhouse, the bakery and the tree stand here
        continue
    blob(hedge, (-6.0 + rng.uniform(-0.06, 0.06), y, 0.0), rng.uniform(0.26, 0.34), CROP, rng.choice(LEAF), 1.0, seed=800 + k, rough=0.3)
place("hedge", hedge.mesh("hedge"))


# --- A few round orchard trees at the corners, at the pine wood trees' scale. ----------------
def tree(name, x, y, tall, seed):
    r = random.Random(seed)
    s = Shape()
    top = Vector((x + r.uniform(-0.15, 0.15), y, tall * 0.5))
    tube(s, (x, y, 0), top, 0.12, 0.08, 6, PLAIN, WOOD_DARK)
    for k in range(9):
        c = top + Vector((r.uniform(-0.55, 0.55), r.uniform(-0.55, 0.55), r.uniform(0.1, tall * 0.45)))
        blob(s, c, r.uniform(0.35, 0.5), CROP, r.choice(LEAF), 0.85, seed=seed * 10 + k, rough=0.3)
    return place(name, s.mesh(name))


tree("tree_0", -6.0, -2.8, 2.4, 41)
tree("tree_1", -2.0 + 0.7, -6.0 + 0.25, 2.2, 42)

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/village_green")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/village_green.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/village_green/village_green.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# Previews: the view from straight above, the play view's slant, and a low painting view.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.92, 0.76, 0.5, 1)
bg.inputs["Strength"].default_value = 0.8
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.4, (1.0, 0.88, 0.7), 0.02
sun.rotation_euler = (math.radians(58), 0, math.radians(-72))  # low gold sun from the west
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 36),
                                     ("painting", 70, (1600, 912), 2.0, 24)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 15.5, 62 if name == "slant" else 36
    if name == "top":
        camera.location = (0, 0, 30)
    if name == "painting":
        camera.location.x -= 2.5
        camera.rotation_euler = (t, 0, math.radians(-10))
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/village_green_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
