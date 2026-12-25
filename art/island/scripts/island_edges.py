"""Build the ground, rock and plants that fill the island out to its rim (issue #197; decisions of 16 and
24 Dec).

    Blender -b -P art/island/scripts/island_edges.py
    Blender -b -P art/island/scripts/island_cliffs.py   (the cliffs below; needs this one's rim.json)
    python art/tools/lighten_land.py island_fill
    python art/island/scripts/island_seams.py   (after any land or the fill changes: closes the ground)
    python art/tools/give_backs.py              (then closes what can be seen into)

Reads every land's .glb from assets/art, so run it after a land changes its outer ground. Writes
assets/art/island/island_fill.glb and models/rim.json, from which island_cliffs.py builds each land's own
rock down the island's side. What runs over the rim, and where its water comes from, is in rim.py; the
crag behind the cliff falls and the cove's headland are in crags.py, the snowy ridge's peaks and
glacier in peaks.py.

The island is round (decision, 16 Dec: concept R2, round-island_s102): every land is trimmed to a
circle RADIUS from the board's centre, as game/world/round_island.gd does in the game, and each outer
land is filled out to it with its own ground and props in assets/art/island/island_fill.glb. Rays
cast down onto the trimmed lands find where each land's own ground ends; the fill runs from there to
the rim. The island's origin is the board's centre at height 0, axes as in
docs/import-format.md (Blender +Y is north).
"""
import json, math, os, random, re, sys
from pathlib import Path
import bpy
import numpy as np
import bmesh
from PIL import Image
from mathutils import Vector

here = Path(__file__).resolve()
art = str(here.parents[1])
repo = str(here.parents[3])
sys.path.insert(0, str(here.parents[2] / "lands/snowy_ridge/scripts"))
from kit import Shape, blob, linear, material  # noqa: E402
sys.path.insert(0, str(here.parent))
import falling  # noqa: E402
import rim  # noqa: E402
from rock import boulder, rgb, stack  # noqa: E402
import crags, peaks  # noqa: E402

LANDS = ["pine_wood", "snowy_ridge", "cliff_falls", "rust_wastes", "village_green", "pirate_cove",
         "blossom_hills", "jungle_falls", "standing_stones"]
HALF = 18.0
RADIUS = rim.RADIUS  # the circle; game/world/round_island.gd trims the lands to it too
BIG = 4.0  # a land's part at least this wide is cut off at the rim; a smaller one past it goes
RAYS = rim.RAYS
FILL_RAYS = 360

# What fills each land out to the rim: its own outer ground (by name in its .glb, for the game to
# lend its material), how much that ground rolls, and which of its own props stand on it (names up
# to a trailing _number) and how far apart. Generated rocks lend the material of `rocks`.
FILL = {
    # Its own ground runs all the way: the wood is filled in right to the rim (decision, 24 Dec), trees
    # first, then what grows and lies under them.
    "pine_wood": dict(ground="beyond_ground", roll=0.25, props=["tree", "young", "edge"], gap=1.45, most=46, own=True,
                      under=dict(props=["bush", "fern", "log", "stump"], gap=0.75, most=110)),
    "snowy_ridge": dict(ground="north_snow", roll=0.45, props=[], gap=2.0, most=0),
    "cliff_falls": dict(ground="beyond_east", roll=0.3, props=[], rocks="east_edge", stacks=True, turf=(84, 108, 54), painted=True),
    "rust_wastes": dict(ground="dunes_west", roll=0.9, props=["almond"], gap=4.0, most=8, rocks="buggy"),
    "pirate_cove": dict(ground="ocean", roll=0.0, props=[], rocks="headland"),
    "blossom_hills": dict(ground="hills_west", roll=0.9, props=["sakura", "almond", "maple", "pine"], gap=2.4, most=30),
    # A buffer of the jungle's own mossy edge ground, thick with trees, rather than its whole-land picture.
    "jungle_falls": dict(ground="south_edge", roll=0.4, props=["jungle_tree"], gap=1.3, most=60),
    # A buffer of the heath's own turf (its cliff lip), with low mossy tussocks, boulders and a few of
    # the slim leaning stones (rebuild, 24 Dec: moss green as in the land's day painting, and no
    # heather by day, so the night's heather is the change; the great ring stones stay in the land,
    # so none stands in front of the play view).
    "standing_stones": dict(ground="cliff_lip", roll=0.35, props=["edge_stone"], gap=1.1, most=6,
                            rocks="boulders", heath=True, painted=True, turf=(84, 98, 60), heath_count=60,
                            heath_colours=[(84, 98, 54), (92, 104, 58), (76, 90, 52), (104, 112, 66)], heath_squash=0.32, heath_size=(0.22, 0.42),
                            ),
}

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
scene = bpy.context.scene


