"""Build the island under the board (issue #197; decision, 16 Dec: concept C, edge-lands_s103).

    Blender -b -P art/island/scripts/island_edges.py

Reads every land's .glb from assets/art, so run it after a land changes its outer ground. Writes
models/island.blend, assets/art/island/island.glb, island_fill.glb and previews in renders/.

Each land carries its own edge down the island's side, and they all join below into one great
tapering rock that ends in a point over the cloud sea:

- pine wood: grey granite under a band of dark earth, pine roots hanging out of it;
- snowy ridge: blue ice under a snow cornice, icicles hanging from it;
- cliff falls: dark slate in jutting layers;
- rust wastes: red sandstone in bands of rust, ochre and cream;
- pirate cove: pale sea-worn limestone under the sea's edge (the sea pours over it, in the cove's
  own art);
- blossom hills: mossy dry stone with pink blossom trailing down;
- jungle falls: mossy stone with lianas;
- standing stones: grey stone.

The island is round (decision, 16 Dec: concept R2, round-island_s102): every land is trimmed to a
circle RADIUS from the board's centre, as game/world/round_island.gd does in the game, and each outer
land is filled out to it with its own ground and props in assets/art/island/island_fill.glb. Rays
cast down onto the trimmed lands find where each land's own ground ends; the fill runs from there to
the rim, and every edge band starts just under the rim. Below, one cone of rock narrows to a point
just above the cloud sea. The island's origin is the board's centre at height 0, axes as in
docs/import-format.md (Blender +Y is north).
"""
import math, os, random, re, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Vector

here = Path(__file__).resolve()
art = str(here.parents[1])
repo = str(here.parents[3])
sys.path.insert(0, str(here.parents[2] / "lands/snowy_ridge/scripts"))
from kit import Shape, blob, linear, material, tube  # noqa: E402

LANDS = ["pine_wood", "snowy_ridge", "cliff_falls", "rust_wastes", "village_green", "pirate_cove",
         "blossom_hills", "jungle_falls", "standing_stones"]
HALF = 18.0
RADIUS = 29.0  # the island's rim; game/world/round_island.gd trims the lands to the same circle
BIG = 4.0  # a land's part at least this wide is squeezed in to the rim; a smaller one past it goes
RAYS = 720
FILL_RAYS = 360
TIP = -21.0  # the point of the rock, just over the cloud sea

# Each land's edge: depth of its band (m), base colours from the top down, and its details.
STYLE = {
    "pine_wood": dict(tex="pine", depth=5.0, bands=[(62, 48, 36), (112, 110, 104), (96, 95, 92), (120, 117, 110)], lip=(78, 104, 52),
                      extra="roots"),
    "snowy_ridge": dict(tex="snow", depth=4.2, bands=[(236, 242, 248), (176, 214, 236), (142, 190, 222), (120, 168, 206)],
                        lip=(240, 244, 250), extra="icicles"),
    "cliff_falls": dict(tex="slate", depth=7.0, bands=[(84, 90, 100), (64, 70, 82), (92, 98, 108), (70, 76, 88)], lip=(96, 128, 70),
                        extra="ledges"),
    "rust_wastes": dict(tex="sandstone", depth=6.0, bands=[(214, 150, 96), (184, 96, 60), (230, 186, 130), (160, 74, 48), (200, 120, 72)],
                        lip=(222, 168, 110), extra="strata"),
    "pirate_cove": dict(tex="limestone", depth=5.0, bands=[(226, 214, 186), (198, 192, 176), (170, 170, 162), (120, 128, 128)],
                        lip=(232, 214, 168), extra="wet"),
    "blossom_hills": dict(tex="blossom", depth=4.5, bands=[(86, 120, 64), (128, 124, 112), (110, 108, 100), (132, 128, 118)],
                          lip=(104, 150, 76), extra="blossom"),
    "jungle_falls": dict(tex="blossom", depth=5.5, bands=[(70, 104, 56), (110, 112, 96), (96, 100, 86), (120, 120, 104)],
                         lip=(70, 120, 56), extra="vines"),
    "standing_stones": dict(tex="slate", depth=5.0, bands=[(120, 118, 112), (98, 98, 96), (130, 128, 120), (104, 104, 100)],
                            lip=(118, 104, 128), extra="wet"),
    "village_green": dict(tex="underside", depth=4.5, bands=[(96, 80, 60), (128, 122, 110)], lip=(110, 156, 72), extra=None),
}
CORE = [(150, 128, 106), (124, 104, 88), (138, 120, 104), (110, 94, 82), (128, 112, 98)]

