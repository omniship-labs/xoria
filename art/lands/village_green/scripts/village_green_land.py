"""Build the village green land to docs/import-format.md.

    Blender -b -P art/lands/village_green/scripts/village_green_land.py

Needs the textures from village_green_textures.py. Writes models/village_green.blend,
assets/art/village_green/village_green.glb and previews in renders/.

The picked concept is vg-farm-free s101 (decision, 15 Dec): nine farm plots between stone-edged
canals, in the warmest gold light. The canals are the grid lines. Wheat with a standing fringe,
vegetable rows and hay meadow. Decision (22 Dec): the fields must look grown, not printed, so every
plant is a model standing in turned soil, the plots have worn edges and the canals are dug by hand.
The Bell Mill, a windmill (decision, 23 Dec), stands by the river at the north-east corner, wholly
inside the land so cliff falls' rock never cuts into it, where the river splits (15 Dec): the main
branch leaves east for the pirate cove and a smaller branch runs south along the east edge to the jungle falls.
The snowmelt comes in from the snowy ridge at the north end of the west inner canal. Field
middles stay flat at height 0 until fields can carry their own heights (#185).
"""
import math, os, random, sys
from pathlib import Path
import bpy, bmesh
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
import village_green_plan as plan  # noqa: E402
from kit import Shape, blob, box, linear, material, tube  # noqa: E402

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
WHEAT = [linear((214, 182, 104)), linear((226, 196, 118)), linear((202, 166, 90))]
HAY = [linear((198, 170, 96)), linear((182, 154, 84))]
LEAF = [linear((86, 132, 60)), linear((104, 148, 70)), linear((74, 118, 54))]
CABBAGE = [linear((120, 168, 98)), linear((98, 150, 90))]
BARLEY = [linear((224, 206, 150)), linear((210, 192, 136)), linear((232, 216, 166))]
PUMPKIN = [linear((236, 148, 52)), linear((226, 132, 44))]
BERRY = linear((196, 40, 44))
FLOWERS = [linear((210, 54, 48)), linear((90, 120, 200)), linear((244, 240, 230)), linear((240, 204, 60))]
WOOL = linear((232, 226, 212))
SILVER = linear((92, 172, 172))  # clear river green-blue: a dark water colour only shows the warm sky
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


CENTRES, FIELDS, CROPS, HW = plan.CENTRES, plan.FIELDS, plan.CROPS, plan.HW
FLAT = 1.75  # the clear circle in each field's middle stays at height 0
# The board's rock island tops out at -0.05 under every land, so nothing below that shows:
# the canals sit shallow, and the banks rise round them instead.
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
    return float(plan.canal_dist(x, y))


def height(x, y):
    """Plots rise a little from their flat middles toward their edges; the canals cut down
    between them, a low earth bank either side."""
    d = min(math.hypot(x - cx, y - cy) for cx, cy in FIELDS)
    swell = smoothstep(FLAT, 2.5, d) * (0.10 + 0.05 * math.sin(0.9 * x + 0.4) * math.cos(0.7 * y))
    c = canal_dist(x, y)
    bank = (0.09 + 0.03 * math.sin(2.9 * x + 1.7 * y)) * math.exp(-((c - HW - 0.14) / 0.12) ** 2)
    cut = 1 - smoothstep(HW - 0.08, HW + 0.05, c)
    return (swell + bank) * (1 - cut) + BED_Z * cut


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
    if i == 2:  # clear of the Bell Mill on its outer corner
        e["field_offset"] = [plan.MILL_SHIFT, plan.MILL_SHIFT]
    scene.collection.objects.link(e)

# --- Ground: one painted picture over the whole 12 m land. ----------------------------------
place("ground", ground_mesh("ground", -6, 6, -6, 6, 0.125, GROUND, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))

# Where the north and east canals meet the land's edge, a stone wall closes the cut, so the
# neighbours' ground (at height 0) never shows a gap.
edge = Shape()
for t in range(48):
    a, b = -6 + t * 0.25, -6 + (t + 1) * 0.25
    if a >= -2.0 - HW and not 1.5 < (a + b) / 2 < 2.5:  # open where the snowy ridge's river comes in
        edge.face([(a, 6, BED_Z), (b, 6, BED_Z), (b, 6, 0.02), (a, 6, 0.02)], STONE_T, STONE, [(a / 2, 0), (b / 2, 0), (b / 2, 0.25), (a / 2, 0.25)])
    edge.face([(6, b, BED_Z), (6, a, BED_Z), (6, a, 0.02), (6, b, 0.02)], STONE_T, STONE, [(b / 2, 0), (a / 2, 0), (a / 2, 0.25), (b / 2, 0.25)])
for line in (-2.0, 2.0):  # the inner canals end in a stone culvert at the south edge
    a, b = line - HW - 0.05, line + HW + 0.05
    edge.face([(b, -6, BED_Z), (a, -6, BED_Z), (a, -6, 0.02), (b, -6, 0.02)], STONE_T, STONE, [(0, 0), (0.4, 0), (0.4, 0.25), (0, 0.25)])
    edge.face([(a, -6, BED_Z), (b, -6, BED_Z), (b, -6, 0.02), (a, -6, 0.02)], STONE_T, STONE, [(0, 0), (0.4, 0), (0.4, 0.25), (0, 0.25)])
place("canal_ends", edge.mesh("canal_ends"))

# Water in every canal, a little below the banks.
water = Shape()
WW = HW + 0.12  # a little wider than the canals, so their wandering banks always meet water
for x0, y0, x1, y1 in CANALS:
    if x0 == x1:
        lo, hi = sorted((y0, y1))
        water.face([(max(-6, x0 - WW), lo, WATER_Z), (min(6, x0 + WW), lo, WATER_Z), (min(6, x0 + WW), hi, WATER_Z), (max(-6, x0 - WW), hi, WATER_Z)], WATER, SILVER)
    else:
        lo, hi = sorted((x0, x1))
        water.face([(lo, max(-6, y0 - WW), WATER_Z), (hi, max(-6, y0 - WW), WATER_Z), (hi, min(6, y0 + WW), WATER_Z), (lo, min(6, y0 + WW), WATER_Z)], WATER, SILVER)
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


