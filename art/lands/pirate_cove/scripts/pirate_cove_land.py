"""Build the pirate cove land to docs/import-format.md.

    Blender -b -P art/lands/pirate_cove/scripts/pirate_cove_land.py

Needs the textures from pirate_cove_textures.py. Writes models/pirate_cove.blend,
assets/art/pirate_cove/pirate_cove.glb and previews in renders/.

A sheltered bay of clear turquoise water. The nine fields are rafts of lashed weathered planks
on barrels, each its own object `raft_N` with its field's empty as a child, so the game can
ride them on the swell. Decisions (15 Dec): the rafts need not line up, so each is a slightly
different size and turned a little on the water, with open water between them; plank
walkways join neighbours, and plank bridges run out to the neighbouring lands (west to the
village green over its canal, north to the cliff falls, south to the jungle falls). The green's
river comes in at the north-west corner and the cliff falls' stream pours in at the north-east
corner. East is the board's edge: the bay opens to the ocean, with a pier and ships moored at
it, a slate headland at the north-east with its own waterfall into the sea, and a sandbar at
the south-east with the beached ship (the raft folk's home) and the lookout post.
Deck tops are at height 0, so the marks sit on them; the water is at -0.03, just above the top
of the rock island the board floats on.
"""
import math, os, random, sys
from pathlib import Path
import bpy, bmesh
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/pirate_cove")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(86)

GROUND = material("ground", os.path.join(tex, "sand.png"))
WOOD = material("wood", os.path.join(tex, "wood.png"))
WOOD_PALE = material("wood_b", os.path.join(tex, "wood_b.png"))
HULL = material("wood_c", os.path.join(tex, "wood_c.png"))
ROPE = material("cord", os.path.join(tex, "rope.png"))
FALL = material("fall", os.path.join(repo, "art/lands/cliff_falls/textures/fall.png"))
WATER = material("water-vcol")
RIVER = material("river-vcol")  # the river from the green: still water, as in the green
PLAIN = material("plain-vcol")
FROND = material("fern-vcol")  # the game sways these in the wind
SURF_MAT = material("surf")    # waves washing up the beaches, run by surf.gdshader
FOAM_MAT = material("foam")    # rings of ripples round the rafts, run by ripple.gdshader

WHITE = (1, 1, 1)
SEA_SHALLOW, SEA, SEA_DEEP = linear((110, 212, 200)), linear((52, 172, 178)), linear((36, 128, 150))
SAND, SAND_WET = linear((226, 208, 168)), linear((190, 168, 128))
SLATE, SLATE_DARK, SLATE_WET = linear((158, 162, 164)), linear((124, 128, 132)), linear((96, 102, 108))
BARK, BARK_DARK = linear((132, 104, 74)), linear((98, 76, 54))
GREENS = [linear((64, 120, 52)), linear((86, 140, 60)), linear((52, 104, 48))]
IRON = linear((62, 58, 54))
CLOTH, CLOTH_OLD = linear((222, 212, 186)), linear((196, 184, 156))
FLAG = linear((168, 70, 52))
FOAM = linear((236, 244, 244))
CRATE = linear((150, 116, 78))

WATER_Z = 0.06           # its troughs (less SWELL) stay above the floating island's top (-0.05)
SEA_EDGE = 18.0          # how far east the sea reaches from the land's centre before it pours off (12 m past the board)
SEA_Y0, SEA_Y1 = -7.6, 6.0  # its south and north sides past the board
DECK = 0.0               # deck tops, on each raft: the marks sit here
RAFT_Z = 0.16            # each raft's deck above the land's origin, riding the water
SWELL = 0.08             # how high the rafts and the bay rise on the swell (field_swell)
STANDARD = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]  # the import format's grid
# Decision (15 Dec): round rafts, the grid a little smaller and set a little north-east so wide
# sand runs along the west and south, the bay itself roughly round. Each field's empty sits on
# its raft (docs/import-format.md, Pirate cove rafts), so the mark rides the raft on the swell.
GRID_C = (0.6, 0.6)
EDGE, CORNER = 3.1, 2.95       # from the middle raft to the side rafts and (per axis) the corner rafts
RAFT_R = 1.22                  # each raft's radius, give or take a little
CENTRES = []
for _i, (_x, _y) in enumerate(STANDARD):
    _dx, _dy = (_x > 0) - (_x < 0), (_y > 0) - (_y < 0)
    _k = CORNER if _dx and _dy else EDGE
    _r = random.Random(900 + _i)
    CENTRES.append((round(GRID_C[0] + _dx * _k + _r.uniform(-0.06, 0.06), 3),
                    round(GRID_C[1] + _dy * _k + _r.uniform(-0.06, 0.06), 3)))
BAY_A, BAY_N = 5.3, 3.0        # the bay: a rounded square (superellipse) round the rafts, open east


def place(name, mesh, at=(0, 0, 0), parent=None):
    o = bpy.data.objects.new(name, mesh)
    o.location = at
    o.parent = parent
    scene.collection.objects.link(o)
    return o


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def height(x, y):
    """Sand and sea floor. Inside the land a narrow beach runs along the west, north and south
    edges (0 at the edge itself, to meet the neighbours), dropping into the bay; the floor
    deepens east into the ocean. Past the east edge: a sandbar at the south-east."""
    if x <= 6.0:
        d = min(x + 6, 6 - y, y + 6)                      # to the west, north and south edges
        sand = 0.26 * smoothstep(0.0, 0.9, d) + 0.05 * math.sin(1.3 * x + 0.7 * y) * smoothstep(0.3, 1.2, d)
        u, v = abs(x - GRID_C[0]) / BAY_A, abs(y - GRID_C[1]) / BAY_A
        if x > GRID_C[0]:  # open to the east: the bay runs out to the ocean
            u = 0.0
        rim = (u ** BAY_N + v ** BAY_N) ** (1 / BAY_N)   # 1 on the bay's rim
        inside = (1 - rim) * BAY_A                         # metres in from the rim
        h = sand + (-0.85 - sand) * smoothstep(-0.25, 0.8, inside)
        if x > 4.5:  # open to the ocean: the floor keeps falling toward the mouth
            h -= 0.4 * smoothstep(4.5, 6.0, x) * smoothstep(-0.25, 0.8, inside)
        if x < -4.2 and 5.2 < y < 5.98:  # the green's river mouth, at the north-west corner
            h = min(h, -0.5)
        if x < -2.0 and 5.2 < y < 5.98:  # and on to the bay
            h = min(h, -0.4)
    else:
        h = -1.0 - 0.12 * (x - 6)
    # the sandbar at the south-east, from the corner out into the ocean
    t = (x - 6.0) / 6.5
    if -0.2 < t < 1.1 and x > 5.0:
        cy = -5.2 + 0.6 * t
        bar = 0.28 * math.exp(-((y - cy) / (1.0 - 0.35 * t)) ** 2) * (1 - smoothstep(0.85, 1.1, t))
        h = max(h, -0.6 + 0.9 * bar / 0.28) if bar > 0.03 else h
    return h