# What fills each land out to the rim: its own outer ground (by name in its .glb, for the game to
# lend its material), how much that ground rolls, and which of its own props stand on it (names up
# to a trailing _number) and how far apart. Generated rocks lend the material of `rocks`.
FILL = {
    "pine_wood": dict(ground="beyond_ground", roll=0.25, props=["tree", "young", "edge", "bush", "fern", "log", "stump"], gap=1.5,
                      most=48),
    "snowy_ridge": dict(ground="north_snow", roll=0.45, props=["tree", "back", "belt_w", "rock"], gap=2.0, most=36),
    "cliff_falls": dict(ground="beyond_east", roll=0.3, props=[], rocks="east_edge", stacks=True),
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
                            rocks="boulders", heath=True, turf=(84, 98, 60), heath_count=60,
                            heath_colours=[(84, 98, 54), (92, 104, 58), (76, 90, 52), (104, 112, 66)], heath_squash=0.32, heath_size=(0.22, 0.42),
                            boulder=(118, 120, 116)),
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
    """game/world/round_island.gd does the same: a big part is squeezed in to the rim, a small one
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
            inv = mw.inverted()
            for v in o.data.vertices:
                w = mw @ v.co
                r = math.hypot(w.x, w.y)
                if r > RADIUS:
                    w.x, w.y = w.x * RADIUS / r, w.y * RADIUS / r
                    v.co = inv @ w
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
    ends.append((min(r, RADIUS), min(top, 5.0), land_of(p.x, p.y)))
# Smooth the ends a little, so one stray prop doesn't make a spike or a notch.
ends = [(sorted(ends[(k + j) % RAYS][0] for j in range(-3, 4))[3], ends[k][1], ends[k][2]) for k in range(RAYS)]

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
import numpy as np  # noqa: E402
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
    if re.sub(r"_\d+$", "", node_name[o]) in FILL[key]["props"]:
        # Some props keep their origin at the land's centre: what counts is where their mesh is.
        box = [Vector(c) for c in o.bound_box]
        mid = sum(box, Vector()) / 8
        at = o.matrix_world @ mid
        g = ground(at.x, at.y)
        low = min((o.matrix_world @ c).z for c in box)
        lent[key].append((node_name[o], o.matrix_world.copy(), low - (g[0] if g else 0.0), Vector((mid.x, mid.y, 0)), box))

FS = RAYS // FILL_RAYS


def ray_of(x, y):
    return round(math.atan2(y, x) / (2 * math.pi) * RAYS) % RAYS


def fill_point(k, j):
    d, h, key = ends[k]
    a = 2 * math.pi * k / RAYS
    start = d - 0.1
    r = start + (RADIUS + 0.05 - start) * j / STEPS
    x, y = math.cos(a) * r, math.sin(a) * r
    return Vector((x, y, fill_z(key, d, h, r, x, y)))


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


fills = {key: Shape() for key in FILL}
fill_mat = material("fill-vcol")
for k in range(0, RAYS, FS):
    k1 = (k + FS) % RAYS
    key = ends[k][2]
    if key not in FILL or min(ends[k][0], ends[k1][0]) >= RADIUS - 0.15:
        continue
    off, src = offset[key], sources[key]
    a = 2 * math.pi * k / RAYS
    colour = src.colour(Vector((math.cos(a), math.sin(a), 0)) * (ends[k][0] - 0.3) - off)
    if FILL[key].get("turf"):  # the heath's sunlit turf, a little patchy
        colour = tint(FILL[key]["turf"], 0.9 + 0.2 * (noise(k, 9.0, 4) * 0.5 + 0.5))
    for j in range(STEPS):
        quad = [fill_point(k, j) - off, fill_point(k, j + 1) - off, fill_point(k1, j + 1) - off, fill_point(k1, j) - off]
        fills[key].face(quad, fill_mat, colour, [src.uv(mirrored(key, q + off) - off) for q in quad])

# The rim's height all round: the land's own ground where it reaches the rim, else the fill's.
rim_z = []
for k in range(RAYS):
    d, h, key = ends[k]
    a = 2 * math.pi * k / RAYS
    rim_z.append(h if d >= RADIUS - 0.15 else fill_z(key, d, h, RADIUS, math.cos(a) * RADIUS, math.sin(a) * RADIUS))

# Props and rocks on the fill, never closer than the land's gap to each other.
markers = {key: [] for key in FILL}
rocks = {key: Shape() for key in FILL}
for key, f in FILL.items():
    off, placed = offset[key], []
    want = f.get("most", 0) if lent[key] else 0
    want += (f.get("heath_count", 90) if f.get("heath") else 10) if f.get("rocks") else 0
    gap = f.get("gap", 3.0)
    tries = 0
    while len(placed) < want and tries < 6000:
        tries += 1
        a = fill_rng.uniform(0, 2 * math.pi)
        r = math.sqrt(fill_rng.uniform(17.5 ** 2, (RADIUS - 0.9) ** 2))
        x, y = math.cos(a) * r, math.sin(a) * r
        d, h, kk = ends[ray_of(x, y)]
        sea = key == "pirate_cove" and r > 21.0
        if kk != key or (r < d + 0.9 and not sea) or (abs(x) < HALF + 0.3 and abs(y) < HALF + 0.3):
            continue
        if any((x - px) ** 2 + (y - py) ** 2 < gap * gap for px, py in placed):
            continue
        placed.append((x, y))
        z = fill_z(key, d, h, max(r, d), x, y)
        if lent[key] and len(markers[key]) < f.get("most", 0):
            name, mw, lift, mid, box = fill_rng.choice(lent[key])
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
        if f.get("stacks"):  # slate stacks, mossy on top
            tall = fill_rng.uniform(1.5, 5.5)
            tube(rocks[key], c - Vector((0, 0, 0.3)), c + Vector((0, 0, tall)), fill_rng.uniform(0.7, 1.4), 0.6, 6, fill_mat,
                 tint(fill_rng.choice([(84, 90, 100), (70, 76, 88), (96, 102, 112)]), 1.0))
            tube(rocks[key], c + Vector((0, 0, tall - 0.05)), c + Vector((0, 0, tall + 0.18)), 0.75, 0.5, 6, fill_mat,
                 tint((96, 128, 70), 1.0))
        elif f.get("heath") and fill_rng.random() < 0.85:  # heather and gorse clumps
            colour = fill_rng.choice(f.get("heath_colours", [(126, 76, 146), (148, 92, 160), (110, 66, 128), (214, 178, 60),
                                                             (96, 112, 58)]))
            blob(rocks[key], c + Vector((0, 0, 0.1)), fill_rng.uniform(*f.get("heath_size", (0.35, 0.7))), fill_mat, tint(colour, fill_rng.uniform(0.9, 1.1)),
                 squash=f.get("heath_squash", 0.55), seed=fill_rng.randint(1, 999), rough=0.3)
        else:
            colour = f.get("boulder") or {"pirate_cove": (168, 162, 148), "rust_wastes": (196, 118, 74)}[key]
            blob(rocks[key], c, fill_rng.uniform(0.4, 1.1), fill_mat, tint(colour, fill_rng.uniform(0.85, 1.1)),
                 seed=fill_rng.randint(1, 999))
    print("FILL", key, "props", len(markers[key]), "rocks", len(placed) - len(markers[key]))

fill_objects = []
for key in FILL:
    holder = bpy.data.objects.new(key, None)
    scene.collection.objects.link(holder)
    fill_objects.append(holder)
    if fills[key].faces:
        me = fills[key].mesh(f"fill__{FILL[key]['ground']}")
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
    for n, (name, m) in enumerate(markers[key]):
        e = bpy.data.objects.new(f"p__{name}__{n}", None)
        scene.collection.objects.link(e)
        e.parent = holder
        e.matrix_basis = m
        fill_objects.append(e)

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

# The rim, ray by ray, for the edges below.
smooth = [Vector((math.cos(2 * math.pi * k / RAYS), math.sin(2 * math.pi * k / RAYS), 0)) * RADIUS for k in range(RAYS)]
outline = [(smooth[k], rim_z[k], ends[k][2]) for k in range(RAYS)]
tops = [min(min(rim_z[(k + j) % RAYS] for j in range(-1, 2)), 5.0) for k in range(RAYS)]


# One painted strip of cliff per land (island_textures.py), seen straight on from its rim at the top
# to the foot of its edge; it spans ASPECT times its height along the edge and repeats round it.
TEX = {n: material(f"edge_{n}", os.path.join(art, f"textures/edge_{n}.png"))
       for n in ("pine", "snow", "slate", "sandstone", "limestone", "blossom", "underside")}
ASPECT = 1024 / 384
CORE_TALL = 6.0  # metres of the shared rock one picture covers
rock_mat = TEX["underside"]
s = Shape()

# Distance along the outline, for noise that follows the edge.
along = [0.0]
for k in range(1, RAYS + 1):
    along.append(along[-1] + (smooth[k % RAYS] - smooth[k - 1]).length)


# --- The shared rock: rings from just under the edges down to the point. ------------------------
STEP = 4  # every 4th ray: the rock is coarse and faceted
cols = list(range(0, RAYS, STEP))
rings = [(z if z > -1 else z * (-TIP) / 28.0, pull) for z, pull in
         [(-0.6, 0.0), (-3.0, 0.15), (-6.5, 0.45), (-10.0, 0.9), (-13.5, 1.8), (-17.0, 3.4), (-20.5, 5.6), (-24.0, 8.2),
          (-26.8, 10.5)]]
# The point is not the centre: it leans a little south-west, like a hanging crag.
tip = Vector((-2.5, -3.0, TIP))
round_r = sum(p.length for p in smooth) / RAYS * 0.72
grid = []
for ri, (z, pull) in enumerate(rings):
    row = []
    share = ri / (len(rings) - 1)
    for c in cols:
        p = smooth[c]
        d = p.normalized()
        # The upper rings keep the edge's outline; lower down they round off and shrink.
        # One cone from just inside the rim down to the point (decision, 16 Dec), a little bellied.
        r = max(0.6, (p.length - 0.6) * (1 - share) ** 0.85)
        r += noise(along[c], 3.0, ri) * (0.5 + share * 1.6) - 0.35
        centre = tip.xy * share ** 2
        q = Vector((centre.x + d.x * r, centre.y + d.y * r, z + noise(along[c], 5.0, ri + 40) * (0.4 + share * 1.8)))
        row.append(q)
    grid.append(row)
n = len(cols)
for ri in range(len(grid) - 1):
    for ci in range(n):
        a, b = grid[ri][ci], grid[ri][(ci + 1) % n]
        c, d = grid[ri + 1][(ci + 1) % n], grid[ri + 1][ci]
        ua = along[cols[ci]] / (CORE_TALL * ASPECT)
        ub = along[cols[ci] + STEP] / (CORE_TALL * ASPECT)
        uv = lambda u, q: (u, 1 + q.z / CORE_TALL)
        s.face([a, d, c, b], rock_mat, (1, 1, 1), [uv(ua, a), uv(ua, d), uv(ub, c), uv(ub, b)])
last = grid[-1]
for ci in range(n):
    u0, u1 = along[cols[ci]] / (CORE_TALL * ASPECT), along[cols[ci] + STEP] / (CORE_TALL * ASPECT)
    s.face([last[ci], tip, last[(ci + 1) % n]], rock_mat, (1, 1, 1),
           [(u0, 1 + last[ci].z / CORE_TALL), ((u0 + u1) / 2, 1 + TIP / CORE_TALL), (u1, 1 + last[ci].z / CORE_TALL)])
# A lid just under the edges, so nothing shows through from above where an edge band is missing.
lid = Vector((0, 0, -0.62))
for ci in range(n):
    s.face([grid[0][(ci + 1) % n], lid, grid[0][ci]], rock_mat, (1, 1, 1), [(0.5, 0.5)] * 3)

# A few hanging spires round the point.
for k in range(9):
    a = rng.uniform(0, 2 * math.pi)
    r = rng.uniform(4.0, 11.0)
    top_z = rng.uniform(-11.0, -7.5)
    base = Vector((math.cos(a) * r, math.sin(a) * r, top_z))
    length = rng.uniform(3.0, 6.5)
    tube(s, base, base + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), -length)), rng.uniform(1.0, 2.0), 0.05, 5,
         rock_mat, tint(CORE[k % len(CORE)], 0.85))


# --- Each land's edge band: courses of rock blocks hanging under its rim. ----------------------
details = Shape()
detail_mat = material("edge_details-vcol")
SUN = Vector((-0.4, -0.7, 0.6)).normalized()


def shade(colour, normal, k=1.0):
    return tint(colour, (1.12 + 0.25 * max(0.0, normal.dot(SUN))) * k)


def course_box(k0, k1, z_top, z_bot, out_top, out_bot, colour, inset=0.4, z_top1=None, mat=None, rim=0.0, tall=5.0):
    """One block of one course: from just inside the outline out to its own face, between rays k0
    and k1. The face leans from out_top at its top to out_bot at its foot."""
    p0, p1 = smooth[k0 % RAYS], smooth[k1 % RAYS]
    d0, d1 = p0.normalized(), p1.normalized()
    def at(p, d, out, z):
        return Vector((p.x + d.x * out, p.y + d.y * out, z))
    z_top1 = z_top if z_top1 is None else z_top1
    ft0, ft1 = at(p0, d0, out_top, z_top), at(p1, d1, out_top, z_top1)
    fb0, fb1 = at(p0, d0, out_bot, z_bot), at(p1, d1, out_bot, z_bot)
    bt0, bt1 = at(p0, d0, -inset, z_top), at(p1, d1, -inset, z_top1)
    bb0, bb1 = at(p0, d0, -inset, z_bot), at(p1, d1, -inset, z_bot)
    # The land's strip: u along the edge, v from its rim (1) down `tall` metres (0).
    wide = tall * ASPECT
    u0, u1 = along[k0] / wide, along[k1] / wide
    v = lambda q: max(0.01, min(0.95, 0.95 - (rim - q.z) / tall))
    side = 0.3 / wide
    s.face([ft0, fb0, fb1, ft1], mat, (1, 1, 1), [(u0, v(ft0)), (u0, v(fb0)), (u1, v(fb1)), (u1, v(ft1))])
    s.face([bb0, bb1, fb1, fb0], mat, (1, 1, 1), [(u0, v(fb0)), (u1, v(fb0)), (u1, v(fb1) + 0.03), (u0, v(fb0) + 0.03)])
    s.face([bt0, ft0, ft1, bt1], mat, (1, 1, 1), [(u0, 0.95), (u0, 0.93), (u1, 0.93), (u1, 0.95)])
    s.face([bt0, bb0, fb0, ft0], mat, (1, 1, 1), [(u0 - side, v(bt0)), (u0 - side, v(bb0)), (u0, v(fb0)), (u0, v(ft0))])
    s.face([bt1, ft1, fb1, bb1], mat, (1, 1, 1), [(u1 + side, v(bt1)), (u1, v(ft1)), (u1, v(fb1)), (u1 + side, v(bb1))])
    return fb0.lerp(fb1, 0.5), d0.lerp(d1, 0.5).normalized()


def strata(st, z, t):
    """A land's colour at depth z: level bands that run along the edge, so layers line up."""
    bands = st["bands"]
    i = int((-z) / 0.9 + 0.6 * noise(t, 6.0, 21) + 0.5)
    return bands[min(len(bands) - 1, i) if st["extra"] != "strata" else i % len(bands)]