# --- Plants: every one is modelled, leaf by leaf, and stands in its row. ---------------------
class Plants:
    """Leaves and stalks with a colour per corner (dark at the foot, bright at the tip) and
    normals that lean to the sky, so a plant takes the light softly instead of in flat facets."""

    def __init__(self):
        self.verts, self.cols, self.normals, self.faces = [], [], [], []

    def add(self, points, colours, normal):
        first = len(self.verts)
        self.verts += [tuple(p) for p in points]
        self.cols += colours
        n = (Vector(normal) + Vector((0, 0, 1.1))).normalized()
        self.normals += [tuple(n)] * len(points)
        a, b, c = (Vector(p) for p in points[:3])
        ring = list(range(first, first + len(points)))
        self.faces.append(ring if (b - a).cross(c - a).z >= 0 else ring[::-1])  # face the sky

    def leaf(self, foot, turn, length, width, rise, droop, dark, light):
        """One leaf: out and up to its widest, then out and down (droop) to its tip."""
        out, side = Vector((math.cos(turn), math.sin(turn), 0)), Vector((-math.sin(turn), math.cos(turn), 0))
        foot = Vector(foot)
        mid = foot + out * length * 0.6 + Vector((0, 0, rise))
        tip = foot + out * length + Vector((0, 0, rise - droop))
        shade = tuple((a + b) / 2 for a, b in zip(dark, light))
        n = out * -0.4
        self.add([foot, mid + side * width / 2, mid], [dark, light, shade], n + side * 0.4)
        self.add([foot, mid, mid - side * width / 2], [dark, shade, light], n - side * 0.4)
        self.add([mid + side * width / 2, tip, mid - side * width / 2], [light, light, light], out * 0.5)

    def blade(self, foot, top, width, dark, light, rng_):
        """A stalk or a blade of grass, wide at the foot, facing any way."""
        a = rng_.uniform(0, math.pi)
        w = Vector((math.cos(a), math.sin(a), 0)) * width / 2
        foot, top = Vector(foot), Vector(top)
        self.add([foot - w, foot + w, top], [dark, dark, light], (top - foot).normalized())

    def ear(self, at_, lean, length, width, colour, pale, rng_):
        """A ripe ear: a slim diamond nodding downwind."""
        a = rng_.uniform(0, math.pi)
        w = Vector((math.cos(a), math.sin(a), 0)) * width / 2
        at_, lean = Vector(at_), Vector(lean).normalized() * length
        self.add([at_, at_ + lean * 0.45 + w, at_ + lean, at_ + lean * 0.45 - w], [colour, colour, pale, colour], (0, 0, 1))

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        me.materials.append(CROP)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for f in me.polygons:
            f.use_smooth = True
            for li in f.loop_indices:
                col.data[li].color = (*self.cols[me.loops[li].vertex_index], 1)
        me.normals_split_custom_set_from_vertices(self.normals)
        return me


def tint(c, k):
    return tuple(min(1.0, v * k) for v in c)


def shift(c, r, by=0.12):
    """The same colour, a little warmer, cooler, lighter or darker."""
    k = r.uniform(1 - by, 1 + by)
    return (min(1, c[0] * k * r.uniform(0.94, 1.08)), min(1, c[1] * k), min(1, c[2] * k * r.uniform(0.9, 1.08)))


def in_plot(i, x, y, inset=0.05):
    return float(plan.plot_edge(i, x, y)) < -inset


def rows(i, along, r, jitter=0.03, miss=0.04, inset=0.05):
    """Plant spots down plot i's rows: (x, y, distance from the middle). A few are missing."""
    pitch = plan.PITCH[CROPS[i]]
    n = int(1.75 / pitch) + 1
    for k in range(-n, n + 1):
        v = -1.75 + r.uniform(0, along)
        while v < 1.75:
            x, y = plan.from_rows(i, k * pitch + r.gauss(0, jitter), v)
            v += along * r.uniform(0.82, 1.18)
            if in_plot(i, x, y, inset) and r.random() > miss:
                yield x, y, math.hypot(x - FIELDS[i][0], y - FIELDS[i][1])


def ring_spots(cx, cy, r0, r1, count, seed):
    """Spots in the band between the clear circle and the canals."""
    r = random.Random(seed)
    out = []
    while len(out) < count:
        x, y = cx + r.uniform(-1.62, 1.62), cy + r.uniform(-1.62, 1.62)
        if r0 < math.hypot(x - cx, y - cy) < r1 and canal_dist(x, y) > HW + 0.14:
            out.append((x, y))
    return out


# Low plants wear one mesh and tall grain another, so the wind bends each by its own height.
# Nothing in a field's middle stands above about 0.2 m: the mark lies on the crop.
low_plants, grain, solid = Plants(), Plants(), Shape()
MARK = 1.5  # the mark's reach from the field's middle

# Raised beds under the rows, carrying on the ground picture.
beds = Shape()
for i, crop in enumerate(CROPS):
    if crop not in ("rows", "carrots", "berries"):
        continue
    pitch = plan.PITCH[crop]
    n = int(1.75 / pitch) + 1
    uv = lambda p: ((p[0] + 6) / 12, (p[1] + 6) / 12)
    for k in range(-n, n + 1):
        for t in range(18):
            v0, v1 = -1.8 + 0.2 * t, -1.6 + 0.2 * t
            line = []
            for v in (v0, v1):
                x, y = plan.from_rows(i, k * pitch, v)
                up = 0.055 * smoothstep(0.0, 0.16, -float(plan.plot_edge(i, x, y)))
                line.append([(*plan.from_rows(i, k * pitch + o * pitch * 0.4, v), z) for o, z in ((-1, 0.0), (-0.3, up), (0.3, up), (1, 0.0))])
                line[-1] = [(x_, y_, z + height(x_, y_) + 0.002) for x_, y_, z in line[-1]]
            if max(p[2] for q in line for p in q) < 0.02 or not in_plot(i, *line[0][1][:2], 0.0):
                continue
            for o in range(3):
                q = [line[0][o], line[0][o + 1], line[1][o + 1], line[1][o]]
                beds.face(q, GROUND, (1, 1, 1), [uv(p) for p in q])
place("beds", beds.mesh("beds"))