def grid_mesh(name, x0, x1, y0, y1, step, keep, vert, mat, colour_of=None, uv_of=None):
    """A grid of quads; `keep(x, y)` picks the cells, `vert(x, y)` places each corner."""
    bm = bmesh.new()
    nx, ny = round((x1 - x0) / step), round((y1 - y0) / step)
    verts = {}

    def v(i, j):
        if (i, j) not in verts:
            x, y = x0 + i * step, y0 + j * step
            verts[i, j] = bm.verts.new(vert(x, y))
        return verts[i, j]

    uv = bm.loops.layers.uv.new()
    col = bm.loops.layers.color.new("Col")
    for i in range(nx):
        for j in range(ny):
            if not keep(x0 + (i + 0.5) * step, y0 + (j + 0.5) * step):
                continue
            f = bm.faces.new((v(i, j), v(i + 1, j), v(i + 1, j + 1), v(i, j + 1)))
            f.smooth = True
            for loop in f.loops:
                p = loop.vert.co
                if uv_of:
                    loop[uv].uv = uv_of(p)
                c = colour_of(p.x, p.y) if colour_of else WHITE
                loop[col] = (*c, 1)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


# --- Ground: the beaches and the sea floor inside the land, the sandbar past the edge. ---------
place("ground", grid_mesh("ground", -6, 6, -6, 6, 0.25, lambda x, y: True, lambda x, y: (x, y, height(x, y)),
                          GROUND, uv_of=lambda p: (p.x / 4, p.y / 4)))
place("sandbar", grid_mesh("sandbar", 6, 13, -7.5, -2.5, 0.25,
                           lambda x, y: height(x, y) > WATER_Z - 0.25,
                           lambda x, y: (x, y, height(x, y)), GROUND, uv_of=lambda p: (p.x / 4, p.y / 4)))


# --- Water: one sheet at the river's level, its colour from the depth beneath. -----------------
def sea_colour(x, y):
    depth = WATER_Z - height(x, y)
    c = [a + (b - a) * smoothstep(0.0, 0.9, depth) for a, b in zip(SEA_SHALLOW, SEA)]
    c = [a + (b - a) * smoothstep(0.9, 2.4, depth) for a, b in zip(c, SEA_DEEP)]
    return tuple(c)


place("water", grid_mesh("water", -6, 6, -6, 6, 0.25,
                         lambda x, y: min(height(x + dx, y + dy) for dx in (-0.13, 0.13) for dy in (-0.13, 0.13)) < WATER_Z + 0.02
                         and (min(x + 6, 6 - y, y + 6) > 0.5 or x > 4.5 or (-3.8 < x < -2.0 and 5.2 < y < 5.98))
                         and not (x < -3.8 and 5.2 < y < 5.98),
                         lambda x, y: (x, y, WATER_Z), WATER, sea_colour))
# The village green's river comes in at the north-west corner at its own level (-0.03), lower than
# the bay, and rises gently into it over the first two metres, so the two meet without a step. It
# keeps still water (no swell), so its low end never dips below the floating island's top.
RIVER_Z, RIVER_IN = -0.03, -3.6
river = Shape()
xs = [-6.0 + k * 0.25 for k in range(round((RIVER_IN + 6.0) / 0.25) + 1)]
for xa, xb in zip(xs, xs[1:]):
    za = RIVER_Z + (WATER_Z - 0.01 - RIVER_Z) * smoothstep(-6.0, RIVER_IN, xa)
    zb = RIVER_Z + (WATER_Z - 0.01 - RIVER_Z) * smoothstep(-6.0, RIVER_IN, xb)
    river.face([(xa, 5.2, za), (xb, 5.2, zb), (xb, 5.98, zb), (xa, 5.98, za)], RIVER, linear((70, 190, 200)))
place("river_inflow", river.mesh("river_inflow"))

# Surf: a band over the sand where the beaches meet the water; the game washes it up the slope and
# back (surf.gdshader). UV.x runs from below the waterline (0) to the top of the wash (1).
SURF_LO, SURF_HI = WATER_Z - 0.1, WATER_Z + 0.2
for name, x0, x1, y0, y1 in (("surf", -6, 6, -6, 6), ("surf_sandbar", 6, 13, -7.5, -2.5)):
    place(name, grid_mesh(name, x0, x1, y0, y1, 0.125,
                          lambda x, y: SURF_LO < height(x, y) < SURF_HI and not (x < -2.0 and 5.2 < y < 5.98)
                          and (x > 6 or min(x + 6, 6 - y, y + 6) > 0.5),
                          lambda x, y: (x, y, max(height(x, y), SURF_LO) + 0.012), SURF_MAT,
                          uv_of=lambda q: ((min(max(height(q.x, q.y), SURF_LO), SURF_HI) - SURF_LO) / (SURF_HI - SURF_LO),
                                           (q.x + q.y) / 3)))
# The sea reaches SEA_EDGE past the board's edge and pours off the island there (issue #197,
# decision 16 Dec: each land carries its own edge; the island's rock is art/island).
place("ocean", grid_mesh("ocean", 6, SEA_EDGE, SEA_Y0, SEA_Y1, 0.75, lambda x, y: True,
                         lambda x, y: (x, y, WATER_Z), WATER, sea_colour))


# --- The rafts. ---------------------------------------------------------------------------------
def barrel(s, centre, axis, r, length, mat=WOOD, n=10):
    """A barrel on its side: a bulging tube with iron hoops."""
    c, a = Vector(centre), Vector(axis).normalized()
    rings = [(-0.5, 0.82), (-0.3, 0.97), (0.0, 1.0), (0.3, 0.97), (0.5, 0.82)]
    x = a.orthogonal().normalized()
    y = a.cross(x)
    loops = [[c + a * (t * length) + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * r * k
              for i in range(n)] for t, k in rings]
    for k in range(len(loops) - 1):
        for i in range(n):
            j = (i + 1) % n
            s.face([loops[k][i], loops[k][j], loops[k + 1][j], loops[k + 1][i]], mat, WHITE,
                   [(k / 4, i / n), (k / 4, (i + 1) / n), ((k + 1) / 4, (i + 1) / n), ((k + 1) / 4, i / n)])
    for end in (loops[0], loops[-1]):
        s.face(end if end is loops[-1] else end[::-1], PLAIN, BARK_DARK)
    for t in (-0.36, 0.36):  # hoops
        tube(s, c + a * (t * length - 0.03), c + a * (t * length + 0.03), r * 1.0, r * 1.0, n, PLAIN, IRON)