k = 0
while k < RAYS:
    key = outline[k][2]
    st = STYLE[key]
    width = 4 if key != "snowy_ridge" else 6
    k1 = min(k + width, RAYS)
    t = along[k]
    top = min(tops[k % RAYS], tops[k1 % RAYS])
    depth = st["depth"] * (0.7 + 0.45 * (noise(t, 3.0, 11) * 0.5 + 0.5)) * rng.uniform(0.85, 1.15)
    reach = 0.25 + 0.2 * noise(t, 2.5, 7) + rng.uniform(0.0, 0.2)  # the rim's overhang here
    if key == "pirate_cove":  # tucked in under the sea's edge, so its falls hang clear
        reach = -0.35 + rng.uniform(-0.1, 0.1)
    z = top - 0.03
    course = 0
    while z > top - depth:
        thin = key == "cliff_falls"
        h = rng.uniform(0.35, 0.7) if thin else rng.uniform(0.6, 1.5)
        if key == "pine_wood" and course == 0:
            h = rng.uniform(0.6, 0.9)
        z_bot = max(z - h, top - depth)
        share = (top - z) / depth
        out_top = reach * (1 - share * 1.1) + (0.3 if thin and course % 2 else 0.0) + rng.uniform(-0.12, 0.12)
        out_bot = out_top - rng.uniform(0.05, 0.3)
        colour = st["lip"] if course == 0 and key in ("blossom_hills",) else strata(st, (z + z_bot) / 2 - top, t)
        if course == 0:  # the top course follows the land's ground along the rim
            foot, out = course_box(k, k1, tops[k % RAYS] - 0.03, z_bot, out_top, out_bot, colour,
                                   z_top1=tops[k1 % RAYS] - 0.03, mat=TEX[st["tex"]], rim=top, tall=st["depth"])
        else:
            foot, out = course_box(k, k1, z, z_bot, out_top, out_bot, colour, mat=TEX[st["tex"]], rim=top,
                                   tall=st["depth"])
        extra = st["extra"]
        if extra == "icicles" and rng.random() < 0.6:
            for j in range(rng.randint(1, 3)):
                f = foot + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0)) - out * 0.05
                tube(details, f, f + Vector((0, 0, -rng.uniform(0.4, 1.4))), rng.uniform(0.08, 0.18), 0.0, 5, detail_mat,
                     tint((214, 236, 248), 1.0))
        z = z_bot
        course += 1
    # Details hanging over the rim.
    p = smooth[k % RAYS]
    out = p.normalized()
    rim = Vector((p.x + out.x * reach, p.y + out.y * reach, top - 0.1))
    extra = st["extra"]
    if extra == "roots" and rng.random() < 0.5:
        bend = rim + out * 0.25 + Vector((0, 0, -0.5))
        tube(details, rim, bend, 0.09, 0.06, 4, detail_mat, tint((74, 54, 40), 1.0))
        tube(details, bend, bend + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), -rng.uniform(1.0, 3.0))), 0.06,
             0.01, 4, detail_mat, tint((74, 54, 40), 1.0))
    elif extra == "blossom" and rng.random() < 0.6:
        tip_pt = rim + out * 0.15 + Vector((0, 0, -rng.uniform(0.8, 2.6)))
        tube(details, rim, tip_pt, 0.14, 0.05, 4, detail_mat, tint((92, 132, 66), 1.0))
        for j in range(4):
            f = rim.lerp(tip_pt, rng.uniform(0.2, 1.0)) + out * 0.1
            tube(details, f, f + Vector((0, 0, -0.2)), 0.15, 0.06, 5, detail_mat,
                 tint(rng.choice([(240, 170, 196), (250, 206, 220), (226, 140, 176)]), 1.0))
    elif extra == "vines" and rng.random() < 0.55:  # lianas with leaves
        tip_pt = rim + out * 0.2 + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), -rng.uniform(1.2, 3.5)))
        tube(details, rim, tip_pt, 0.07, 0.04, 4, detail_mat, tint((70, 92, 44), 1.0))
        for j in range(3):
            f = rim.lerp(tip_pt, rng.uniform(0.2, 1.0)) + out * 0.08
            tube(details, f, f + Vector((0, 0, -0.25)), 0.18, 0.05, 5, detail_mat, tint((60, 120, 50), rng.uniform(0.9, 1.1)))
    elif extra == "wet" and rng.random() < 0.5:
        f = rim + out * 0.05 + Vector((0, 0, -rng.uniform(0.2, 1.0)))
        tube(details, f, f + Vector((0, 0, -rng.uniform(0.3, 1.0))), 0.12, 0.03, 4, detail_mat, tint((52, 84, 66), 1.0))
    elif extra == "ledges" and rng.random() < 0.35:  # moss tufts on the slate
        f = rim + Vector((0, 0, -rng.uniform(0.5, 3.0)))
        tube(details, f, f + out * 0.2 + Vector((0, 0, 0.25)), 0.22, 0.08, 5, detail_mat, tint((104, 132, 72), 1.0))
    k = k1