SOIL_GREEN = linear((84, 114, 50))
for i, (cx, cy) in enumerate(FIELDS):
    crop, r = CROPS[i], random.Random(900 + i)
    if crop in ("wheat", "barley"):
        # Cut in the middle, where the mark lies; still standing round it, thickest at the corners.
        golds, foot = (WHEAT, linear((158, 128, 70))) if crop == "wheat" else (BARLEY, linear((164, 142, 92)))
        tall = 0.46 if crop == "wheat" else 0.38
        for x, y, d in rows(i, 0.085, r, 0.03, 0.02, -0.06):
            z = height(x, y) - 0.01
            if d < MARK - 0.03 + 0.05 * math.sin(5 * math.atan2(y - cy, x - cx)):  # stubble
                for _ in range(2):
                    a, b = r.gauss(0, 0.03), r.gauss(0, 0.03)
                    low_plants.blade((x + a, y + b, z), (x + a * 1.6, y + b * 1.6, z + r.uniform(0.05, 0.1)), 0.035, foot, shift(golds[0], r), r)
                continue
            for _ in range(6):
                a, b = r.gauss(0, 0.06), r.gauss(0, 0.05)
                h = tall * r.uniform(0.8, 1.12)
                gold = shift(r.choice(golds), r)
                top = Vector((x + a * 1.5 + 0.05, y + b * 1.5 - 0.02, z + h))
                grain.blade((x + a, y + b, z), top, 0.035, foot, gold, r)
                grain.ear(top - Vector((0, 0, 0.05)), (0.5 + r.gauss(0, 0.3), r.gauss(-0.1, 0.3), 0.8), 0.17, 0.065, gold, tint(gold, 1.15), r)
        for x, y in ring_spots(cx, cy, 1.72, 2.0, 2, 400 + i):  # sheaves stood together to dry
            z = height(x, y)
            for k in range(5):
                a = 2 * math.pi * k / 5
                p, q = Vector((x + 0.13 * math.cos(a), y + 0.13 * math.sin(a), z)), Vector((x + 0.03 * math.cos(a), y + 0.03 * math.sin(a), z + 0.3))
                tube(solid, p, q, 0.075, 0.035, 5, PLAIN, shift(golds[2], r))
                tube(solid, q, q + Vector((0.07 * math.cos(a), 0.07 * math.sin(a), 0.14)), 0.035, 0.075, 5, PLAIN, shift(golds[1], r))
    elif crop == "rows":  # cabbages, with a row of lettuce here and there
        pitch = plan.PITCH[crop]
        for x, y, _ in rows(i, 0.34, r, 0.02):
            across, _v = plan.to_rows(i, x, y)
            lettuce = round(float(across) / pitch) % 3 == 0
            dark, light = (linear((92, 132, 48)), linear((166, 192, 88))) if lettuce else (linear((62, 104, 72)), linear((142, 176, 128)))
            size, z, a0 = r.uniform(0.8, 1.12), height(x, y) + 0.045, r.uniform(0, 6.28)
            light = shift(light, r)
            for k in range(6):
                low_plants.leaf((x, y, z), a0 + k * 1.047 + r.gauss(0, 0.1), 0.17 * size, 0.15 * size, 0.05 * size, 0.015, dark, light)
            for k in range(4):
                low_plants.leaf((x, y, z + 0.02), a0 + 0.5 + k * 1.571, 0.10 * size, 0.12 * size, 0.085 * size, -0.01, light, tint(light, 1.12))
    elif crop == "carrots":  # feathery tops, close in the row
        for x, y, _ in rows(i, 0.16, r, 0.025):
            z, a0, size = height(x, y) + 0.045, r.uniform(0, 6.28), r.uniform(0.9, 1.3)
            for k in range(6):
                light = shift(linear((132, 176, 76)), r)
                low_plants.leaf((x, y, z), a0 + k * 1.047 + r.gauss(0, 0.2), r.uniform(0.11, 0.16) * size, 0.075, r.uniform(0.08, 0.13) * size, 0.02, linear((78, 118, 50)), light)
    elif crop == "berries":  # strawberries: low mounds of leaves, white flowers and red fruit
        for x, y, _ in rows(i, 0.24, r, 0.03):
            z, a0, size = height(x, y) + 0.045, r.uniform(0, 6.28), r.uniform(1.05, 1.4)
            for k in range(8):
                a = a0 + k * 0.785 * 1.62
                low_plants.leaf((x, y, z), a, r.uniform(0.08, 0.15) * size, 0.095 * size, r.uniform(0.035, 0.09) * size, 0.02, linear((62, 104, 48)), shift(linear((112, 160, 74)), r))
            for k in range(r.choice((0, 1, 2, 2, 3))):
                a, d = r.uniform(0, 6.28), r.uniform(0.14, 0.2)
                p = Vector((x + d * math.cos(a), y + d * math.sin(a), z + 0.035))
                tube(solid, p, p - Vector((0, 0, 0.045)), 0.028, 0.008, 5, PLAIN, shift(BERRY, r))
                solid.face([p + Vector((0.028 * math.cos(t), 0.028 * math.sin(t), 0)) for t in (0, 1.26, 2.51, 3.77, 5.03)], PLAIN, linear((104, 140, 64)))
            if r.random() < 0.35:
                a = r.uniform(0, 6.28)
                p = (x + 0.05 * math.cos(a), y + 0.05 * math.sin(a), z + 0.1)
                for k in range(3):
                    low_plants.leaf(p, a + k * 2.09, 0.035, 0.045, 0.006, 0, linear((236, 214, 130)), linear((246, 244, 236)))
    elif crop == "pumpkin":  # vines sprawling from a few hills, big leaves, pumpkins between them
        fruit = []
        for x, y, _ in rows(i, 0.8, r, 0.12, 0.25):
            fruit.append((x + r.gauss(0, 0.1), y + r.gauss(0, 0.1), r.uniform(0.09, 0.15)))
        for x, y, size in fruit:
            if not in_plot(i, x, y, 0.12):
                continue
            z, skin, a0 = height(x, y) - 0.015, shift(r.choice(PUMPKIN), r, 0.1), r.uniform(0, 6.28)
            n = 14  # ribbed: every other point sits in a crease
            ring = lambda k_, h: [Vector((x + size * k_ * w * math.cos(a0 + 6.2832 * t / n), y + size * k_ * w * math.sin(a0 + 6.2832 * t / n), z + size * h))
                                  for t in range(n) for w in ((1.0, 0.86)[t % 2],)]
            layers = [ring(0.6, 0.0), ring(1.0, 0.45), ring(0.86, 0.95), ring(0.3, 1.12)]
            for lo, hi in zip(layers, layers[1:]):
                for t in range(n):
                    solid.face([lo[t], lo[(t + 1) % n], hi[(t + 1) % n], hi[t]], PLAIN, tint(skin, 0.86 if t % 2 else 1.04))
            solid.face(layers[-1], PLAIN, tint(skin, 0.7))
            tube(solid, (x, y, z + size * 1.05), (x + 0.03, y + 0.02, z + size * 1.05 + 0.07), 0.018, 0.012, 5, PLAIN, linear((108, 112, 58)))
        for _ in range(13):  # each vine wanders, a leaf at every joint
            x, y, a = cx + r.uniform(-1.4, 1.4), cy + r.uniform(-1.4, 1.4), r.uniform(0, 6.28)
            for _k in range(13):
                nx, ny = x + 0.16 * math.cos(a), y + 0.16 * math.sin(a)
                if not in_plot(i, nx, ny, 0.02):
                    a += 1.9
                    continue
                z = height(x, y)
                tube(solid, (x, y, z + 0.015), (nx, ny, z + 0.015), 0.012, 0.012, 3, PLAIN, linear((92, 118, 52)))
                if all(math.hypot(nx - fx, ny - fy) > fs + 0.05 for fx, fy, fs in fruit):
                    light, b, size = shift(linear((126, 166, 80)), r, 0.16), a + r.choice((-1.3, 1.3)), r.uniform(0.8, 1.2)
                    for k in range(5):  # five broad lobes round a stalk
                        low_plants.leaf((nx, ny, z + 0.09), b + k * 1.257, 0.15 * size, 0.15 * size, 0.03, 0.045, linear((84, 124, 56)), light)
                x, y, a = nx, ny, a + r.gauss(0, 0.45)
    elif crop in ("meadow", "flowers"):
        count = 560
        for _ in range(count):  # tufts of grass, shorter where the mark lies
            x, y = cx + r.uniform(-1.66, 1.66), cy + r.uniform(-1.66, 1.66)
            if canal_dist(x, y) < HW + 0.1:
                continue
            tall = r.uniform(0.05, 0.11) if math.hypot(x - cx, y - cy) < MARK else r.uniform(0.12, 0.26)
            z, light = height(x, y) - 0.01, shift(r.choice((linear((128, 158, 70)), linear((104, 142, 60)), linear((158, 168, 88)))), r)
            for _k in range(4):
                a, d = r.uniform(0, 6.28), r.uniform(0.03, 0.09)
                low_plants.blade((x, y, z), (x + d * math.cos(a), y + d * math.sin(a), z + tall * r.uniform(0.7, 1.1)), 0.036, SOIL_GREEN, light, r)
        drifts = [(cx + r.uniform(-1.5, 1.5), cy + r.uniform(-1.5, 1.5), r.choice(FLOWERS)) for _ in range(24 if crop == "flowers" else 8)]
        for fx, fy, colour in drifts:  # flowers grow in drifts, one kind together
            if crop == "meadow":
                colour = FLOWERS[2]
            for _ in range(20 if crop == "flowers" else 9):
                x, y = fx + r.gauss(0, 0.2), fy + r.gauss(0, 0.2)
                if max(abs(x - cx), abs(y - cy)) > 1.66 or canal_dist(x, y) < HW + 0.12:
                    continue
                h = r.uniform(0.09, 0.16) if math.hypot(x - cx, y - cy) < MARK else r.uniform(0.14, 0.26)
                p, a = Vector((x, y, height(x, y) + h)), r.uniform(0, 6.28)
                low_plants.blade((x, y, p.z - h), p, 0.015, SOIL_GREEN, LEAF[1], r)
                petal, size = shift(colour, r), r.uniform(0.028, 0.045)
                for k in range(4):
                    low_plants.leaf(p, a + k * 1.571, size, size * 1.1, 0.008, 0.004, tint(petal, 0.7), petal)
        if crop == "meadow":  # haycocks at two corners
            for x, y in ring_spots(cx, cy, 1.85, 2.2, 2, 300):
                z = height(x, y) - 0.02
                blob(solid, (x, y, z), 0.24, PLAIN, HAY[0], 0.95, seed=311, rough=0.1)
                tube(solid, (x, y, z + 0.2), (x, y, z + 0.42), 0.17, 0.02, 8, PLAIN, HAY[1])