def plank(s, a, b, width, thick, top, mat=WOOD, colour=WHITE, v0=0.0):
    """One plank from a to b (2D), its top at `top`, textured along its length."""
    a, b = Vector((*a, 0)), Vector((*b, 0))
    d = (b - a).normalized()
    n = Vector((-d.y, d.x, 0)) * width / 2
    L = (b - a).length
    z1, z0 = Vector((0, 0, top)), Vector((0, 0, top - thick))
    tl, tr, br, bl = a - n + z1, b - n + z1, b + n + z1, a + n + z1
    s.face([tl, tr, br, bl], mat, colour, [(0, v0), (L / 2.4, v0), (L / 2.4, v0 + 0.25), (0, v0 + 0.25)])
    for p, q in ((a - n, b - n), (b + n, a + n), (b - n, b + n), (a + n, a - n)):
        s.face([p + z0, q + z0, q + z1, p + z1], mat, tuple(c * 0.7 for c in colour),
               [(0, v0), (L / 2.4, v0), (L / 2.4, v0 + 0.05), (0, v0 + 0.05)])


def lashing(s, centre, axis, r, turns=3):
    """A few turns of rope round a joint."""
    c, a = Vector(centre), Vector(axis).normalized()
    for k in range(turns):
        off = a * (k - (turns - 1) / 2) * 0.05
        tube(s, c + off - a * 0.015, c + off + a * 0.015, r, r, 8, ROPE, WHITE)


RAFTS = []
for i, (fx, fy) in enumerate(CENTRES):
    r = random.Random(860 + i)
    R = RAFT_R + r.uniform(-0.03, 0.03)
    yaw = math.radians(r.uniform(-30, 30))
    RAFTS.append((fx, fy, R, yaw))
    c, s_ = math.cos(yaw), math.sin(yaw)
    rot = lambda p: (p[0] * c - p[1] * s_, p[0] * s_ + p[1] * c)
    raft = Shape()
    n = 9  # deck planks across the round raft, each cut to the circle, with thin gaps
    w = 2 * R / n
    for k in range(n):
        u = -R + (k + 0.5) * w
        half = math.sqrt(max(0.0, R * R - (abs(u) + w * 0.35) ** 2))
        top = DECK - (0.0 if k % 3 else 0.012)
        tint = tuple(min(1.0, v * r.uniform(0.86, 1.06)) for v in WHITE)
        plank(raft, rot((u, -half - r.uniform(0, 0.05))), rot((u, half + r.uniform(0, 0.05))), w - 0.035, 0.07, top,
              WOOD if k % 4 else WOOD_PALE, tint, v0=r.uniform(0, 0.7))
    for v in (-R * 0.55, R * 0.55):  # cross beams under the deck
        hb = math.sqrt(R * R - v * v)
        plank(raft, rot((-hb, v)), rot((hb, v)), 0.2, 0.12, DECK - 0.07, HULL)
    rim = [Vector((*rot((math.cos(2 * math.pi * k / 16) * (R + 0.02), math.sin(2 * math.pi * k / 16) * (R + 0.02))), DECK - 0.05))
           for k in range(16)]
    for k in range(16):  # a rope-bound rim round the deck's edge, at deck level
        tube(raft, rim[k], rim[(k + 1) % 16], 0.055, 0.055, 6, ROPE, WHITE)
    for k in range(5):  # barrels under the rim, half in the water
        a = 2 * math.pi * (k + 0.5) / 5
        p = rot((math.cos(a) * (R - 0.35), math.sin(a) * (R - 0.35)))
        t = rot((-math.sin(a), math.cos(a)))
        barrel(raft, (p[0], p[1], -0.25), (t[0], t[1], 0), 0.19, 0.62, HULL if k % 2 else WOOD, n=8)
    for k in range(3):  # three short posts round the edge to tie up to
        a = 2 * math.pi * k / 3 + 0.4
        p = rot((math.cos(a) * (R - 0.06), math.sin(a) * (R - 0.06)))
        tube(raft, (p[0], p[1], DECK - 0.1), (p[0], p[1], DECK + 0.28), 0.06, 0.05, 6, PLAIN, BARK_DARK)
    # Ripples ring the raft on the water and ride the swell with it (ripple.gdshader).
    n = 24
    for k in range(n):
        a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        p = lambda a, rr: (math.cos(a) * rr, math.sin(a) * rr, WATER_Z + 0.012)
        raft.face([p(a0, R - 0.05), p(a0, R + 0.32), p(a1, R + 0.32), p(a1, R - 0.05)], FOAM_MAT,
                  WHITE, [(k / n * 6, 0), (k / n * 6, 1), ((k + 1) / n * 6, 1), ((k + 1) / n * 6, 0)])
    o = place(f"raft_{i}", raft.mesh(f"raft_{i}"), (fx, fy, RAFT_Z))
    # The field's empty sits on its raft, in the middle of the deck; the game moves the raft,
    # the field, its mark and taps on it together with the swell (#55).
    e = bpy.data.objects.new(f"field_{i}", None)
    e.parent = o
    e.location = (0, 0, 0)
    e["field_radius"] = round(R, 3)
    e["field_swell"] = SWELL
    scene.collection.objects.link(e)


def raft_edge(i, side):
    """Where a raft's rim faces a point: side is 'n', 's', 'e', 'w' or a target Vector."""
    fx, fy, R, yaw = RAFTS[i]
    if isinstance(side, str):
        d = Vector({"n": (0, 1, 0), "s": (0, -1, 0), "e": (1, 0, 0), "w": (-1, 0, 0)}[side])
    else:
        d = (Vector(side) - Vector((fx, fy, 0))).normalized()
    return Vector((fx, fy, 0)) + d * (R - 0.05)


def raft_link(i, j):
    """The near rims of two neighbouring rafts."""
    a, b = Vector((*CENTRES[i], 0)), Vector((*CENTRES[j], 0))
    return raft_edge(i, b), raft_edge(j, a)


# --- Walkways between neighbouring rafts, and bridges out to the neighbouring lands. -----------
walk = Shape()
nav = Shape()