# Snow cornice over the ridge and moss over the blossom hills' rim: lumps along the lip.
for k in range(0, RAYS, 3):
    key = outline[k][2]
    if key not in ("snowy_ridge", "blossom_hills", "pine_wood", "jungle_falls"):
        continue
    out = smooth[k].normalized()
    p = smooth[k] + out * 0.3
    colour = {"snowy_ridge": (244, 248, 252), "blossom_hills": (98, 142, 70), "pine_wood": (72, 102, 50),
              "jungle_falls": (64, 112, 50)}[key]
    tube(details, Vector((p.x, p.y, tops[k] - 0.05)), Vector((p.x + out.x * 0.15, p.y + out.y * 0.15, tops[k] - 0.5)),
         0.35, 0.15, 5, detail_mat, tint(colour, rng.uniform(0.92, 1.04)))


def place(name, shape):
    me = shape.mesh(name)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


place("island", s)
place("edge_details", details)

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS island", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/island")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/island.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/island/island.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# A preview from the front, a little above, as the title view sees the island.
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.75, 0.84, 0.92, 1)
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(200))
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
cam.lens = 28
aim = bpy.data.objects.new("aim", None)
scene.collection.objects.link(aim)
track = camera.constraints.new("TRACK_TO")
track.target, track.track_axis, track.up_axis = aim, "TRACK_NEGATIVE_Z", "UP_Y"
scene.render.resolution_x, scene.render.resolution_y = 1344, 768
for name, loc in (("front", (8, -70, 8)), ("corner", (-55, -55, 14))):
    camera.location, aim.location = loc, (0, 0, -9)
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/island_{name}.jpg")
    bpy.ops.render.render(write_still=True)