# --- The canal banks: rough stones set by hand, with gaps where grass and reeds have grown in.
stones, r = Shape(), random.Random(61)
for x0, y0, x1, y1 in CANALS:
    upright = x0 == x1
    line, (lo, hi) = (x0, sorted((y0, y1))) if upright else (y0, sorted((x0, x1)))
    for side in (-1, 1):
        t = lo + 0.05
        while t < hi - 0.05:
            size = r.uniform(0.1, 0.24)
            t += size / 2
            mid = line + (float(plan.bend(line, t, upright)) if abs(line) == 2.0 else 0.0)
            off = mid + side * (HW + 0.05 + r.uniform(-0.015, 0.02))
            x, y = (off, t) if upright else (t, off)
            t += size / 2 + r.uniform(0.0, 0.03)
            if max(abs(x), abs(y)) > 5.95 or canal_dist(x, y) < HW + 0.015 or (abs(x - 5.24) < 0.6 and abs(y - 5.28) < 0.6):
                continue
            z = height(x, y)
            if math.sin(1.3 * t + 3 * line + side) + r.uniform(-0.7, 0.7) < -0.45:  # a gap, grown over
                reedy = r.random() < 0.35
                for _ in range(9 if reedy else 6):
                    a, b = r.gauss(0, 0.05), r.gauss(0, 0.05)
                    h = r.uniform(0.22, 0.38) if reedy else r.uniform(0.08, 0.18)
                    (grain if reedy else low_plants).blade((x + a, y + b, z - 0.03), (x + a * 2, y + b * 2, z + h), 0.03, SOIL_GREEN, shift(LEAF[1], r), r)
                continue
            turn = Matrix.Rotation(r.gauss(0, 0.12) + (math.pi / 2 if upright else 0), 3, "Z")
            colour = shift(r.choice((STONE, STONE, STONE_DARK, linear((150, 136, 112)), linear((166, 160, 150)))), r, 0.1)
            box(stones, (x, y, z), (size, r.uniform(0.1, 0.16), r.uniform(0.1, 0.17)), PLAIN, colour, turn=turn, jitter=0.02, rng=r)
place("bank_stones", stones.mesh("bank_stones"))

# Tufts where the plots meet the grass, so no edge is a clean line.
for i, (cx, cy) in enumerate(FIELDS):
    if CROPS[i] in ("meadow", "flowers"):
        continue
    for _ in range(230):
        x, y = cx + r.uniform(-1.8, 1.8), cy + r.uniform(-1.8, 1.8)
        edge = float(plan.plot_edge(i, x, y))
        if not 0.0 < edge < 0.2 or canal_dist(x, y) < HW + 0.1:
            continue
        z = height(x, y) - 0.01
        for _k in range(4):
            a, d = r.uniform(0, 6.28), r.uniform(0.02, 0.06)
            low_plants.blade((x, y, z), (x + d * math.cos(a), y + d * math.sin(a), z + r.uniform(0.07, 0.16)), 0.028, SOIL_GREEN, shift(LEAF[1], r), r)

place("standing_wheat", grain.mesh("standing_wheat"))
place("vegetables", low_plants.mesh("vegetables"))
place("haycocks", solid.mesh("haycocks"))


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


for k, (x, y) in enumerate(ring_spots(0, 0, 1.62, 1.95, 4, 77)):
    sheep(f"sheep_{k}", x, y, rng.uniform(0, 6.28), 500 + k)


# --- Buildings: a Dutch village (decision, 23 Dec): painted timber, brick and a stepped gable, white
# trim, shutters and tulip boxes. ------------------------------------------------------------
ZAAN_GREEN, DELFT_BLUE = linear((92, 146, 112)), linear((122, 158, 186))
BRICK, SLATE, CLAY = linear((176, 106, 80)), linear((112, 124, 142)), linear((224, 138, 84))
TRIM, GLASS = linear((246, 242, 230)), linear((74, 96, 112))
RED_PAINT, LEAF_BOX = linear((186, 52, 44)), linear((84, 136, 62))
TULIPS = [linear((222, 52, 48)), linear((248, 200, 64)), linear((236, 120, 150)), linear((250, 240, 226))]
SOUTH, EAST, NORTH, WEST = (math.radians(a) for a in (-90, 0, 90, 180))