# --- The lands, trimmed to the circle as the game trims them. ------------------------------------
lands, land_key, node_name, offset = [], {}, {}, {}
for i, key in enumerate(LANDS):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(repo, f"assets/art/{key}/{key}.glb"))
    root = Vector(((i % 3 - 1) * 12.0, -(i // 3 - 1) * 12.0, 0))
    offset[key] = root
    for o in set(bpy.data.objects) - before:
        node_name[o] = re.sub(r"\.\d{3}$", "", o.name)  # its name in the game, before Blender's .001
        if o.parent is None:
            o.location += root
        lands.append(o)
        land_key[o] = key
bpy.context.view_layer.update()


def trim():
    """game/world/round_island.gd does the same: a big part is cut off at the rim, a small one
    reaching past it goes."""
    for o in list(lands):
        if o.type != "MESH":
            continue
        box = [o.matrix_world @ Vector(c) for c in o.bound_box]
        x0, x1 = min(b.x for b in box), max(b.x for b in box)
        y0, y1 = min(b.y for b in box), max(b.y for b in box)
        if max(math.hypot(x, y) for x in (x0, x1) for y in (y0, y1)) <= RADIUS:
            continue
        if max(x1 - x0, y1 - y0) >= BIG:
            o.data = o.data.copy()
            mw = o.matrix_world.copy()
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.triangulate(bm, faces=bm.faces)
            far = {v: (mw @ v.co).xy.length > RADIUS for v in bm.verts}
            for e in list(bm.edges):  # a new corner wherever an edge crosses the circle
                a, b = e.verts
                if far[a] == far[b]:
                    continue
                if far[a]:
                    a, b = b, a
                p, d = (mw @ a.co).xy, (mw @ b.co).xy - (mw @ a.co).xy
                half = p.dot(d) / d.length_squared
                t = -half + math.sqrt(max(half * half - (p.length_squared - RADIUS ** 2) / d.length_squared, 0))
                far[bmesh.utils.edge_split(e, a, min(max(t, 0.0), 1.0))[1]] = None
            for f in list(bm.faces):
                rim_ = [v for v in f.verts if far[v] is None]
                if len(rim_) == 2 and not any(rim_[0] in e.verts and rim_[1] in e.verts for e in f.edges):
                    bmesh.utils.face_split(f, *rim_)
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if far[v]], context="VERTS")
            bm.to_mesh(o.data)
            bm.free()
        else:
            lands.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)


trim()
bpy.context.view_layer.update()
depsgraph = bpy.context.evaluated_depsgraph_get()

# The lands' ground, sea and water: the rays look through trees, peaks, cliffs and houses to these.
GROUND = {"ground", "beyond_ground", "beyond_east", "north_snow", "drifts", "dunes_west", "hills_south", "hills_west",
          "ocean", "sandbar", "surf", "surf_sandbar", "water", "east_edge", "south_edge", "cliff_lip", "banks", "paths"}


def ground(x, y):
    """Height of the lands' ground at (x, y), and what it is, or None where there is none."""
    origin = Vector((x, y, 60))
    for _ in range(24):
        hit, at, _n, _i, ob, _m = scene.ray_cast(depsgraph, origin, Vector((0, 0, -1)))
        if not hit or at.z < -1.5:
            return None
        if node_name.get(ob, ob.name) in GROUND:
            return at.z, ob
        origin = at - Vector((0, 0, 0.01))
    return None