def walkway(s, a, b, width=0.62, posts=True, lift=0.0):
    """Three planks from a to b with rope rails on short posts; the middle sags a little."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    n = Vector((-d.y, d.x, 0))
    L = (b - a).length
    steps = max(1, round(L / 0.9))
    for k in range(steps):
        p, q = a + (b - a) * k / steps, a + (b - a) * (k + 1) / steps
        sag = lambda t: -0.04 * math.sin(math.pi * t) + lift * t
        zp, zq = RAFT_Z + 0.02 + sag(k / steps), RAFT_Z + 0.02 + sag((k + 1) / steps)
        for m in (-1, 0, 1):
            off = n * m * width / 3
            plank(s, (p + off).to_2d(), (q + off).to_2d(), width / 3 - 0.02, 0.05, (zp + zq) / 2, WOOD_PALE,
                  tuple(v * rng.uniform(0.85, 1.05) for v in WHITE), rng.uniform(0, 0.7))
        nav.face([(p - n * width / 2).to_tuple()[:2] + (zp + 0.02,), (q - n * width / 2).to_tuple()[:2] + (zq + 0.02,),
                  (q + n * width / 2).to_tuple()[:2] + (zq + 0.02,), (p + n * width / 2).to_tuple()[:2] + (zp + 0.02,)],
                 PLAIN, SAND)
    if posts:
        tops = []
        for t in (0.0, 0.5, 1.0) if L > 1.4 else (0.0, 1.0):
            for m in (-1, 1):
                p = a + (b - a) * t + n * m * (width / 2 + 0.04)
                tube(s, (p.x, p.y, WATER_Z - 0.1), (p.x, p.y, RAFT_Z + 0.5), 0.045, 0.04, 6, PLAIN, BARK_DARK)
                tops.append((t, m, Vector((p.x, p.y, RAFT_Z + 0.46))))
        for m in (-1, 1):
            line = [p for t, mm, p in sorted(tops, key=lambda x: x[0]) if mm == m]
            for p, q in zip(line, line[1:]):
                mid = (p + q) / 2 - Vector((0, 0, 0.07))
                tube(s, p, mid, 0.018, 0.018, 4, ROPE, WHITE)
                tube(s, mid, q, 0.018, 0.018, 4, ROPE, WHITE)


for i in range(9):
    col, row = i % 3, i // 3
    if col < 2:
        walkway(walk, *raft_link(i, i + 1), posts=False)
    if row < 2:
        walkway(walk, *raft_link(i, i + 3), posts=False)
# Bridges out to the neighbours: west over the green's canal, north to the cliff falls,
# south to the jungle falls. They reach 0.9 m past the edge, short of the neighbours' fields.
# West and south they land on the beach, and a sandy path runs on to the edge.
walkway(walk, raft_edge(3, "w"), Vector((-4.85, CENTRES[3][1], 0)), 0.7)
walkway(walk, raft_edge(1, "n"), Vector((CENTRES[1][0], 6.9, 0)), 0.7)
walkway(walk, raft_edge(7, "s"), Vector((CENTRES[7][0], -4.55, 0)), 0.7)
place("walkways", walk.mesh("walkways"))


# --- East: the pier into the ocean and the ships moored at it. ----------------------------------
pier = Shape()
walkway(pier, raft_edge(5, "e"), Vector((6.4, 0.0, 0)), 0.7)
walkway(pier, Vector((6.4, 0.0, 0)), Vector((12.5, 0.0, 0)), 0.9, lift=0.12)
for x in (8.0, 10.0, 12.3):  # bollards with mooring lines
    for m in (-1, 1):
        tube(pier, (x, m * 0.55, -0.6), (x, m * 0.55, 0.42), 0.09, 0.08, 7, PLAIN, BARK_DARK)
for k in range(4):  # crates and a coil of rope on the pier
    box(pier, (7.0 + k * 1.3, rng.choice((-0.25, 0.25)), 0.32), (0.34, 0.34, 0.3), PLAIN, CRATE,
        turn=Matrix.Rotation(rng.uniform(-0.4, 0.4), 3, "Z"), jitter=0.01, rng=rng)
place("pier", pier.mesh("pier"))


PAINT = linear((64, 104, 112))      # a faded sea-green band along the hulls
PAINT_RED = linear((150, 70, 52))   # and a faded red one on the second ship
TAR = linear((52, 44, 38))          # the tarred bottom


def ship(name, at, heading, length, masts=1, sails="furled", heel=0.0, beached=False, paint=PAINT):
    """A small sailing trader at the land's scale: a curved hull with a sheer that rises to bow
    and stern, a band of paint and a tarred bottom, bulwarks and a rail, a raised stern deck
    with windows, masts with tops, yards and shrouds, square sails set (billowed) or furled,
    a bowsprit and a jib."""
    s = Shape()
    rig = Shape()
    yaw = math.radians(heading)
    rot = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(math.radians(heel), 3, "X")
    base = Vector(at)
    P = lambda x, y, z: base + rot @ Vector((x, y, z))
    L, B, D = length, length * 0.3, length * 0.2

    def half_beam(t):  # t from -0.5 (stern) to 0.5 (bow)
        if t >= 0:
            return B / 2 * max(0.0, 1 - (t / 0.5) ** 2.2)
        return B / 2 * (1 - 0.38 * (-t / 0.5) ** 3)

    def sheer(t):  # the rail's height, rising to bow and stern
        return D * (0.42 + 0.5 * (t / 0.5) ** 2 + (0.12 * (-t / 0.5) ** 3 if t < 0 else 0))

    def keel(t):
        return -D * (0.62 - 0.45 * (abs(t) / 0.5) ** 3)

    def outer(shape, points, away, mat, col, uvs=None):
        """A face turned the way `away` points, whichever way its corners run."""
        n = sum(((q - points[0]).cross(r_ - points[0]) for q, r_ in zip(points[1:], points[2:])), Vector())
        if n.dot(away) < 0:
            points, uvs = points[::-1], uvs[::-1] if uvs else None
        shape.face(points, mat, col, uvs)

    n_st, n_rd = 13, 9
    ts = [-0.5 + k / (n_st - 1) for k in range(n_st)]
    ribs = []
    for t in ts:
        w, top, bot = half_beam(t), sheer(t), keel(t)
        rib = []
        for j in range(n_rd):
            u = -1 + 2 * j / (n_rd - 1)
            y = u * w * (1.0 - 0.06 * (1 - abs(u)))
            z = bot + (top - bot) * abs(u) ** 1.7
            rib.append(P(t * L, y, z))
        ribs.append(rib)
    for k in range(n_st - 1):
        for j in range(n_rd - 1):
            quad = [ribs[k][j], ribs[k + 1][j], ribs[k + 1][j + 1], ribs[k][j + 1]]
            zl = sum((rot.inverted() @ (q - base)).z for q in quad) / 4
            if zl < -0.02:
                col = TAR
            elif zl > sheer(ts[k]) - D * 0.22:
                col = paint
            else:
                col = WHITE
            mat = HULL if col is WHITE else PLAIN
            mid_ = sum(quad, Vector()) / 4
            outer(s, quad, mid_ - P((ts[k] + ts[k + 1]) / 2 * L, 0, sheer(ts[k])), mat, col,
                   [(k / 4, j / 8), ((k + 1) / 4, j / 8), ((k + 1) / 4, (j + 1) / 8), (k / 4, (j + 1) / 8)])
    outer(s, ribs[0], rot @ Vector((-1, 0, 0)), HULL, (0.75, 0.75, 0.75))  # the transom
    for wy in (-0.22, 0.0, 0.22):  # stern windows
        c = P(-0.5 * L - 0.01, wy * B, sheer(-0.5) - D * 0.3)
        d = rot @ Vector((0, 0.07, 0)); e = rot @ Vector((0, 0, 0.07))
        outer(s, [c - d - e, c - d + e, c + d + e, c + d - e], rot @ Vector((-1, 0, 0)), PLAIN, linear((40, 52, 58)))
    # the deck, a little below the rail, and the bulwarks' inner faces
    deck_drop = D * 0.16
    for k in range(n_st - 1):
        a0, a1 = ts[k], ts[k + 1]
        l0, r0 = ribs[k][0], ribs[k][-1]
        l1, r1 = ribs[k + 1][0], ribs[k + 1][-1]
        dn = rot @ Vector((0, 0, -deck_drop))
        outer(s, [l0 + dn, l1 + dn, r1 + dn, r0 + dn], rot @ Vector((0, 0, 1)), WOOD_PALE, WHITE,
               [(k / 3, 0), ((k + 1) / 3, 0), ((k + 1) / 3, 0.5), (k / 3, 0.5)])
        for p0, p1 in ((l0, l1), (r1, r0)):
            outer(s, [p0, p1, p1 + dn, p0 + dn], (l0 + r0) / 2 - p0 + (l1 + r1) / 2 - p1, PLAIN, BARK)
    aft = [ribs[0][0], ribs[0][-1]]  # and the inside of the transom
    outer(s, [aft[0], aft[1], aft[1] + rot @ Vector((0, 0, -deck_drop)), aft[0] + rot @ Vector((0, 0, -deck_drop))],
          rot @ Vector((1, 0, 0)), PLAIN, BARK)
    for side in (0, -1):  # rail caps
        for k in range(n_st - 1):
            tube(s, ribs[k][side], ribs[k + 1][side], 0.03, 0.03, 4, PLAIN, BARK_DARK)
    # a raised stern deck with a little cabin front, and a hatch amidships
    sd = sheer(-0.5) - deck_drop
    box(s, P(-0.37 * L, 0, sd - 0.12), (0.22 * L, B * 0.72, 0.3), PLAIN, BARK, turn=rot)
    box(s, P(-0.255 * L, 0, sd - 0.05), (0.02, B * 0.5, 0.2), PLAIN, BARK_DARK, turn=rot)
    box(s, P(0.02 * L, 0, sheer(0) - deck_drop + 0.04), (0.18 * L, B * 0.36, 0.08), HULL, WHITE, turn=rot)
    # masts, tops, yards, shrouds and sails
    mast_x = (0.14, -0.14)[:masts] if masts > 1 else (0.02,)
    tops = []
    for k, mx in enumerate(mast_x):
        tall = L * (1.05 if k == 0 else 0.88)
        foot = P(mx * L, 0, sheer(mx) - deck_drop)
        top = P(mx * L, 0, sheer(mx) - deck_drop + tall)
        tube(rig, foot, top, 0.055, 0.03, 7, PLAIN, BARK_DARK)
        tops.append(top)
        plat = top - rot @ Vector((0, 0, tall * 0.3))
        disc_r = B * 0.22
        ring_ = [plat + rot @ Vector((math.cos(2 * math.pi * q / 8) * disc_r, math.sin(2 * math.pi * q / 8) * disc_r, 0))
                 for q in range(8)]
        rig.face(ring_, PLAIN, BARK)
        rig.face(ring_[::-1], PLAIN, BARK)
        yards = ((0.32, 0.95), (0.62, 0.78), (0.88, 0.55))
        for i_y, (yz, span) in enumerate(yards):
            yc = foot + rot @ Vector((0, 0, tall * yz))
            half = rot @ Vector((0, B * span, 0))
            tube(rig, yc - half, yc + half, 0.028, 0.022, 5, PLAIN, BARK_DARK)
            if sails == "set" and i_y < 2:
                nxt = foot + rot @ Vector((0, 0, tall * yards[i_y + 1][0]))
                nhalf = rot @ Vector((0, B * yards[i_y + 1][1], 0))
                # the sail hangs from the upper yard to the lower and bellies forward
                lo_c, lo_h, hi_c, hi_h = yc, half * 1.05, nxt, nhalf
                grid = []
                for v in range(5):
                    vv = v / 4
                    row = []
                    for u in range(5):
                        uu = u / 4
                        a_ = (hi_c - hi_h) + (hi_h * 2) * uu
                        b_ = (lo_c - lo_h) + (lo_h * 2) * uu
                        pt = a_ + (b_ - a_) * vv
                        pt += rot @ Vector((0.28 * B * math.sin(math.pi * uu) * math.sin(math.pi * (0.15 + 0.85 * vv)), 0, 0))
                        row.append(pt)
                    grid.append(row)
                for v in range(4):
                    for u in range(4):
                        q4 = [grid[v][u], grid[v][u + 1], grid[v + 1][u + 1], grid[v + 1][u]]
                        col = CLOTH if (u + v) % 3 else CLOTH_OLD
                        rig.face(q4, PLAIN, col)
                        rig.face(q4[::-1], PLAIN, CLOTH_OLD)
            elif i_y < 2:
                drop = rot @ Vector((0, 0, -0.07))
                tube(rig, yc - half * 0.9 + drop, yc + half * 0.9 + drop, 0.05, 0.05, 7, PLAIN, CLOTH_OLD)
                tube(rig, yc - half * 0.55 + drop * 1.5, yc + half * 0.55 + drop * 1.5, 0.04, 0.04, 6, PLAIN, CLOTH)
        for sgn in (-1, 1):  # shrouds from the top down to the rail, with ratlines
            r_i = 0 if sgn < 0 else -1
            k_near = min(range(n_st), key=lambda q: abs(ts[q] - mx))
            feet = [ribs[max(0, k_near - 1)][r_i], ribs[k_near][r_i], ribs[min(n_st - 1, k_near + 1)][r_i]]
            for f in feet:
                tube(rig, plat, f, 0.01, 0.01, 3, ROPE, WHITE)
            for h in (0.25, 0.45, 0.65):
                a_ = feet[0] + (plat - feet[0]) * h
                b_ = feet[2] + (plat - feet[2]) * h
                tube(rig, a_, b_, 0.008, 0.008, 3, ROPE, WHITE)
    # bowsprit, stays and a jib
    bow = P(0.5 * L, 0, sheer(0.5) - 0.05)
    tip = P(0.82 * L, 0, sheer(0.5) + D * 0.35)
    tube(rig, bow, tip, 0.045, 0.028, 6, PLAIN, BARK_DARK)
    tube(rig, tops[0], tip, 0.012, 0.012, 3, ROPE, WHITE)
    if len(tops) > 1:
        tube(rig, tops[1], tops[0] - rot @ Vector((0, 0, L * 0.25)), 0.012, 0.012, 3, ROPE, WHITE)
    tube(rig, tops[-1], P(-0.5 * L, 0, sheer(-0.5)), 0.012, 0.012, 3, ROPE, WHITE)
    if sails == "set":
        jt = tops[0] - rot @ Vector((0, 0, L * 0.18))
        jf = P(0.42 * L, 0, sheer(0.42))
        bel = rot @ Vector((0, 0.12, 0))
        rig.face([tip, jt + bel * 0.5, jf + bel], PLAIN, CLOTH)
        rig.face([jf + bel, jt + bel * 0.5, tip], PLAIN, CLOTH_OLD)
    pole = tops[0]  # a small faded pennant
    pen = rot @ Vector((-0.5, 0, -0.05))
    rig.face([pole, pole + pen, pole + Vector((0, 0, -0.14))], PLAIN, FLAG)
    rig.face([pole + Vector((0, 0, -0.14)), pole + pen, pole], PLAIN, FLAG)
    place(name, s.mesh(name))
    place(name + "_rig", rig.mesh(name + "_rig"))
    return s


# Two traders moored either side of the pier, and one under sail further out. Sized to the
# shared scale (#202): 5 to 6 m long, with masts 4.5 to 6 m.
ship("ship_north", (10.2, 1.95, WATER_Z + 0.1), 182, 5.6, masts=2)
ship("ship_south", (9.4, -1.85, WATER_Z + 0.1), -4, 5.0, masts=1, paint=PAINT_RED)
ship("ship_sailing", (14.0, -3.6, WATER_Z + 0.1), 150, 5.4, masts=2, sails="set", heel=-6)
moor = Shape()
for a, b in (((8.0, 0.55, 0.42), (8.9, 1.25, 0.62)), ((12.3, 0.55, 0.42), (11.7, 1.25, 0.62)),
             ((8.0, -0.55, 0.42), (8.4, -1.2, 0.55)), ((10.0, -0.55, 0.42), (10.6, -1.2, 0.55))):
    mid = (Vector(a) + Vector(b)) / 2 - Vector((0, 0, 0.12))
    tube(moor, a, mid, 0.02, 0.02, 4, ROPE, WHITE)
    tube(moor, mid, b, 0.02, 0.02, 4, ROPE, WHITE)
place("mooring_lines", moor.mesh("mooring_lines"))

# --- The south-east sandbar: the beached ship the raft folk live in, and the lookout post. -------
home = ship("beached_ship", (8.6, -5.35, 0.12), 18, 3.8, masts=1, heel=-24, beached=True)
camp = Shape()
for k in range(3):  # a washing line from the mast to a post, and the ladder up the hull
    pass
tube(camp, (7.4, -4.55, 0.0), (7.4, -4.55, 1.6), 0.05, 0.04, 6, PLAIN, BARK_DARK)
line = [Vector((7.4, -4.55, 1.55)), Vector((8.2, -4.8, 1.2)), Vector((8.9, -5.0, 1.9))]
for p, q in zip(line, line[1:]):
    tube(camp, p, q, 0.012, 0.012, 3, ROPE, WHITE)
for k, t in enumerate((0.2, 0.4, 0.6, 0.8)):  # washing
    p = line[0] + (line[1] - line[0]) * t if t < 0.5 else line[1] + (line[2] - line[1]) * (t - 0.5) * 2
    q = Vector((p.x, p.y, p.z - 0.32))
    camp.face([p - Vector((0.13, 0, 0)), p + Vector((0.13, 0, 0)), q + Vector((0.13, 0, 0)), q - Vector((0.13, 0, 0))],
              PLAIN, [CLOTH, FLAG, CLOTH_OLD, linear((110, 130, 150))][k])
    camp.face([q - Vector((0.13, 0, 0)), q + Vector((0.13, 0, 0)), p + Vector((0.13, 0, 0)), p - Vector((0.13, 0, 0))],
              PLAIN, [CLOTH, FLAG, CLOTH_OLD, linear((110, 130, 150))][k])
for k in range(5):  # ladder rungs against the hull
    z = 0.1 + k * 0.22
    tube(camp, (8.05, -4.68, z), (8.45, -4.6, z), 0.02, 0.02, 4, PLAIN, BARK)
tube(camp, (8.05, -4.68, 0), (8.15, -4.9, 1.1), 0.03, 0.03, 4, PLAIN, BARK_DARK)
tube(camp, (8.45, -4.6, 0), (8.55, -4.82, 1.1), 0.03, 0.03, 4, PLAIN, BARK_DARK)
for k in range(5):  # barrels, crates and lobster pots on the sand
    x, y = 7.2 + rng.uniform(0, 3.2), -6.05 + rng.uniform(-0.3, 0.3)
    if k % 2:
        barrel(camp, (x, y, 0.28), (0, 0, 1), 0.22, 0.5)
    else:
        box(camp, (x, y, 0.2), (0.32, 0.32, 0.28), PLAIN, CRATE, turn=Matrix.Rotation(rng.uniform(0, 1), 3, "Z"), jitter=0.01, rng=rng)
place("ship_home", camp.mesh("ship_home"))

rocks = Shape()
for k in range(9):  # the rocks at the sandbar's tip
    blob(rocks, (11.6 + rng.uniform(-0.8, 0.8), -4.3 + rng.uniform(-0.7, 0.7), WATER_Z - 0.2), rng.uniform(0.35, 0.7),
         PLAIN, rng.choice([SLATE, SLATE_DARK, SLATE_WET]), 0.6, seed=600 + k, rough=0.25)
place("mouth_rocks", rocks.mesh("mouth_rocks"))

look = Shape()  # the lookout post: a tall mast with a crow's nest and a patched flag
LX, LY = 11.5, -4.2
for m in ((-0.25, -0.25), (0.25, -0.25), (0.25, 0.25), (-0.25, 0.25)):
    tube(look, (LX + m[0] * 1.6, LY + m[1] * 1.6, 0.25), (LX + m[0] * 0.6, LY + m[1] * 0.6, 2.4), 0.05, 0.04, 5, PLAIN, BARK_DARK)
disc(look, (LX, LY, 2.4), 0.42, 0.42, PLAIN, BARK, 10)
for k in range(10):  # the nest's rail of planks
    a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
    p, q = Vector((LX + 0.42 * math.cos(a0), LY + 0.42 * math.sin(a0), 2.4)), Vector((LX + 0.42 * math.cos(a1), LY + 0.42 * math.sin(a1), 2.4))
    look.face([p, q, q + Vector((0, 0, 0.32)), p + Vector((0, 0, 0.32))], WOOD, WHITE, [(0, 0), (0.3, 0), (0.3, 0.25), (0, 0.25)])
    look.face([p + Vector((0, 0, 0.32)), q + Vector((0, 0, 0.32)), q, p], WOOD, (0.7, 0.7, 0.7), [(0, 0), (0.3, 0), (0.3, 0.25), (0, 0.25)])
tube(look, (LX, LY, 2.4), (LX, LY, 3.3), 0.04, 0.03, 5, PLAIN, BARK_DARK)
fl = [Vector((LX, LY, 3.28)), Vector((LX + 0.62, LY + 0.25, 3.18)), Vector((LX + 0.6, LY + 0.24, 2.9)), Vector((LX, LY, 2.95))]
look.face(fl, PLAIN, FLAG)
look.face(fl[::-1], PLAIN, FLAG)
patch = [fl[0] + (fl[1] - fl[0]) * 0.4 + Vector((0, 0, -0.06)), fl[0] + (fl[1] - fl[0]) * 0.7 + Vector((0, 0, -0.07)),
         fl[0] + (fl[1] - fl[0]) * 0.7 + Vector((0, 0, -0.2)), fl[0] + (fl[1] - fl[0]) * 0.4 + Vector((0, 0, -0.19))]
look.face([p + Vector((0.0, -0.01, 0)) for p in patch], PLAIN, CLOTH_OLD)
place("lookout_post", look.mesh("lookout_post"))


# --- The north-east headland: slate cliffs over the ocean with their own waterfall. ------------
cliff = Shape()
HX0, HX1, HY0, HY1 = 6.7, 12.5, 2.8, 6.0
# The rock itself is art/island/scripts/crags.py, which the island's fill carries, so it can be flown
# round (decision, 24 Dec). What stands here is at its foot.
for k in range(10):  # boulders at its foot in the surf
    blob(cliff, (rng.uniform(HX0, HX1), HY0 - rng.uniform(0.0, 0.6), WATER_Z - 0.25), rng.uniform(0.3, 0.6), PLAIN,
         rng.choice([SLATE_DARK, SLATE_WET]), 0.6, seed=720 + k, rough=0.25)
place("headland", cliff.mesh("headland"))

falls = Shape()
FX = 9.4  # the headland's waterfall: off the cliff top, straight down into the sea
sys.path.insert(0, os.path.join(repo, "art/island/scripts"))
import crags  # noqa: E402
rock, _faces, _n, _uv, _picture = crags.headland()
front = lambda z: float(min(y for x, y, h in rock if abs(x - FX) < 0.35 and abs(h - z) < 0.2))  # how far out its face lies
POOL_Z = 2.62
disc(falls, (FX, 4.45, POOL_Z + 0.03), 0.75, 0.8, WATER, SEA_SHALLOW, 18, 0.1, 9)  # the pool it runs from
for k in range(13):
    a = 2 * math.pi * k / 13
    if math.sin(a) > -0.75:
        blob(falls, (FX + 0.78 * math.cos(a), 4.45 + 0.84 * math.sin(a), POOL_Z - 0.03), rng.uniform(0.14, 0.24), PLAIN,
             rng.choice([SLATE, SLATE_WET]), 0.6, seed=760 + k, rough=0.25)
pts, far = [Vector((FX, 3.75, POOL_Z + 0.05)), Vector((FX, front(2.3) + 0.12, POOL_Z + 0.02))], 9.0
for z in (2.2, 1.7, 1.2, 0.7, 0.3):  # over its lip and down, clear of the rock
    far = min(far, front(z) - 0.07)
    pts.append(Vector((FX, far, z)))
pts.append(Vector((FX, far - 0.05, WATER_Z)))
foot_y = far
for r_, (p, q) in enumerate(zip(pts, pts[1:])):
    w0, w1 = 0.28 + 0.035 * r_, 0.315 + 0.035 * r_
    falls.face([p + Vector((-w0, 0, 0)), q + Vector((-w1, 0, 0)), q + Vector((w1, 0, 0)), p + Vector((w0, 0, 0))], FALL, WHITE,
               [(0.1, 1 - r_ * 0.14), (0.1, 0.86 - r_ * 0.14), (0.9, 0.86 - r_ * 0.14), (0.9, 1 - r_ * 0.14)])
for k in range(8):  # foam where it lands
    blob(falls, (FX + rng.uniform(-0.6, 0.6), foot_y - 0.05 + rng.uniform(-0.3, 0.2), WATER_Z - 0.05), rng.uniform(0.14, 0.24),
         PLAIN, FOAM, 0.4, seed=740 + k, rough=0.15)
place("headland_fall", falls.mesh("headland_fall"))
print("FALL_FOOT_GODOT", (FX, round(WATER_Z + 0.1, 2), round(-(foot_y - 0.05), 2)))

# The sea pours over the island's east edge: a wide curtain curling over the lip, thinning as it
# falls into the cloud sea, with foam along the lip.
sea_fall = Shape()
lip = [(-0.0, WATER_Z), (0.35, -0.45), (0.6, -2.5), (0.75, -7.0), (0.85, -14.0)]
y = SEA_Y0 + 0.2
while y < SEA_Y1 - 0.2:
    w = min(1.0, SEA_Y1 - 0.2 - y)
    k = rng.uniform(-0.08, 0.08)
    for r_, ((o0, z0), (o1, z1)) in enumerate(zip(lip, lip[1:])):
        a0, a1 = Vector((SEA_EDGE + o0 + k * r_, y, z0)), Vector((SEA_EDGE + o0 + k * r_, y + w, z0))
        b0, b1 = Vector((SEA_EDGE + o1 + k * (r_ + 1), y, z1)), Vector((SEA_EDGE + o1 + k * (r_ + 1), y + w, z1))
        sea_fall.face([a0, b0, b1, a1], FALL, WHITE,
                      [(0.1, 1 - r_ * 0.25), (0.1, 0.75 - r_ * 0.25), (0.9, 0.75 - r_ * 0.25), (0.9, 1 - r_ * 0.25)])
    y += w
for k in range(int((SEA_Y1 - SEA_Y0) * 2.5)):
    blob(sea_fall, (SEA_EDGE - rng.uniform(0.0, 0.3), rng.uniform(SEA_Y0 + 0.3, SEA_Y1 - 0.3), WATER_Z - 0.05),
         rng.uniform(0.14, 0.26), PLAIN, FOAM, 0.4, seed=900 + k, rough=0.15)
place("sea_fall", sea_fall.mesh("sea_fall"))

# The north-east corner, where the cliff falls' stream pours in: wet slate and foam.
ne = Shape()
for k in range(12):
    blob(ne, (5.3 + rng.uniform(-0.9, 0.7), 5.55 + rng.uniform(-0.35, 0.35), WATER_Z - 0.2), rng.uniform(0.2, 0.38), PLAIN,
         rng.choice([SLATE_WET, SLATE_DARK]), 0.55, seed=760 + k, rough=0.25)
for k in range(7):
    blob(ne, (5.2 + rng.uniform(-0.5, 0.5), 5.0 + rng.uniform(-0.3, 0.3), WATER_Z - 0.04), rng.uniform(0.12, 0.2), PLAIN,
         FOAM, 0.4, seed=780 + k, rough=0.15)
place("stream_mouth", ne.mesh("stream_mouth"))


# --- Palms: each its own object so the game can fade it in the play view. ----------------------
def palm(name, x, y, tall, lean, heading, seed):
    r = random.Random(seed)
    trunk = Shape()
    fronds = Shape()
    d = Vector((math.cos(heading), math.sin(heading), 0))
    pts = []
    for k in range(7):
        t = k / 6
        pts.append(Vector((x, y, height(x, y) if abs(x) <= 6 else 0.1)) + d * lean * t * t + Vector((0, 0, tall * t)))
    for k, (p, q) in enumerate(zip(pts, pts[1:])):
        tube(trunk, p, q, 0.11 - 0.01 * k, 0.1 - 0.01 * k, 6, PLAIN, BARK if k % 2 else BARK_DARK)
    top = pts[-1]
    for k in range(9):  # drooping fronds
        a = 2 * math.pi * k / 9 + r.uniform(-0.2, 0.2)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        L = r.uniform(0.75, 1.0)
        spine = [top + out * L * t + Vector((0, 0, 0.25 * math.sin(math.pi * t * 0.8) - 0.5 * t * t)) for t in (0, 0.25, 0.5, 0.75, 1.0)]
        widths = (0.05, 0.2, 0.24, 0.16, 0.02)
        col = r.choice(GREENS)
        for (p, wp), (q, wq) in zip(zip(spine, widths), zip(spine[1:], widths[1:])):
            for sgn in (-1, 1):
                quad = [p, q, q + side * sgn * wq - Vector((0, 0, 0.06)), p + side * sgn * wp - Vector((0, 0, 0.06))]
                fronds.face(quad if sgn > 0 else quad[::-1], FROND, col)
                fronds.face(quad[::-1] if sgn > 0 else quad, FROND, tuple(c * 0.8 for c in col))
    for k in range(3):  # coconuts
        blob(trunk, top + Vector((r.uniform(-0.08, 0.08), r.uniform(-0.08, 0.08), -0.16)), 0.07, PLAIN, BARK_DARK, 1.0, seed=seed * 7 + k, rough=0.05)
    o = place(name, trunk.mesh(name))
    place(name + "_fronds", fronds.mesh(name + "_fronds"))
    return o


# A grove along the wide west and south sands, leaning out over the water, and a few past the edge.
# Their crowns stay inside the land: the game measures how tall each land stands for the drone and
# the play camera, so a crown leaning over a neighbour would lift that neighbour's view.
PALMS = [(-5.2, -5.1, 2.7, 0.6, 0.8), (-5.3, -3.0, 3.0, 0.6, 1.4), (-5.35, -0.6, 2.5, 0.6, -1.4),
         (-5.3, 1.8, 2.9, 0.6, 1.5), (-5.3, 4.2, 2.4, 0.5, -1.5), (-4.5, -5.3, 2.3, 0.5, 0.3),
         (-3.0, -5.3, 2.8, 0.6, 2.9), (-0.6, -5.35, 2.6, 0.6, 0.2), (1.6, -5.3, 3.1, 0.6, 3.0),
         (3.8, -5.3, 2.5, 0.6, 0.3), (5.4, -5.3, 2.4, 0.5, 2.8), (-4.9, -2.0, 2.2, 0.5, 0.0),
         (7.3, -4.75, 3.2, 1.0, 1.9), (9.9, -4.55, 2.6, 0.8, 1.2), (10.9, -5.55, 2.9, 0.9, -0.4), (7.6, 5.55, 2.4, 0.6, -1.7)]
for k, (x, y, tall, lean, heading) in enumerate(PALMS):
    palm(f"palm_{k}", x, y, tall, lean, heading, 800 + k)

# A few things on the beaches: a net drying on stakes, lobster pots, an upturned rowing boat.
beach = Shape()
for x in (-5.8, -5.8):
    pass
for k, (x, y) in enumerate(((-5.2, 3.3), (-5.2, 2.7))):
    tube(beach, (x, y, 0), (x, y, 0.85), 0.03, 0.03, 4, PLAIN, BARK_DARK)
for k in range(6):
    z = 0.8 - k * 0.1
    tube(beach, (-5.2, 3.3, z), (-5.2, 2.7, z - 0.02), 0.01, 0.01, 3, ROPE, WHITE)
boat = [Vector((-4.6, -4.4, 0.16)), Vector((-3.9, -4.6, 0.38)), Vector((-3.2, -4.85, 0.16))]
for p, q in zip(boat, boat[1:]):
    plank(beach, p.to_2d(), q.to_2d(), 0.42, 0.06, 0.18, HULL)
for k, (x, y) in enumerate(((-4.9, -1.6), (-5.0, 0.6), (1.1, -4.9), (2.6, -5.0))):
    box(beach, (x, y, 0.16), (0.3, 0.3, 0.24), PLAIN, CRATE, turn=Matrix.Rotation(rng.uniform(0, 1), 3, "Z"), jitter=0.01, rng=rng)
place("beach_things", beach.mesh("beach_things"))

# Beaches for the villagers to walk, along the west, north and south edges.
for x0, y0, x1, y1 in ((-6, -6, -4.9, 6), (-6, 5.7, 4.4, 6), (-6, -6, 6, -4.7)):
    nav.face([(x0, y0, 0.2), (x1, y0, 0.2), (x1, y1, 0.2), (x0, y1, 0.2)], PLAIN, SAND)
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))

# --- Count, save, export. -----------------------------------------------------------------------
bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/pirate_cove")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/pirate_cove.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/pirate_cove/pirate_cove.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

if "--no-previews" in sys.argv:
    sys.exit()

# Previews: the play view's slant, the view from straight above, and a low painting view.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.62, 0.8, 0.95, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.6, (1.0, 0.96, 0.88), 0.02
sun.rotation_euler = (math.radians(45), 0, math.radians(-140))  # high warm sun from the south-west
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look_at, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 36),
                                        ("painting", 66, (1600, 912), 1.2, 22)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look_at + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 15.5, 62 if name == "slant" else 32
    if name == "top":
        camera.location = (0, 0, 30)
    if name == "painting":  # low from the south-east, looking north-west over the rafts to the green
        camera.location = (11.0, -13.5, 5.2)
        d = Vector((-1.0, 1.6, -0.9)) - Vector(camera.location)
        camera.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/pirate_cove_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