class House:
    """A house with its ridge running back from its front gable, which faces south before `turn`.
    No two faces may touch back to back: lighten_land.py drops both as hidden."""

    def __init__(self, x, y, turn, w, d, wall_h, roof_h, seed):
        self.s, self.r = Shape(), random.Random(seed)
        self.o, self.turn = Vector((x, y, 0)), turn
        self.hw, self.hd, self.wall_h, self.roof_h = w / 2, d / 2, wall_h, roof_h
        self.proud = 0.0  # how far out the next windows sit, on a gable thicker than its wall

    def at(self, x, y, z):
        return self.o + Matrix.Rotation(self.turn, 3, "Z") @ Vector((x, y, z))

    def on(self, side, along, z, out=0.0):
        """A spot on a wall: along it to the right as you look at it, up, and out from it."""
        n, u = Vector((math.cos(side), math.sin(side), 0)), Vector((-math.sin(side), math.cos(side), 0))
        return self.at(*(n * ((self.hw if side in (EAST, WEST) else self.hd) + out) + u * along + Vector((0, 0, z))))

    def piece(self, side, along, z, w, h, deep, colour, out=0.0, tilt=0.0):
        """A flat board, frame or pane fixed to a wall; tilt turns it in the wall's plane."""
        turn = Matrix.Rotation(self.turn + side, 3, "Z") @ Matrix.Rotation(tilt, 3, "X")
        box(self.s, self.on(side, along, z, self.proud + out + deep / 2), (deep, w, h), PLAIN, colour, turn=turn)

    def half_width(self, side, z):
        """Half the wall's width at a height: the gable ends draw in to the ridge."""
        if side in (EAST, WEST):
            return self.hd
        return self.hw * min(1.0, max(0.0, 1 - (z - self.wall_h) / self.roof_h))

    def boards(self, colour, board=0.15):
        """Overlapping painted boards on all four walls, each with a small lip that catches the light."""
        for side in (SOUTH, EAST, NORTH, WEST):
            top = self.wall_h + (self.roof_h if side in (SOUTH, NORTH) else 0)
            cuts = [0.14 + board * k for k in range(99) if 0.14 + board * k < top - 0.02] + [top]
            if side in (SOUTH, NORTH):
                cuts = sorted({c for c in cuts if abs(c - self.wall_h) > 0.05} | {self.wall_h})
            for z0, z1 in zip(cuts, cuts[1:]):
                w0, w1, c = self.half_width(side, z0), self.half_width(side, z1), tint(colour, self.r.uniform(0.9, 1.08))
                self.s.face([self.on(side, -w0, z0, 0.022), self.on(side, w0, z0, 0.022), self.on(side, w1, z1), self.on(side, -w1, z1)], PLAIN, c)
                self.s.face([self.on(side, -w0, z0), self.on(side, w0, z0), self.on(side, w0, z0, 0.022), self.on(side, -w0, z0, 0.022)], PLAIN, tint(colour, 0.6))
            for end in (-1, 1):  # white corner boards
                self.piece(side, end * (self.half_width(side, 0) - 0.025), self.wall_h / 2 + 0.05, 0.07, self.wall_h - 0.1, 0.035, TRIM)

    def bricks(self, colour, sides, loose):
        for side in sides:
            h = self.wall_h
            self.s.face([self.on(side, -self.half_width(side, 0), -0.1), self.on(side, self.half_width(side, 0), -0.1),
                         self.on(side, self.half_width(side, 0), h), self.on(side, -self.half_width(side, 0), h)], PLAIN, colour)
            if side in (SOUTH, NORTH):
                self.s.face([self.on(side, -self.hw, h), self.on(side, self.hw, h), self.on(side, 0, h + self.roof_h)], PLAIN, colour)
        for k in range(loose):  # single bricks, paler or darker, proud of the wall
            side = sides[k % len(sides)]
            along = self.r.uniform(-0.9, 0.9) * (self.half_width(side, 0) - 0.06)
            self.piece(side, along, 0.2 + 0.07 * self.r.randrange(15), 0.13, 0.055, 0.014, tint(colour, self.r.choice((0.72, 0.84, 1.2, 1.35))))

    def plinth(self):
        for side in (SOUTH, EAST, NORTH, WEST):
            self.piece(side, 0, 0.02, 2 * self.half_width(side, 0) + 0.06, 0.26, 0.035, tint(STONE, self.r.uniform(0.9, 1.05)))

    def roof(self, mat, colour, rows, front, back, eave=0.15, thick=0.07):
        """Two thick slopes laid in rows, each row hanging over the one below."""
        ends = (-self.hd - front, self.hd + back)
        for side in (-1, 1):
            run, rise = self.hw + eave, self.roof_h * (self.hw + eave) / self.hw
            low = self.wall_h + self.roof_h - rise
            up = Vector((side * rise, 0, run)).normalized()
            spot = lambda t, y, lift: self.at(*(Vector((side * run * (1 - t), y, low + rise * t)) + up * lift))
            quad = lambda pts, m, c, uv=None: self.s.face(pts if side > 0 else pts[::-1], m, c, uv if side > 0 or not uv else uv[::-1])
            for k in range(rows):
                t0, t1 = k / rows, (k + 1) / rows
                c = colour if mat is THATCH_T else tint(colour, self.r.uniform(0.86, 1.12))
                quad([spot(t0, ends[0], thick + 0.025), spot(t0, ends[1], thick + 0.025), spot(t1, ends[1], thick), spot(t1, ends[0], thick)], mat, c,
                     [(0, t0), (ends[1] - ends[0], t0), (ends[1] - ends[0], t1), (0, t1)])
                foot = 0.0 if k == 0 else thick
                dark = tint(WOOD_DARK if mat is THATCH_T else colour, 0.7)
                quad([spot(t0, ends[0], foot), spot(t0, ends[1], foot), spot(t0, ends[1], thick + 0.025), spot(t0, ends[0], thick + 0.025)], PLAIN, HAY[1] if mat is THATCH_T else dark)
            quad([spot(0, ends[1], 0), spot(0, ends[0], 0), spot(1, ends[0], 0), spot(1, ends[1], 0)], PLAIN, WOOD_DARK)  # the underside
            for y, flip in ((ends[0], 1), (ends[1], -1)):  # the cut ends
                quad([spot(0, y, 0), spot(0, y, thick + 0.02), spot(1, y, thick), spot(1, y, 0)][::flip], PLAIN, HAY[1] if mat is THATCH_T else tint(colour, 0.75))
        ridge = self.wall_h + self.roof_h + thick
        tube(self.s, self.at(0, ends[0] - 0.01, ridge), self.at(0, ends[1] + 0.01, ridge), 0.06, 0.06, 6, PLAIN, HAY[1] if mat is THATCH_T else tint(colour, 0.85))

    def barge_boards(self, front):
        """White boards up the front gable, crossed by a small post at the top."""
        slope = math.atan2(self.roof_h, self.hw)
        long = math.hypot(self.roof_h, self.hw) + 0.2
        for end in (-1, 1):
            mid = (self.hw + 0.02) / 2
            self.piece(SOUTH, end * mid, self.wall_h + self.roof_h * (1 - mid / self.hw) + 0.035, long, 0.1, 0.035, TRIM, out=front, tilt=-end * slope)
        self.piece(SOUTH, 0, self.wall_h + self.roof_h + 0.06, 0.05, 0.36, 0.05, TRIM, out=front + 0.01)

    def stepped_gable(self, colour, steps=4):
        """A brick front that climbs past the roof in steps, each capped in white."""
        rise = (self.roof_h + 0.16) / steps
        for k in range(steps):
            half = self.hw + 0.05 - k * (self.hw - 0.1) / (steps - 0.4)
            z = self.wall_h + rise * k
            self.piece(SOUTH, 0, z + rise / 2, 2 * half, rise, 0.12, tint(colour, 1.04), out=-0.06)
            self.piece(SOUTH, 0, z + rise, 2 * half + 0.05, 0.045, 0.16, TRIM, out=-0.075)
        self.piece(SOUTH, 0, self.wall_h, 2 * self.hw + 0.12, 0.05, 0.09, TRIM)

    def window(self, side, along, z, w=0.24, h=0.3, shutter=None, tulips=False, lit=False):
        self.piece(side, along, z, w + 0.08, h + 0.08, 0.035, TRIM)
        self.piece(side, along, z, w, h, 0.012, GLOW_PANE if lit else GLASS, out=0.032)
        self.piece(side, along, z, 0.02, h, 0.01, TRIM, out=0.04)
        self.piece(side, along, z + h * 0.12, w, 0.02, 0.01, TRIM, out=0.04)
        if shutter:
            for end in (-1, 1):
                a, sw = along + end * (w / 2 + 0.04 + 0.065), 0.12
                self.piece(side, a, z, sw, h + 0.06, 0.035, shutter)
                for tip in (-1, 1):  # the old hourglass pattern
                    pts = [self.on(side, a - sw * 0.38, z + tip * h * 0.44, 0.045), self.on(side, a + sw * 0.38, z + tip * h * 0.44, 0.045), self.on(side, a, z, 0.045)]
                    self.s.face(pts if tip < 0 else pts[::-1], PLAIN, TRIM)
        if tulips:
            low = z - h / 2 - 0.09
            self.piece(side, along, low, w + 0.12, 0.09, 0.11, WOOD_PALE, out=0.02)
            self.piece(side, along, low + 0.06, w + 0.08, 0.05, 0.08, LEAF_BOX, out=0.035)
            n = 5
            for k in range(n):
                foot = self.on(side, along + (k - (n - 1) / 2) * (w + 0.04) / n, low + 0.07, 0.075 + 0.02 * (k % 2))
                lean = Vector((self.r.uniform(-0.01, 0.01), self.r.uniform(-0.01, 0.01), 0))
                tube(self.s, foot, foot + lean + Vector((0, 0, 0.06)), 0.012, 0.008, 3, PLAIN, LEAF_BOX)
                bud = foot + lean + Vector((0, 0, 0.055))
                tube(self.s, bud, bud + Vector((0, 0, 0.04)), 0.012, 0.03, 4, PLAIN, TULIPS[(k + n) % 4])
                tube(self.s, bud + Vector((0, 0, 0.04)), bud + Vector((0, 0, 0.07)), 0.03, 0.01, 4, PLAIN, tint(TULIPS[(k + n) % 4], 1.1))

    def door(self, side, along, colour, h=1.02, w=0.36):
        """A Dutch door, its two halves apart, with a light above and a stone step."""
        self.piece(side, along, (h + 0.16) / 2 + 0.04, w + 0.1, h + 0.16, 0.035, TRIM)
        self.piece(side, along, 0.06 + h * 0.23, w, h * 0.46, 0.03, colour, out=0.03)
        self.piece(side, along, 0.06 + h * 0.72, w, h * 0.48, 0.03, colour, out=0.03)
        self.piece(side, along, h + 0.11, w, 0.09, 0.012, GLOW_PANE, out=0.032)
        self.piece(side, along + w * 0.36, h * 0.56, 0.035, 0.035, 0.03, BRASS, out=0.058)
        self.piece(side, along, 0.04, w + 0.2, 0.09, 0.17, STONE)

    def chimney(self, x, y, up, colour):
        z0 = self.wall_h + self.roof_h * (1 - abs(x) / self.hw) - 0.1
        top = self.wall_h + self.roof_h + up
        turn = Matrix.Rotation(self.turn, 3, "Z")
        box(self.s, self.at(x, y, (z0 + top) / 2), (0.2, 0.2, top - z0), PLAIN, colour, turn=turn)
        box(self.s, self.at(x, y, top - 0.02), (0.27, 0.27, 0.06), PLAIN, TRIM, turn=turn)
        for px in (-0.05, 0.05):
            tube(self.s, self.at(x + px, y, top), self.at(x + px, y, top + 0.12), 0.04, 0.035, 6, PLAIN, CLAY)
        return self.at(x, y, top + 0.12)