def land_of(x, y):
    """The land a spot past the board belongs to: the one whose side or corner it lies off."""
    x, y = max(-HALF + 0.1, min(HALF - 0.1, x)), max(-HALF + 0.1, min(HALF - 0.1, y))
    col = min(2, max(0, int((x + HALF) // 12)))
    row = min(2, max(0, int((HALF - y) // 12)))
    return LANDS[row * 3 + col]


def rim_land(x, y):
    """The land whose edge this is: the snowy ridge's goes as far to both sides as the foot of its peaks."""
    return "snowy_ridge" if y > 0 and peaks.WEST + 0.5 < x < peaks.EAST - 0.3 else land_of(x, y)


def find(key, name):
    for o in lands:
        if land_key[o] == key and node_name[o] == name:
            return o
    return None


# Where each land's own ground ends, ray by ray from the board's edge out to the rim.
ends = []  # (distance, height, land)
for k in range(RAYS):
    a = 2 * math.pi * k / RAYS
    d = Vector((math.cos(a), math.sin(a), 0))
    # From just inside the board's edge outwards: inside a land the ground may have gaps (the cliff
    # falls' stacks stand in holes in theirs).
    edge = (HALF - 0.5) / max(abs(d.x), abs(d.y))
    r, last, miss = edge, None, 0.0
    while r <= RADIUS:
        g = ground(d.x * r, d.y * r)
        if g:
            last, miss = (r, g[0]), 0.0
        else:
            miss += 0.1
            if miss > 0.6:
                break
        r += 0.1
    r, top = last if last else (edge + 0.5, 0.0)
    p = d * RADIUS
    ends.append((min(r, RADIUS), min(top, 5.0), rim_land(p.x, p.y)))
# Smooth the ends a little, so one stray prop, or a ray that ends on the next land's hill, doesn't
# make a spike or a notch.
ends = [(sorted(ends[(k + j) % RAYS][0] for j in range(-3, 4))[3],
         float(np.median([e[1] for e in (ends[(k + j) % RAYS] for j in range(-3, 4)) if e[2] == ends[k][2]])), ends[k][2])
        for k in range(RAYS)]

# --- Noise. --------------------------------------------------------------------------------------
rng = random.Random(197)
_grad = {}


def _g(i):
    if i not in _grad:
        _grad[i] = random.Random(i * 7919 + 13).uniform(-1, 1)
    return _grad[i]


def noise(t, scale, seed=0):
    """Smooth 1D value noise in -1..1."""
    u = t / scale + seed * 101.7
    i = math.floor(u)
    f = u - i
    f = f * f * (3 - 2 * f)
    return _g(i) * (1 - f) + _g(i + 1) * f


def noise2(x, y, scale, seed=0):
    return (noise(x + 0.37 * y, scale, seed) + noise(y - 0.29 * x, scale, seed + 3)) * 0.5


def tint(rgb, k):
    return tuple(min(1.0, c * k) for c in linear(rgb))


# --- Each outer land filled out to the rim with its own ground and props. -----------------------
# The fill goes to assets/art/island/island_fill.glb, one node per land in that land's own space:
# meshes named "<what>__<node>" take the material of the land's node of that name, and empty nodes
# named "p__<node>__<n>" are where the game sets down a copy of that node (round_island.gd).
from mathutils import Matrix  # noqa: E402
from mathutils.kdtree import KDTree  # noqa: E402

fill_rng = random.Random(29)
STEPS = 16


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def fill_z(key, d, h, r, x, y):
    """The filled ground's height at r along a ray whose land's own ground ends at d, height h."""
    roll = FILL[key]["roll"] if key in FILL else 0.0
    rise = smoothstep((r - d) / 2.5)
    return h - 0.02 + roll * rise * (0.8 * noise2(x, y, 3.5, 5) + 0.2 * noise2(x, y, 1.3, 9) + 0.35)


class Source:
    """A land's outer ground: how its pictures lie (u, v as planes over x, y) and its colours."""

    def __init__(self, o, off):
        me, mw = o.data, o.matrix_world
        pos = [mw @ v.co - off for v in me.vertices]
        uvl = me.uv_layers.active
        if uvl:
            rows = np.array([(pos[l.vertex_index].x, pos[l.vertex_index].y, 1.0) for l in me.loops])
            us = np.array([uvl.data[i].uv for i in range(len(me.loops))])
            self.u = np.linalg.lstsq(rows, us[:, 0], rcond=None)[0]
            self.v = np.linalg.lstsq(rows, us[:, 1], rcond=None)[0]
            miss = float(np.abs(rows @ self.u - us[:, 0]).max() + np.abs(rows @ self.v - us[:, 1]).max())
        else:
            self.u = self.v = np.zeros(3)
            miss = 0.0
        cols = [Vector((1, 1, 1))] * len(pos)
        ca = me.color_attributes.active_color
        if ca is not None:
            if ca.domain == "POINT":
                cols = [Vector(ca.data[i].color[:3]) for i in range(len(pos))]
            else:
                sums, counts = [Vector() for _ in pos], [0] * len(pos)
                for i, l in enumerate(me.loops):
                    sums[l.vertex_index] += Vector(ca.data[i].color[:3])
                    counts[l.vertex_index] += 1
                cols = [sm / max(c, 1) for sm, c in zip(sums, counts)]
        self.cols = cols
        self.tree = KDTree(len(pos))
        for i, q in enumerate(pos):
            self.tree.insert(Vector((q.x, q.y, 0)), i)
        self.tree.balance()
        print("FILL", o.name, "uv fit off by", round(miss, 3), "colours", ca is not None)

    def uv(self, q):
        row = np.array((q.x, q.y, 1.0))
        return float(row @ self.u), float(row @ self.v)

    def colour(self, q):
        return tuple(self.cols[self.tree.find(Vector((q.x, q.y, 0)))[1]])


sources = {key: Source(find(key, f["ground"]), offset[key]) for key, f in FILL.items()}

# The props each land lends, with how high each stands over the ground under it.
lent = {key: [] for key in FILL}
for o in lands:
    key = land_key[o]
    if key not in FILL or o.type != "MESH" or o.parent is not None:
        continue
    kind = re.sub(r"_\d+$", "", node_name[o])
    if kind in FILL[key]["props"] or kind in FILL[key].get("under", {}).get("props", ()):
        # Some props keep their origin at the land's centre: what counts is where their mesh is.
        box = [Vector(c) for c in o.bound_box]
        mid = sum(box, Vector()) / 8
        at = o.matrix_world @ mid
        g = ground(at.x, at.y)
        low = min((o.matrix_world @ c).z for c in box)
        lent[key].append((node_name[o], o.matrix_world.copy(), low - (g[0] if g else 0.0), Vector((mid.x, mid.y, 0)), box,
                          kind in FILL[key]["props"]))

FS = RAYS // FILL_RAYS


def ray_of(x, y):
    return round(math.atan2(y, x) / (2 * math.pi) * RAYS) % RAYS


def fill_point(k, j):
    d, h, key = ends[k]
    a = 2 * math.pi * k / RAYS
    start = d - 0.1
    out = RADIUS + rim.reach(k * 360 / RAYS, key == "pirate_cove")
    r = start + (out - start) * j / STEPS
    x, y = math.cos(a) * r, math.sin(a) * r
    return Vector((x, y, fill_z(key, d, h, r, x, y) - rim.channel(k * 360 / RAYS, out - r)))


WHOLE = set()  # their ground is one picture of the whole land


def mirrored(key, q):
    """Where on the land's own ground a fill point takes its picture from: for a whole-land picture,
    the land's outer 2 m, mirrored back and forth, so its paths and pools don't repeat outside."""
    if key not in WHOLE:
        return q
    c = offset[key]
    edge = Vector((max(c.x - 5.9, min(c.x + 5.9, q.x)), max(c.y - 5.9, min(c.y + 5.9, q.y)), q.z))
    out = (q - edge).xy
    far = out.length
    if far < 1e-6:
        return q
    t = far % 4.0
    back = t if t < 2.0 else 4.0 - t
    p = edge.xy - out.normalized() * back
    return Vector((p.x, p.y, q.z))


def patchy(turf, at):
    """Turf in patches: drier here, mossier there, darker in the hollows."""
    k = 0.92 + 0.16 * noise2(at.x, at.y, 1.1, 4) + 0.12 * noise2(at.x, at.y, 3.2, 6)
    dry = max(0.0, noise2(at.x, at.y, 2.3, 8)) * 0.8
    colour = [a + (b - a) * dry for a, b in zip(turf, (turf[0] * 1.28, turf[1] * 1.12, turf[2] * 0.95))]
    return tint(colour, k)


BIG_ROCKS = {"cliff_falls": ("crags", crags.build), "snowy_ridge": ("peaks", peaks.build), "pirate_cove": ("sea_rock", crags.headland)}
fills = {key: Shape() for key in FILL}
fill_mat = material("fill-vcol")
stone_mat = material("cliff_solid")
for k in range(0, RAYS, FS):
    k1 = (k + FS) % RAYS
    key = ends[k][2]
    if key not in FILL or (key == "pirate_cove" and min(ends[k][0], ends[k1][0]) >= RADIUS - 0.15):
        continue
    off, src = offset[key], sources[key]
    a = 2 * math.pi * k / RAYS
    colour = src.colour(Vector((math.cos(a), math.sin(a), 0)) * (ends[k][0] - 0.3) - off)
    for j in range(STEPS):
        quad = [fill_point(k, j) - off, fill_point(k, j + 1) - off, fill_point(k1, j + 1) - off, fill_point(k1, j) - off]
        if FILL[key].get("turf"):
            colour = [patchy(FILL[key]["turf"], q + off) for q in quad]
        fills[key].face(quad, fill_mat, colour, [src.uv(mirrored(key, q + off) - off) for q in quad])

# The rim's height all round, where the fill ends.
rim_z = [ends[k][1] if ends[k][2] == "pirate_cove" or ends[k][2] not in FILL else fill_point(k, STEPS).z for k in range(RAYS)]

# Props and rocks on the fill, never closer than the land's gap to each other.
markers = {key: [] for key in FILL}
rocks = {key: Shape() for key in FILL}
stones = {key: [] for key in FILL}  # sculpted ones: where each stands, and rock.py's shape
# The loose rocks of each land: colour, moss, how angular, how round.
LOOSE = {
    "pirate_cove": (rgb(196, 188, 168), rgb(86, 108, 76), 0.25, 0.75),
    "rust_wastes": (rgb(178, 98, 62), rgb(196, 118, 72), 0.6, 0.6),
    "standing_stones": (rgb(134, 134, 130), rgb(86, 98, 56), 0.7, 0.55),
    "cliff_falls": (rgb(104, 114, 130), rgb(86, 106, 56), 1.0, 0.5),
    "pine_wood": (rgb(124, 125, 124), rgb(82, 98, 54), 0.8, 0.55),
    "blossom_hills": (rgb(140, 140, 130), rgb(88, 112, 54), 0.15, 0.8),
    "jungle_falls": (rgb(126, 128, 108), rgb(74, 104, 44), 0.5, 0.65),
}


def loose_rock(key, size, seed):
    r = random.Random(seed)
    colour, moss, blocks, round_ = LOOSE[key]
    return boulder((size * r.uniform(0.85, 1.25), size * r.uniform(0.75, 1.1), size * r.uniform(0.55, 0.85)), seed, colour, moss,
                   blocks, round_, detail=4 if size > 0.4 else 3, error=0.035)


def in_peaks(x, y):
    """Whether the snowy ridge's peaks run out over this spot."""
    return peaks.height(np.array([x]), np.array([y - peaks.CENTRE_Y]))[0][0] > -0.3 and x > peaks.WEST


# Stones line the channel of whatever spills over the rim, and close its head.
for spill in rim.SPILLS:
    key = spill["land"]
    if spill["kind"] != "water" or spill.get("source") == "ice":
        continue
    if "pool" in spill:  # a ring of them round the spring, open where the brook runs out
        a, r = math.radians(spill["at"]), RADIUS - spill["back"] + spill["pool"] + 0.2
        for n in range(11):
            t = a + math.radians(40 + 28 * n)
            size = fill_rng.uniform(0.18, 0.34) * (1.4 if 3 <= n <= 7 else 1)
            x, y = math.cos(a) * r + math.cos(t) * (spill["pool"] + 0.22), math.sin(a) * r + math.sin(t) * (spill["pool"] + 0.22)
            d, h, _k = ends[ray_of(x, y)]
            z = fill_z(key, d, h, math.hypot(x, y), x, y)
            stones[key].append((Vector((x, y, z - size * 0.3)) - offset[key], loose_rock(key, size, fill_rng.randint(1, 9999))))
    side = spill["wide"] * 0.5 + 0.22
    apart = 0.55 if spill["back"] < 5 else 1.3
    last = spill["back"] - 2 * spill.get("pool", 0)
    for step in range(int(last / apart) + 1):
        for s_ in (-1, 1):
            inland = min(last, 0.25 + step * apart + fill_rng.uniform(-0.15, 0.15))
            size = fill_rng.uniform(0.14, 0.34)
            off = s_ * (side + fill_rng.uniform(-0.05, 0.15))
            a = math.radians(spill["at"]) + off / RADIUS
            r = RADIUS - inland
            d, h, _k = ends[ray_of(math.cos(a) * r, math.sin(a) * r)]
            z = fill_z(key, d, h, max(r, d), math.cos(a) * r, math.sin(a) * r) - rim.channel(math.degrees(a), inland)
            if r < d:
                own = ground(math.cos(a) * r, math.sin(a) * r)
                if own is None or own[1] is None or node_name.get(own[1]) == "water":
                    continue
                z = own[0]
            stones[key].append((Vector((math.cos(a) * r, math.sin(a) * r, z - size * 0.25)) - offset[key],
                                loose_rock(key, size, fill_rng.randint(1, 9999))))
for key, f in FILL.items():
    off, placed = offset[key], []
    if f.get("own"):  # keep clear of what already stands there
        placed = [tuple(o.matrix_world.translation.xy) for o in lands
                  if land_key[o] == key and re.match(r"(back|edge|deer)_", node_name[o])]
    stood = len(placed)
    under = f.get("under", {})
    want = f.get("most", 0) if lent[key] else 0
    want += (f.get("heath_count", 90) if f.get("heath") else 10) if f.get("rocks") else 0
    gap = f.get("gap", 3.0)
    tries = 0
    while len(placed) - stood < want + under.get("most", 0) and tries < 9000:
        tries += 1
        low = under and (len(placed) - stood >= want or tries > 4000)  # what grows under the trees
        gap = under["gap"] if low else f.get("gap", 3.0)
        a = fill_rng.uniform(0, 2 * math.pi)
        r = math.sqrt(fill_rng.uniform((24.5 if f.get("own") else 17.5) ** 2, (RADIUS - (0.35 if low else 0.9)) ** 2))
        x, y = math.cos(a) * r, math.sin(a) * r
        d, h, kk = ends[ray_of(x, y)]
        sea = key == "pirate_cove" and r > 21.0
        if kk != key or (r < d + 0.9 and not sea and not f.get("own")) or (abs(x) < HALF + 0.3 and abs(y) < HALF + 0.3):
            continue
        if any((x - px) ** 2 + (y - py) ** 2 < gap * gap for px, py in placed):
            continue
        if rim.in_channel(math.degrees(a), RADIUS - r, 0.5):  # clear of whatever spills over the rim
            continue
        if key == "cliff_falls" and y > HALF and x < 20.0:  # the terraces are the villagers' way behind the stacks
            continue
        z = fill_z(key, d, h, max(r, d), x, y)
        if f.get("own") and r < d:
            here_ = ground(x, y)
            if here_ is None or in_peaks(x, y):
                continue
            z = here_[0]
        placed.append((x, y))
        if lent[key] and len(markers[key]) < f.get("most", 0) + under.get("most", 0):
            name, mw, lift, mid, box, _tall = fill_rng.choice([p for p in lent[key] if p[5] != bool(low)])
            _loc, q, sc = mw.decompose()
            grow = fill_rng.uniform(0.85, 1.25)
            turn = (Matrix.Rotation(fill_rng.uniform(0, 2 * math.pi), 4, "Z") @ q.to_matrix().to_4x4()
                    @ Matrix.Diagonal((sc.x * grow, sc.y * grow, sc.z * grow, 1)))
            turn = turn @ Matrix.Translation(-mid)
            foot = min((turn @ c).z for c in box)
            m = Matrix.Translation(Vector((x, y, z + lift - foot - 0.04)) - off) @ turn
            if max(((m @ c) + off).xy.length for c in box) > RADIUS + 0.5:  # a crown hanging far over the rim
                placed.pop()
                continue
            markers[key].append((name, m))
            continue
        c = Vector((x, y, z)) - off
        seed = fill_rng.randint(1, 9999)
        if f.get("stacks"):
            stones[key].append((c, stack(fill_rng.uniform(1.4, 4.6), fill_rng.uniform(0.7, 1.15), seed,
                                         [(104, 114, 130), (118, 126, 138), (92, 102, 118), (132, 138, 146)], rgb(86, 106, 56), error=0.055)))
        elif f.get("heath") and fill_rng.random() < 0.85:  # low mossy tussocks
            colour = fill_rng.choice(f["heath_colours"])
            blob(rocks[key], c, fill_rng.uniform(*f["heath_size"]), stone_mat, tint(colour, fill_rng.uniform(0.9, 1.1)),
                 squash=f["heath_squash"], seed=seed, rough=0.3)
        else:
            stones[key].append((c, loose_rock(key, fill_rng.uniform(0.35, 0.95), seed)))
    print("FILL", key, "props", len(markers[key]), "rocks", len(placed) - stood - len(markers[key]))

def sculpted(name, shapes):
    """One mesh of rock.py's shapes, each set down at its place."""
    p = np.concatenate([np.array(q[0]) + np.array(at) for at, q in shapes])
    first = np.cumsum([0] + [len(q[0]) for _at, q in shapes])
    f = np.concatenate([q[1] + n for (_at, q), n in zip(shapes, first)])
    normal = np.concatenate([q[2].reshape(-1, 3) for _at, q in shapes])
    colour = np.concatenate([q[3][q[1]].reshape(-1, 3) for _at, q in shapes])
    used, back = np.unique(f, return_inverse=True)
    me = bpy.data.meshes.new(name)
    me.from_pydata(p[used].tolist(), [], back.reshape(-1, 3).tolist())
    me.materials.append(stone_mat)
    colour = np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4)
    me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER").data.foreach_set(
        "color", np.concatenate([colour, np.ones((len(colour), 1))], 1).astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(back.reshape(-1, 3)), bool))
    me.normals_split_custom_set(normal.tolist())
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


fill_objects = []
for key in FILL:
    holder = bpy.data.objects.new(key, None)
    scene.collection.objects.link(holder)
    fill_objects.append(holder)
    if fills[key].faces:
        me = fills[key].mesh("fill__painted" if FILL[key].get("painted") else f"fill__{FILL[key]['ground']}")
        if FILL[key].get("painted"):  # turf in the cliffs' own shader, like the lip it runs out to
            me.materials.clear()
            me.materials.append(stone_mat)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
        bm.to_mesh(me)
        bm.free()
        for poly in me.polygons:
            poly.use_smooth = True
        ob = bpy.data.objects.new(me.name, me)
        scene.collection.objects.link(ob)
        ob.parent = holder
        fill_objects.append(ob)
    if rocks[key].faces:
        ob = bpy.data.objects.new(f"rocks__{FILL[key]['rocks']}", rocks[key].mesh(f"rocks__{FILL[key]['rocks']}"))
        scene.collection.objects.link(ob)
        ob.parent = holder
        fill_objects.append(ob)
    if key in BIG_ROCKS:  # one solid mass each
        what, shape = BIG_ROCKS[key]
        p, f, normal, uv, picture = shape()
        path = os.path.join(art, f"textures/cliff_{what}.png")
        Image.fromarray(np.uint8(np.rint(picture * 255))).save(path, optimize=True)
        used, back = np.unique(f, return_inverse=True)
        me = bpy.data.meshes.new(f"crags__{what}")
        me.from_pydata(p[used].tolist(), [], back.reshape(-1, 3).tolist())
        me.materials.append(material(f"cliff_{what}", path))
        me.uv_layers.new().data.foreach_set("uv", uv.astype(np.float32).ravel())
        me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
        me.normals_split_custom_set(normal.reshape(-1, 3).tolist())
        ob = bpy.data.objects.new(me.name, me)
        scene.collection.objects.link(ob)
        ob.parent = holder
        fill_objects.append(ob)
        print("ROCK", what, len(f))
    if stones[key]:  # they keep a material of their own (assets/art/island_post_import.gd)
        ob = sculpted("rocks__sculpted", stones[key])
        ob.parent = holder
        fill_objects.append(ob)
    for n, (name, m) in enumerate(markers[key]):
        e = bpy.data.objects.new(f"p__{name}__{n}", None)
        scene.collection.objects.link(e)
        e.parent = holder
        e.matrix_basis = m
        fill_objects.append(e)

crag = next(o for o in fill_objects if o.name.startswith("crags__crags"))


def crag_back(x, y, o, wide):
    """How far out along `o` the crag's back lies from (x, y) at each height, for water to fall down: what stands
    out furthest anywhere across the water, so that no rock cuts it in two."""
    def at(z):
        most = 0.0
        for side in (-0.5, -0.25, 0.0, 0.25, 0.5):
            start = Vector((x - o.y * side * wide, y + o.x * side * wide, z)) + o * 9 - offset["cliff_falls"]
            hit, p, _n, _i = crag.ray_cast(start, -o)
            if hit:
                most = max(most, 9 - (start - p).length)
        return most
    return at


# How each spill runs down to the rim: points and the water's width there, top first.
def run_of(spill):
    a = math.radians(spill["at"])
    o = Vector((math.cos(a), math.sin(a), 0))
    d, h, key = ends[ray_of(o.x, o.y)]
    end = RADIUS + rim.reach(spill["at"])
    run, first = [], end - spill["back"]
    for x, y, *z in spill.get("path", ()):
        here_ = ground(x, y)
        run.append((x, y, z[0] if z else (here_[0] if here_ else 0.0), rim.BED * 2))
    if spill.get("source") == "ice":  # the rim is only passed on the way down
        return [(x, y, round(z, 3), round(spill["wide"] * min(1.0, 0.3 + 0.12 * i), 3)) for i, (x, y, z, _w) in enumerate(run)]
    if spill.get("source") == "crag":
        x, y, z = spill["top"]
        back = crag_back(x, y, o, spill["wide"])
        run.append((x, y, z, 0.5))
        # Level over the edge of the crag's top, then falling, to land on the rim's ground.
        far = {}
        rock = lambda low: far.setdefault(round(low, 1), back(round(low, 1)) + 0.07)
        ground_at = lambda f: fill_z(key, d, h, math.hypot(x, y) + f, x + o.x * f, y + o.y * f) - rim.channel(
            spill["at"], end - math.hypot(x, y) - f)
        over = back(z - 0.25) + 0.05
        way = falling.fall(over, z - 0.03, 0.45, lambda low: rock(low) if low < z - 0.3 else 0.0, ground_at)
        for f, low in way:
            run.append((x + o.x * f, y + o.y * f, low, min(spill["wide"], 0.5 + 0.1 * (z - low))))
        first = math.hypot(run[-1][0], run[-1][1]) + 0.12
        if first > end - 0.05:  # it clears the rim, and falls on
            return [tuple(round(v, 3) for v in p) for p in run]
    elif spill.get("source") not in ("land", "pool"):
        first = max(first, d)
    count = max(2 if spill.get("source") == "crag" else 8, round((end - first) / 0.45))
    for i in range(count + 1):
        r = first + (end - first) * i / count
        x, y = o.x * r, o.y * r
        inner = ground(x, y) if r < d - 0.05 else None
        z = inner[0] if inner else fill_z(key, d, h, r, x, y) - rim.channel(spill["at"], end - r)
        wide = spill["wide"] * (0.8 + 0.2 * i / count)
        if "pool" in spill:  # round where it wells up
            across = spill["pool"] ** 2 - (spill["back"] - spill["pool"] - 0.2 - (end - r)) ** 2
            # all level, the brook's height where it leaves
            wide = max(wide if end - r < last_of(spill) else 0.1, 2 * math.sqrt(max(across, 0.0)))
        run.append((x, y, z, wide))
    return [tuple(round(v, 3) for v in p) for p in run]


def last_of(spill):
    return spill["back"] - 2 * spill["pool"]


runs = [run_of(spill) for spill in rim.SPILLS]

for o in lands:
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)  # the lands' meshes and pictures
os.makedirs(os.path.join(repo, "assets/art/island"), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
for o in fill_objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/island/island_fill.glb"), export_format="GLB",
                          use_selection=True, export_yup=True, export_apply=True, export_animations=False,
                          export_cameras=False, export_lights=False)
fill_tris = sum(len(o.data.polygons) for o in fill_objects if o.type == "MESH")
print("FILL faces", fill_tris)
for o in fill_objects:
    bpy.data.objects.remove(o, do_unlink=True)

# What island_cliffs.py needs: the ground's height and land all round the rim, and the runs.
json.dump({"runs": runs, "height": [round(z, 4) for z in rim_z], "land": [e[2] for e in ends]},
          open(os.path.join(art, "models/rim.json"), "w"))
print("WROTE rim.json")