GLOW_PANE, BRASS = linear((236, 200, 124)), linear((206, 158, 64))

# The bakery on the west lane, north of the farmhouse, in brick with a stepped gable; the north-west
# corner stays open, as the drone comes in low across it from the pine wood.
bakery = House(-5.75, 3.4, math.radians(-8), 1.1, 0.95, 1.35, 0.85, 271)
bakery.bricks(BRICK, (SOUTH, EAST, NORTH, WEST), 44)
bakery.plinth()
bakery.roof(PLAIN, SLATE, 6, -0.04, 0.08, eave=0.1)
bakery.stepped_gable(BRICK)
bakery.door(SOUTH, -0.29, ZAAN_GREEN)
bakery.window(SOUTH, 0.22, 0.72, 0.36, 0.34, lit=True)
bakery.proud = 0.06
bakery.window(SOUTH, 0, 1.68, 0.18, 0.22, lit=True)
bakery.proud = 0.0
bakery.window(EAST, 0, 0.82, 0.26, 0.32, shutter=ZAAN_GREEN, tulips=True)
for k in range(6):  # a striped awning over the shop window, and loaves on the shelf under it
    x0, x1 = -0.03 + 0.5 * k / 6, -0.03 + 0.5 * (k + 1) / 6
    o = 0.006 * (k % 2)  # the red stripes lie a hair proud, so lightening keeps every edge crisp
    pts = [bakery.on(SOUTH, x0, 1.0 + o, 0.26 + o), bakery.on(SOUTH, x1, 1.0 + o, 0.26 + o), bakery.on(SOUTH, x1, 1.16 + o, 0.02), bakery.on(SOUTH, x0, 1.16 + o, 0.02)]
    colour = RED_PAINT if k % 2 else TRIM
    bakery.s.face(pts, PLAIN, colour)
    bakery.s.face([p - Vector((0, 0, 0.015)) for p in pts[::-1]], PLAIN, tint(colour, 0.7))
    bakery.s.face([bakery.on(SOUTH, x, z, 0.262 + o) for x, z in ((x0, 0.93), (x1, 0.93), (x1, 1.0 + o), (x0, 1.0 + o))], PLAIN, colour)
bakery.piece(SOUTH, 0.22, 0.5, 0.48, 0.04, 0.16, WOOD_PALE)
for k in range(3):
    blob(bakery.s, bakery.on(SOUTH, 0.08 + 0.14 * k, 0.5, 0.1), 0.055, PLAIN, linear((206, 142, 74)), 0.8, seed=280 + k, rough=0.08)
smoke_top = bakery.chimney(0.2, 0.22, 0.2, BRICK)
place("bakery", bakery.s.mesh("bakery"))
print("CHIMNEY_TOP_GODOT", (round(smoke_top.x, 2), round(smoke_top.z, 2), round(-smoke_top.y, 2)))

# A blue timber cottage under clay tiles at the south-west corner, by the hedge with the rust wastes.
small = House(-5.8, -5.75, math.radians(12), 1.0, 0.95, 1.25, 0.75, 272)
small.boards(DELFT_BLUE)
small.plinth()
small.roof(PLAIN, CLAY, 6, 0.1, 0.1)
small.barge_boards(0.1)
small.door(SOUTH, -0.2, RED_PAINT)
small.window(SOUTH, 0.24, 0.78, 0.2, 0.28, tulips=True)
small.window(SOUTH, 0, 1.52, 0.17, 0.2)
small.window(EAST, 0, 0.8, 0.24, 0.3, shutter=RED_PAINT, tulips=True)
small.window(NORTH, 0, 0.8, 0.24, 0.3, shutter=RED_PAINT, tulips=True)
small.chimney(-0.18, 0.2, 0.16, BRICK)
place("cottage", small.s.mesh("cottage"))

# The farmhouse on field 3's west side, on the lane: green timber under thatch, like the mill's cap.
# The mark played on field 3 leans on its east wall, so nothing there stands out more than a shutter.
farm = House(-5.55, 0.0, 0.0, 0.9, 1.7, 1.35, 0.82, 273)
farm.boards(ZAAN_GREEN)
farm.plinth()
farm.roof(THATCH_T, (1, 1, 1), 3, 0.13, 0.13, thick=0.1)
farm.barge_boards(0.13)
farm.door(SOUTH, -0.16, RED_PAINT)
farm.window(SOUTH, 0.24, 0.8, 0.16, 0.28, tulips=True)
farm.window(SOUTH, 0, 1.62, 0.2, 0.24, lit=True)
for along in (-0.52, 0.0, 0.52):
    farm.window(EAST, along, 0.84, 0.2, 0.32, shutter=RED_PAINT)
farm.window(NORTH, 0, 0.84, 0.24, 0.32, shutter=RED_PAINT, tulips=True)
farm.chimney(0.0, 0.35, 0.2, BRICK)
place("farmhouse", farm.s.mesh("farmhouse"))

# The Bell Mill: a round windmill on the river's bank where it splits. Whitewashed stone that shows
# its bones at the foot, a timber stage, a thatched cap with the village bell on top, and four big
# canvas sails. It faces south-west, over the green and to the play camera, so the whole turning
# circle stays inside the land and in front of cliff falls' nearest pillar, which comes down to
# (5.67, 5.67).
MX, MY, MILL_SIDES = 5.2, 5.24, 16
CLOTH = [linear((238, 224, 192)), linear((230, 212, 176))]
PATCH = [linear((196, 96, 70)), linear((104, 134, 160))]
GLOW = linear((232, 196, 120))
DARK, PANE = linear((40, 44, 44)), linear((70, 82, 90))
mill = Shape()
mill_rng = random.Random(462)  # its own, so nothing else on the land moves


def round_at(angle, r, z):
    return Vector((MX + math.cos(angle) * r, MY + math.sin(angle) * r, z))


def tower_r(z):
    """The tower's radius at a height: it draws in as it climbs, with a slight curve."""
    t = z / 2.5
    return 0.54 - 0.2 * t + 0.045 * t * t


def ring_wall(z0, z1, r0, r1, mat, colour_of, k_from=0, k_to=MILL_SIDES, uv=None):
    for k in range(k_from, k_to):
        a0, a1 = 2 * math.pi * k / MILL_SIDES, 2 * math.pi * (k + 1) / MILL_SIDES
        mill.face([round_at(a0, r0, z0), round_at(a1, r0, z0), round_at(a1, r1, z1), round_at(a0, r1, z1)], mat, colour_of(k), uv and uv(k))


# The wall in courses, each a hair different, as if limewashed by hand.
COURSES = (0.24, 0.62, 1.05, 1.5, 2.0, 2.5)
for z0_, z1_ in zip(COURSES, COURSES[1:]):
    ring_wall(z0_, z1_, tower_r(z0_), tower_r(z1_), PLAIN, lambda k: tint(WHITE, mill_rng.uniform(0.93, 1.03)))
# Bare stone at the foot, climbing higher where the limewash has worn away.
ring_wall(-0.05, 0.24, 0.6, 0.57, STONE_T, lambda k: STONE, uv=lambda k: [(k / 4, 0), ((k + 1) / 4, 0), ((k + 1) / 4, 0.17), (k / 4, 0.17)])
for k in range(MILL_SIDES):  # the footing's top
    a0, a1 = 2 * math.pi * k / MILL_SIDES, 2 * math.pi * (k + 1) / MILL_SIDES
    mill.face([round_at(a0, 0.57, 0.24), round_at(a1, 0.57, 0.24), round_at(a1, 0.5, 0.24), round_at(a0, 0.5, 0.24)], PLAIN, STONE)
for _ in range(20):
    a, z = mill_rng.uniform(0, 2 * math.pi), 0.3 + 1.9 * mill_rng.random() ** 2.2
    w, h = mill_rng.uniform(0.12, 0.2), mill_rng.uniform(0.07, 0.11)
    r = tower_r(z) * math.cos(math.pi / MILL_SIDES)
    box(mill, round_at(a, r, z), (0.035, w, h), PLAIN, tint(STONE, mill_rng.uniform(0.85, 1.1)), turn=Matrix.Rotation(a, 3, "Z"),
        jitter=0.008, rng=mill_rng)


def on_wall(angle, z, out, w, h, colour, deep=0.05):
    """A flat piece on the tower's wall: a door, a frame, a pane."""
    box(mill, round_at(angle, tower_r(z) * math.cos(math.pi / MILL_SIDES) + out, z), (deep, w, h), PLAIN, colour, turn=Matrix.Rotation(angle, 3, "Z"))


FRONT = math.radians(225)  # south-west
DOOR = math.radians(258)
on_wall(DOOR, 0.62, 0.03, 0.46, 1.1, STONE, 0.09)  # stone jambs, then the plank door
on_wall(DOOR, 0.6, 0.06, 0.34, 1.0, WOOD, 0.09)
for dz in (0.35, 0.85):
    on_wall(DOOR, dz, 0.075, 0.34, 0.05, IRON, 0.09)
for angle, z in ((math.radians(200), 0.8), (math.radians(256), 1.86), (math.radians(180), 1.9), (math.radians(330), 1.5)):
    on_wall(angle, z, 0.0, 0.28, 0.32, WOOD_DARK)
    on_wall(angle, z, 0.012, 0.19, 0.22, GLOW if z > 1.8 else PANE)
    on_wall(angle, z, 0.02, 0.025, 0.24, WOOD_DARK)
    on_wall(angle, z - 0.18, 0.03, 0.34, 0.04, STONE, 0.1)  # the sill
for angle, w in ((math.radians(140), 0.4), (math.radians(28), 0.36)):  # the river slips past through two low arches
    box(mill, round_at(angle, 0.575, 0.06), (0.06, w, 0.24), PLAIN, DARK, turn=Matrix.Rotation(angle, 3, "Z"))

# The stage: a timber walk round the front, where the miller sets the sails.
STAGE_Z, STAGE_R, K0, K1 = 1.26, 0.76, 6, 14
for k in range(K0, K1):
    a0, a1 = 2 * math.pi * k / MILL_SIDES, 2 * math.pi * (k + 1) / MILL_SIDES
    plank = mill_rng.choice((WOOD, WOOD_PALE, WOOD))
    r_in = tower_r(STAGE_Z) - 0.03
    for z, order in ((STAGE_Z, 1), (STAGE_Z - 0.05, -1)):
        mill.face([round_at(a0, r_in, z), round_at(a0, STAGE_R, z), round_at(a1, STAGE_R, z), round_at(a1, r_in, z)][::order], PLAIN, plank if order > 0 else WOOD_DARK)
    mill.face([round_at(a0, STAGE_R, STAGE_Z - 0.05), round_at(a1, STAGE_R, STAGE_Z - 0.05), round_at(a1, STAGE_R, STAGE_Z), round_at(a0, STAGE_R, STAGE_Z)], PLAIN, WOOD_DARK)
    tube(mill, round_at(a0, STAGE_R - 0.03, STAGE_Z + 0.22), round_at(a1, STAGE_R - 0.03, STAGE_Z + 0.22), 0.018, 0.018, 4, PLAIN, WOOD_PALE)
for k in range(K0, K1 + 1):
    a = 2 * math.pi * k / MILL_SIDES
    tube(mill, round_at(a, STAGE_R - 0.03, STAGE_Z), round_at(a, STAGE_R - 0.03, STAGE_Z + 0.24), 0.018, 0.018, 4, PLAIN, WOOD_PALE)
    if k % 2 == 0:  # struts down to the wall
        tube(mill, round_at(a, STAGE_R - 0.08, STAGE_Z - 0.04), round_at(a, tower_r(0.86) - 0.02, 0.86), 0.026, 0.026, 4, PLAIN, WOOD)
# A lantern on the stage's corner: the night light of the land's glow table hangs here.
lamp_at = round_at(2 * math.pi * 13 / MILL_SIDES, STAGE_R + 0.05, STAGE_Z + 0.16)
box(mill, lamp_at, (0.1, 0.1, 0.14), PLAIN, GLOW)
box(mill, lamp_at + Vector((0, 0, 0.09)), (0.14, 0.14, 0.035), PLAIN, IRON)
print("MILL_LANTERN_GODOT", (round(lamp_at.x, 2), round(lamp_at.z, 2), round(-lamp_at.y, 2)))

# The cap: a timber curb, then three skirts of thatch, each hanging over the one below.
ring_wall(2.42, 2.52, 0.42, 0.42, PLAIN, lambda k: WOOD_DARK)
for z0_, r0_, z1_, r1_ in ((2.42, 0.56, 2.82, 0.4), (2.76, 0.46, 3.1, 0.27), (3.04, 0.33, 3.34, 0.08)):
    for k in range(MILL_SIDES):
        a0, a1 = 2 * math.pi * k / MILL_SIDES, 2 * math.pi * (k + 1) / MILL_SIDES
        dip = [0.03 * math.sin(2.7 * j + 9 * z0_) for j in (k, (k + 1) % MILL_SIDES)]  # ragged straw ends
        both(mill, [round_at(a0, r0_, z0_ + dip[0]), round_at(a1, r0_, z0_ + dip[1]), round_at(a1, r1_, z1_), round_at(a0, r1_, z1_)],
             THATCH_T, (1, 1, 1), [(k / 5, 0), ((k + 1) / 5, 0), ((k + 0.8) / 5, 0.8), ((k + 0.2) / 5, 0.8)])
# The bell cote on top, big enough to see from the play view.
for a in (45, 135, 225, 315):
    tube(mill, round_at(math.radians(a), 0.13, 3.18), round_at(math.radians(a), 0.12, 3.62), 0.02, 0.02, 4, PLAIN, WOOD_DARK)
for k in range(4):  # its little shingle roof
    a0, a1 = math.radians(45 + 90 * k), math.radians(135 + 90 * k)
    mill.face([round_at(a0, 0.21, 3.6), round_at(a1, 0.21, 3.6), Vector((MX, MY, 3.8))], PLAIN, WOOD if k % 2 else WOOD_PALE)
    mill.face([round_at(a1, 0.21, 3.6), round_at(a0, 0.21, 3.6), Vector((MX, MY, 3.6))], PLAIN, WOOD_DARK)
tube(mill, (MX, MY, 3.4), (MX, MY, 3.53), 0.1, 0.045, 8, PLAIN, BRASS)
tube(mill, (MX, MY, 3.53), (MX, MY, 3.6), 0.012, 0.012, 4, PLAIN, IRON)

# The windshaft comes out of a small dormer in the cap, tipped up a little as on a real mill.
HUB_Z, HUB_OUT, TIP = 2.78, 0.68, math.radians(7)
turn_front = Matrix.Rotation(FRONT, 3, "Z") @ Matrix.Rotation(-TIP, 3, "Y")
hub = round_at(FRONT, HUB_OUT, HUB_Z)
back = lambda d: hub - turn_front @ Vector((d, 0, 0))
box(mill, back(0.32), (0.26, 0.26, 0.24), PLAIN, WOOD, turn=turn_front)
box(mill, back(0.31) + Vector((0, 0, 0.14)), (0.32, 0.34, 0.04), PLAIN, WOOD_DARK, turn=turn_front)
tube(mill, back(0.3), back(-0.06), 0.055, 0.055, 8, PLAIN, WOOD_DARK)
place("bell_mill", mill.mesh("bell_mill"))

# The sails: four lattice frames with canvas on, a part of their own so the game can turn them.
# Modelled round the hub, the wind coming from -Y.
sails = Shape()
SAIL_R, SAIL_IN, SAIL_W = 1.4, 0.34, 0.4
tube(sails, (0, 0.05, 0), (0, -0.09, 0), 0.1, 0.075, 8, PLAIN, WOOD_DARK)
tube(sails, (0, -0.09, 0), (0, -0.13, 0), 0.075, 0.02, 8, PLAIN, BRASS)
for k in range(4):
    turn = Matrix.Rotation(math.pi / 2 * k + math.radians(20), 3, "Y")
    at = lambda x, y, z: turn @ Vector((x, y, z))
    tube(sails, at(0, 0, 0), at(0, 0, SAIL_R), 0.038, 0.022, 4, PLAIN, WOOD)  # the stock
    twist = lambda z: 0.10 - 0.05 * (z - SAIL_IN) / (SAIL_R - SAIL_IN)  # set to catch the wind, flatter at the tip
    lift = lambda x, z: -0.02 + twist(z) * x / SAIL_W
    for j in range(6):  # the bars across
        z = SAIL_IN + (SAIL_R - 0.03 - SAIL_IN) * j / 5
        tube(sails, at(-0.09, lift(-0.09, z), z), at(SAIL_W, lift(SAIL_W, z), z), 0.013, 0.013, 4, PLAIN, WOOD_PALE)
    for x in (-0.09, SAIL_W):  # and the long laths
        tube(sails, at(x, lift(x, SAIL_IN), SAIL_IN), at(x, lift(x, SAIL_R - 0.03), SAIL_R - 0.03), 0.014, 0.014, 4, PLAIN, WOOD_PALE)
    rows, cols = 5, 3
    cloth = lambda i, j, back=0.0: at(0.03 + (SAIL_W - 0.045) * i / cols, lift(0.03 + (SAIL_W - 0.045) * i / cols, SAIL_IN + (SAIL_R - 0.04 - SAIL_IN) * j / rows)
                            - 0.02 - 0.035 * math.sin(math.pi * i / cols) + back, SAIL_IN + 0.01 + (SAIL_R - 0.05 - SAIL_IN) * j / rows)
    for i in range(cols):
        for j in range(rows):  # canvas, bellied by the wind
            colour = CLOTH[(i + k) % 2]
            # The two sides lie a little apart: lighten_land.py drops faces that touch, as hidden.
            sails.face([cloth(i, j), cloth(i + 1, j), cloth(i + 1, j + 1), cloth(i, j + 1)], PLAIN, colour)
            sails.face([cloth(i, j + 1, 0.012), cloth(i + 1, j + 1, 0.012), cloth(i + 1, j, 0.012), cloth(i, j, 0.012)], PLAIN, tint(colour, 0.9))
    # A square patch sewn on: a loose piece, so lightening the model can't smear its colour.
    i, j = ((1, 3), (1, 1), (0.6, 3.6), (1.2, 2))[k]
    sails.face([cloth(i, j, -0.014), cloth(i + 1, j, -0.014), cloth(i + 1, j + 0.7, -0.014), cloth(i, j + 0.7, -0.014)], PLAIN, PATCH[k % 2])
o = place("mill_sails", sails.mesh("mill_sails"), hub)
o.rotation_euler = (-TIP, 0, FRONT + math.pi / 2)

# By the mill: flour sacks and a hand cart at the edge of field 2; hens in the farmyard (field 3).
yard = Shape()
for k, (x, y) in enumerate(((4.46, 5.2), (4.34, 5.32), (5.12, 4.48), (5.26, 3.1))):
    blob(yard, (x, y, height(x, y) - 0.02), 0.13, PLAIN, SACK, 1.15, seed=600 + k, rough=0.12)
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
    tube(s, top, top + Vector((0, 0, tall * 0.25)), 0.08, 0.05, 6, PLAIN, WOOD_DARK)  # up into the crown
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
