"""Build the cliff falls land to docs/import-format.md.

    Blender -b -P art/lands/cliff_falls/scripts/cliff_falls_land.py

Needs the textures from cliff_falls_textures.py. Writes models/cliff_falls.blend,
assets/art/cliff_falls/cliff_falls.glb and previews in renders/.

The nine turf fields sit low, each ringed by a drystone slate wall, and the land rises
above them: past the north edge, slate terraces step up to the cliff and the Bright Fall,
which drops into a turquoise pool on the top terrace. The east edge is the world's edge,
a sheer drop with thin falls spilling over. West, snow from the ridge breaks up into wet
slate and moss under the high pass and its rope bridge; south, sand and palms from the cove.
"""
import math, os, random, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/cliff_falls")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(28)

GROUND = material("ground", os.path.join(tex, "ground.png"))
WALL = material("wall", os.path.join(tex, "wall.png"))
SLATE_TOP = material("slate", os.path.join(tex, "slate.png"))
PLAIN = material("plain-vcol")
FERN = material("fern-vcol")  # the game sways these in the wind
PALM = material("needles-vcol")
WATER = material("water-vcol")
ROPES = material("rope-vcol")  # bridges: the game swings them in the gusts
RAINBOW = material("rainbow")  # the game paints the bands and fades it
FALL = material("fall", os.path.join(tex, "fall.png"))  # the game scrolls it downward
CLIFF = material("cliff", os.path.join(tex, "cliff.png"))

TURF, TURF_DARK = linear((118, 150, 70)), linear((86, 118, 56))
SLATE, SLATE_DARK, SLATE_WET = linear((108, 116, 122)), linear((74, 82, 90)), linear((58, 66, 72))
POOL, POOL_DEEP, FOAM = linear((64, 196, 196)), linear((24, 120, 140)), linear((236, 246, 246))
SNOW, SNOW_SHADE = linear((244, 247, 252)), linear((206, 218, 238))
SAND, ROPE, WOOD = linear((226, 206, 160)), linear((180, 146, 100)), linear((134, 98, 64))
GREENS = [linear((70, 112, 54)), linear((92, 132, 62)), linear((58, 98, 50))]


def place(name, mesh, at=(0, 0, 0), turn=0.0, scale=(1, 1, 1)):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler, o.scale = at, (0, 0, turn), scale
    scene.collection.objects.link(o)
    return o


def slab(s, a, b, width, low, high, side_mat, top_mat, tile=0.9, top_colour=(1, 1, 1)):
    """A textured wall or terrace run from a to b (on the ground plane): the wall picture on its
    sides, repeated every `tile` metres, and slate on its top."""
    a, b = Vector((*a, 0)), Vector((*b, 0))
    along = b - a
    length = along.length
    d = along.normalized()
    n = Vector((-d.y, d.x, 0)) * width / 2
    u = length / tile
    lo, hi = Vector((0, 0, low)), Vector((0, 0, high))
    sides = ((a - n, b - n), (b + n, a + n))
    for p, q in sides:
        s.face([p + lo, q + lo, q + hi, p + hi], side_mat, (1, 1, 1), [(0, 0), (u, 0), (u, 1), (0, 1)])
    for p, q in ((a + n, a - n), (b - n, b + n)):  # the ends
        k = width / tile
        s.face([p + lo, q + lo, q + hi, p + hi], side_mat, (1, 1, 1), [(0, 0), (k, 0), (k, 1), (0, 1)])
    s.face([a - n + hi, b - n + hi, b + n + hi, a + n + hi], top_mat, top_colour,
           [(0, 0.25), (length / 2.4, 0.25), (length / 2.4, 1), (0, 1)])


def fern(s, x, y, size=1.0, seed=0):
    """A small clump of fronds."""
    r = random.Random(seed)
    for k in range(r.randint(5, 7)):
        a = k * 1.1 + r.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * 0.045 * size
        base = Vector((x, y, 0.0))
        mid = base + out * 0.17 * size + Vector((0, 0, 0.17 * size))
        tip = base + out * 0.36 * size + Vector((0, 0, 0.1 * size))
        green = r.choice(GREENS)
        for tri in ((base, mid - side, mid + side), (mid - side, tip, mid + side)):
            s.face(list(tri), FERN, green)
            s.face(list(tri)[::-1], FERN, green)


centres = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
# Each field's pillar, field_0 to field_8. Lowered by about a quarter (#202) so the cliffs
# stand under the snowy ridge's peaks next door.
LOWER = 0.78
HEIGHTS = [5.5, 6.2, 5.0, 4.1, 4.7, 3.6, 2.2, 2.8, 1.7]
for i, (x, y) in enumerate(centres):
    e = bpy.data.objects.new(f"field_{i}", None)
    # The empties stay on the ground, as docs/import-format.md and tests/test_land_art.gd
    # require today; each carries its stack's height as an extra for #185 to read.
    e.location = (x, y, 0)
    e["field_height"] = HEIGHTS[i]
    scene.collection.objects.link(e)

# The ground: one painted picture, flat: turf fields and slate-slab paths.
g = Shape()
g.face([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], GROUND, (1, 1, 1), [(0, 0), (1, 0), (1, 1), (0, 1)])
place("ground", g.mesh("ground"))

nav = Shape()
for line in (-6, -2, 2, 6):
    lo, hi = max(-6, line - 0.4), min(6, line + 0.4)
    nav.face([(lo, -6, 0.01), (hi, -6, 0.01), (hi, 6, 0.01), (lo, 6, 0.01)], PLAIN, SLATE)
    nav.face([(-6, lo, 0.011), (6, lo, 0.011), (6, hi, 0.011), (-6, hi, 0.011)], PLAIN, SLATE)
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))

walls = Shape()
plants = Shape()
# --- The fields: each the turf top of its own slate pillar, at its own height ------
# The field empties carry these heights (docs/import-format.md, issue #185). Higher toward
# the falls in the north, never two neighbours alike. Rope bridges join neighbouring tops.
pillars = Shape()
HALF = 1.8  # a pillar top is 3.6 m across, so a mark's 3.4 m clear circle fits
for i, (cx, cy) in enumerate(centres):
    h = HEIGHTS[i]
    # Sides: real rock. A grid of the painted cliff whose points push in and out with
    # height and place (the same noise on both faces of a corner, so no cracks), flaring
    # wider toward the foot like a sea stack, with ledges where the strata step out.
    rows = max(3, int(h / 1.3))
    corners = [(-HALF, -HALF), (HALF, -HALF), (HALF, HALF), (-HALF, HALF)]
    cols = 4

    def rock(x, y, z, k_out):
        n = math.sin(x * 2.1 + z * 1.7 + i) * 0.5 + math.sin(y * 2.7 - z * 2.3 + i * 1.3) * 0.5
        strata = 0.12 * math.sin(z * 3.1 + i * 0.7)
        flare = 0.38 * (1 - z / h) ** 1.6
        return k_out * (0.1 + 0.16 * n + strata + flare)

    for k in range(4):
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        normal = Vector((by - ay, ax - bx, 0)).normalized()
        grid = []
        for r in range(rows + 1):
            z = -0.4 + (h + 0.4) * r / rows if r < rows else h
            line = []
            for c in range(cols + 1):
                t = c / cols
                x, y = cx + ax + (bx - ax) * t, cy + ay + (by - ay) * t
                if r == rows:
                    line.append(Vector((x, y, h)))
                    continue
                d = rock(x, y, z, 1.0)
                corner = Vector((0, 0, 0))
                if c in (0, cols):  # push corners out along both faces' normals, so they meet
                    other = Vector((ay - (corners[k - 1][1]), (corners[k - 1][0]) - ax, 0)).normalized() if c == 0 \
                        else Vector((corners[(k + 2) % 4][1] - by, bx - corners[(k + 2) % 4][0], 0)).normalized()
                    corner = other * d
                line.append(Vector((x, y, z)) + normal * d + corner)
            grid.append(line)
        for r in range(rows):
            for c in range(cols):
                u0, u1 = (i * 0.37 + k * 0.5 + c / cols) % 1.0, (i * 0.37 + k * 0.5 + c / cols) % 1.0 + 1 / cols
                v0, v1 = grid[r][c].z / 2.6 + 0.2, grid[r + 1][c].z / 2.6 + 0.2
                pillars.face([grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]], CLIFF, (1, 1, 1),
                             [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    # Top: this field's square of the painted ground, so its turf matches the picture.
    uv = lambda x, y: ((x + 6) / 12, (y + 6) / 12)
    top = [(cx - HALF, cy - HALF), (cx + HALF, cy - HALF), (cx + HALF, cy + HALF), (cx - HALF, cy + HALF)]
    pillars.face([(x, y, h) for x, y in top], GROUND, (1, 1, 1), [uv(x, y) for x, y in top])
    # A low slate kerb round the rim, broken where the bridges land.
    for k in range(4):
        turn = Matrix.Rotation(k * math.pi / 2, 3, "Z")
        for a, b in ((-HALF, -0.45), (0.45, HALF)):
            p = turn @ Vector((a, -HALF + 0.08, 0)) + Vector((cx, cy, 0))
            q = turn @ Vector((b, -HALF + 0.08, 0)) + Vector((cx, cy, 0))
            slab(walls, p.xy, q.xy, 0.16, h - 0.02, h + 0.16 + rng.uniform(-0.02, 0.03), WALL, SLATE_TOP, tile=0.6)
    for k in range(5):  # ferns and moss on the rim
        a = rng.uniform(0, 6.28)
        r = HALF - 0.25
        x, y = cx + max(-r, min(r, math.cos(a) * r * 1.5)), cy + max(-r, min(r, math.sin(a) * r * 1.5))
        fern(plants, x, y, rng.uniform(0.6, 1.0), seed=i * 10 + k)
    for j in range(2):  # moss hanging on the sides
        side = rng.choice(((HALF + 0.02, 0), (-HALF - 0.02, 0), (0, HALF + 0.02), (0, -HALF - 0.02)))
        along = rng.uniform(-1.4, 1.4)
        x = cx + (side[0] if side[0] else along)
        y = cy + (side[1] if side[1] else along)
        blob(pillars, (x, y, h * rng.uniform(0.3, 0.9)), rng.uniform(0.15, 0.28), PLAIN, rng.choice(GREENS), 0.8,
             seed=600 + i * 5 + j, rough=0.3)
place("field_pillars", pillars.mesh("field_pillars"))
place("field_kerbs", walls.mesh("field_kerbs"))

bridges = Shape()


def swinging(s, start, a, b):
    """Hand the faces added since `start` to the rope material, each corner's u set to
    how far it may swing: nothing at the anchored ends, most in the middle."""
    a, b = Vector(a), Vector(b)
    span = b - a
    for fi in range(len(s.faces)):
        if fi < start:
            continue
        s.mats[fi] = ROPES
        weights = []
        for vi in s.faces[fi]:
            t = max(0.0, min(1.0, (Vector(s.verts[vi]) - a).dot(span) / span.length_squared))
            weights.append((math.sin(math.pi * t), 0))
        s.uvs[fi] = weights


def rope_bridge(s, a, b, sag=0.35):
    """Planks hung on two hand ropes from a to b, sagging in the middle."""
    a, b = Vector(a), Vector(b)
    n = max(6, int((b - a).length / 0.22))
    d = (b - a).normalized()
    side = Vector((-d.y, d.x, 0)).normalized() * 0.3
    for k in range(n):
        t = (k + 0.5) / n
        p = a.lerp(b, t) - Vector((0, 0, sag * math.sin(math.pi * t)))
        turn = Matrix.Rotation(math.atan2(d.y, d.x), 3, "Z")
        box(s, p, (0.13, 0.56, 0.035), PLAIN, tuple(c * rng.uniform(0.85, 1.15) for c in WOOD), turn, 0.008, rng)
    for sd in (-1, 1):
        pts = [a.lerp(b, k / 8) + side * sd + Vector((0, 0, 0.55 - (sag - 0.1) * math.sin(math.pi * k / 8))) for k in range(9)]
        for p, q in zip(pts, pts[1:]):
            tube(s, p, q, 0.016, 0.016, 3, PLAIN, ROPE)
        for end in (a, b):
            tube(s, end + side * sd, end + side * sd + Vector((0, 0, 0.62)), 0.04, 0.035, 5, PLAIN, WOOD)


for i, (cx, cy) in enumerate(centres):
    for j, (dx, dy) in ((i + 1, (1, 0)), (i + 3, (0, -1))):
        if j > 8 or (dx and i % 3 == 2):
            continue
        a = (cx + dx * (HALF - 0.1), cy + dy * (HALF - 0.1), HEIGHTS[i] + 0.02)
        b = (cx + dx * (4 - HALF + 0.1), cy + dy * (4 - HALF + 0.1), HEIGHTS[j] + 0.02)
        start = len(bridges.faces)
        rope_bridge(bridges, a, b)
        swinging(bridges, start, a, b)
place("rope_bridges", bridges.mesh("rope_bridges"))

# --- North: the land rises in slate terraces to the cliff, the pool and the fall --
north = Shape()
steps = [(6.0, 7.1, 0.55), (7.1, 8.2, 1.15), (8.2, 10.4, 1.8)]  # y from, y to, height of the step
for k, (y0, y1, z) in enumerate(steps):
    # The terrace's grassy top and its stone face, broken by a stair up the middle lane.
    north.face([(-6, y0, z), (7.2, y0, z), (7.2, y1, z), (-6, y1, z)], PLAIN, TURF if k % 2 else TURF_DARK)
    for a, b in ((-6.0, -0.55), (0.55, 7.2)):
        slab(north, (a, y0 + 0.12), (b, y0 + 0.12), 0.26, -0.02 if k == 0 else steps[k - 1][2], z + 0.06, WALL,
             SLATE_TOP, tile=0.8)
    for j in range(4):  # the stair in the middle lane
        zz = (steps[k - 1][2] if k else 0) + (z - (steps[k - 1][2] if k else 0)) * (j + 1) / 4
        yy = y0 - 0.2 + j * 0.12
        box(north, (0, yy, zz / 2), (1.0, 0.16, zz), PLAIN, SLATE, jitter=0.015, rng=rng)
    for j in range(16):
        fern(plants, rng.uniform(-5.8, 6.8), y0 + rng.uniform(0.35, 0.9), rng.uniform(0.8, 1.3), seed=500 + k * 20 + j)
place("terraces", north.mesh("terraces"))

# The pool on the top terrace, and the slate cliff behind it.
pool = Shape()
PX, PY, PZ = 2.4, 9.25, 1.8
disc(pool, (PX, PY, PZ + 0.02), 2.0, 0.95, WATER, POOL, 32, 0.04, 2)
disc(pool, (PX + 0.2, PY + 0.25, PZ + 0.03), 1.1, 0.5, WATER, POOL_DEEP, 24, 0.08, 5)
for i in range(26):  # a rim of wet slate stones
    a = 2 * math.pi * i / 26
    blob(pool, (PX + math.cos(a) * 2.05, PY + math.sin(a) * 1.0, PZ - 0.05), rng.uniform(0.16, 0.26), PLAIN,
         SLATE_WET if math.sin(a) > 0 else SLATE, 0.55, seed=700 + i, rough=0.2)
place("pool", pool.mesh("pool"))

cliff = Shape()
CY, TOP = 10.4, 9.0
LIPZ = TOP * 0.82  # where the river leaves the notch
for i in range(12):  # broad slate columns, each a little different, rising behind the pool
    x0 = -4.4 + i * 1.0 + rng.uniform(-0.1, 0.1)
    top = TOP * rng.uniform(0.86, 1.05) if not 1.2 < x0 < 3.3 else LIPZ  # a notch the river cuts
    if i < 2:
        top = 7.0 + 0.5 * i  # the west shoulder the rope bridge lands on
    jut = rng.uniform(-0.25, 0.3)
    u0 = (i % 2) * 0.5 + rng.uniform(0, 0.02)
    v = (top - PZ) / 2.6  # the painted cliff, about 2.6 m to a repeat
    y0, y1 = CY - 0.05 + jut, CY + 1.25 + jut
    sides = [((x0, y0), (x0 + 1.06, y0)), ((x0 + 1.06, y0), (x0 + 1.06, y1)), ((x0, y1), (x0, y0))]
    for (ax, ay), (bx, by) in sides:
        cliff.face([(ax, ay, PZ - 0.1), (bx, by, PZ - 0.1), (bx, by, top), (ax, ay, top)], CLIFF, (1, 1, 1),
                   [(u0, 0), (u0 + 0.5, 0), (u0 + 0.5, v), (u0, v)])
    cliff.face([(x0, CY - 0.05 + jut, top + PZ * 0), (x0 + 1.06, CY - 0.05 + jut, top),
                (x0 + 1.06, CY + 1.25 + jut, top), (x0, CY + 1.25 + jut, top)], PLAIN, TURF)
place("cliff", cliff.mesh("cliff"))

# The Bright Fall, shaped like a real one: the river runs out of a notch in the cliff,
# arcs out from the lip, crashes onto a rock shelf halfway down and breaks into uneven
# strands with ragged edges, which fan out into the pool. Each strand's u runs 0 to 1
# across it, so the shader can feather its edges; v follows height, so all of it scrolls
# as one body of water.
fall = Shape()
MID = PZ + (LIPZ - PZ) * 0.5  # the shelf
LIPY = CY - 0.05


def strand(centre, width, z_top, z_bottom, y_top, throw, rows, seed, fan=0.0):
    """One falling sheet: thrown out by `throw` metres as it drops, edges wavering."""
    r = random.Random(seed)
    phase = r.uniform(0, 6.28)
    pts = []
    for k in range(rows + 1):
        t = k / rows
        z = z_top + (z_bottom - z_top) * t
        y = y_top - throw * math.sqrt(t)  # out fast at the top, then straight down
        w = width * (1 + 0.6 * fan * t) * (1 + 0.06 * math.sin(k * 0.9 + phase))
        x = centre + 0.04 * math.sin(k * 0.7 + phase) + fan * 0.5 * t * (1 if centre > PX else -1)
        pts.append((x, y, z, w))
    for k in range(rows):
        (x0, y0, z0, w0), (x1, y1, z1, w1) = pts[k], pts[k + 1]
        for c in range(2):
            u0, u1 = c / 2, (c + 1) / 2
            quad = [(x0 - w0 / 2 + w0 * u0, y0, z0), (x1 - w1 / 2 + w1 * u0, y1, z1),
                    (x1 - w1 / 2 + w1 * u1, y1, z1), (x0 - w0 / 2 + w0 * u1, y0, z0)]
            fall.face(quad, FALL, (1, 1, 1), [(u0, z0 / 3), (u0, z1 / 3), (u1, z1 / 3), (u1, z0 / 3)])


# The river on the cliff top, running to the lip.
for c in range(2):
    u0, u1 = c / 2, (c + 1) / 2
    x0, x1 = PX - 0.75 + 1.5 * u0, PX - 0.75 + 1.5 * u1
    fall.face([(x0, CY + 1.3, LIPZ + 0.05), (x0, LIPY, LIPZ + 0.02), (x1, LIPY, LIPZ + 0.02), (x1, CY + 1.3, LIPZ + 0.05)],
              WATER, POOL)
strand(PX, 1.5, LIPZ + 0.02, MID + 0.1, LIPY, 0.75, 12, 41)            # the upper drop, arcing out
for i in range(6):  # the shelf: rounded wet slate jutting out halfway down, white with foam
    x = PX - 1.0 + i * 0.4
    blob(fall, (x, LIPY - 0.7, MID - 0.25 + rng.uniform(-0.08, 0.08)), rng.uniform(0.38, 0.5), PLAIN,
         rng.choice([SLATE_WET, SLATE]), 0.6, seed=860 + i, rough=0.3)
for i in range(9):
    blob(fall, (PX + rng.uniform(-0.9, 0.9), LIPY - 0.75 + rng.uniform(-0.3, 0.2), MID + 0.05), rng.uniform(0.14, 0.24),
         PLAIN, FOAM, 0.5, seed=880 + i, rough=0.2)
strand(PX - 0.5, 0.7, MID + 0.05, PZ + 0.02, LIPY - 1.1, 0.35, 6, 42, fan=0.3)    # the lower strands
strand(PX + 0.38, 0.5, MID + 0.05, PZ + 0.02, LIPY - 1.15, 0.3, 6, 43, fan=0.4)
strand(PX + 1.05, 0.16, MID - 0.1, PZ + 0.02, LIPY - 0.95, 0.15, 5, 44)            # a thin side trickle
for i in range(16):  # churned white water where it lands
    a = rng.uniform(0, 6.28)
    d = rng.uniform(0.0, 0.9)
    blob(fall, (PX + math.cos(a) * d * 1.3, LIPY - 1.6 + math.sin(a) * d * 0.6, PZ - 0.04), rng.uniform(0.14, 0.3),
         PLAIN, FOAM, 0.45, seed=900 + i, rough=0.15)
place("bright_fall", fall.mesh("bright_fall"))

# The rainbow standing in the spray: one arc card facing the play view, v across the bands
# (0 inside, 1 outside), u along the arc; the game paints and fades it.
bow = Shape()
BOW_C = Vector((PX + 0.3, LIPY - 2.0, PZ + 4.0))  # high in the spray, above the stack tops
for k in range(20):
    a0, a1 = math.radians(20 + 140 * k / 20), math.radians(20 + 140 * (k + 1) / 20)
    pts = []
    for a in (a0, a1):
        for r in (2.9, 3.5):
            pts.append(BOW_C + Vector((math.cos(a) * r, -0.25 * math.sin(a), math.sin(a) * r)))
    bow.face([pts[0], pts[2], pts[3], pts[1]], RAINBOW, (1, 1, 1),
             [(k / 20, 0), ((k + 1) / 20, 0), ((k + 1) / 20, 1), (k / 20, 1)])
place("rainbow", bow.mesh("rainbow"))

# --- East: the world's edge. A slate lip, a rope rail, a sheer drop, and the pool's
# overflow running along the edge and spilling over it in thin falls.
east = Shape()
EX = 7.2
east.face([(6, -6.0, 0), (EX, -6.0, 0), (EX, 6, 0), (6, 6, 0)], PLAIN, TURF_DARK)
for i, y in enumerate((-5.9, -4.0, -2.0, 0.0, 2.0, 4.0, 5.9)):  # rope rail posts
    tube(east, (6.95, y, 0), (6.95, y, 0.7), 0.05, 0.04, 6, PLAIN, WOOD)
    if i:
        prev = (-5.9, -4.0, -2.0, 0.0, 2.0, 4.0, 5.9)[i - 1]
        pts = [Vector((6.95, prev + (y - prev) * k / 6, 0.62 - 0.12 * math.sin(math.pi * k / 6))) for k in range(7)]
        for p, q in zip(pts, pts[1:]):
            tube(east, p, q, 0.016, 0.016, 3, PLAIN, ROPE)
place("east_edge", east.mesh("east_edge"))

stream = Shape()
path = [(4.3, 9.0, PZ), (6.5, 8.7, PZ), (6.55, 8.25, PZ), (6.55, 8.15, 1.15), (6.55, 7.15, 1.15), (6.55, 7.05, 0.55),
        (6.5, 6.15, 0.55), (6.5, 6.05, 0.0), (6.55, 1.0, 0.0), (6.45, -3.0, 0.0), (6.45, -5.6, 0.0), (6.3, -6.25, 0.0), (5.3, -6.3, 0.0)]
for (x0, y0, z0), (x1, y1, z1) in zip(path, path[1:]):
    d = Vector((x1 - x0, y1 - y0, 0)).normalized()
    n = Vector((-d.y, d.x, 0)) * 0.32
    a, b = Vector((x0, y0, z0 + 0.03)), Vector((x1, y1, z1 + 0.03))
    if z0 > z1 + 0.2:  # a little fall over each terrace's edge
        stream.face([a - n, b - n, b + n, a + n], FALL, (1, 1, 1), [(0, 1), (0, 0.6), (1, 0.6), (1, 1)])
    else:
        stream.face([a - n, b - n, b + n, a + n], WATER, POOL)
cove_fall = [(5.3, -6.3, 0.0), (5.3, -6.5, -0.2), (5.25, -6.7, -0.8), (5.2, -6.85, -1.5), (5.15, -7.0, -2.2)]
for r, ((x0, y0, z0), (x1, y1, z1)) in enumerate(zip(cove_fall, cove_fall[1:])):  # down into the cove
    w0, w1 = 0.32 + 0.05 * r, 0.37 + 0.05 * r
    stream.face([(x0 - w0, y0, z0), (x1 - w1, y1, z1), (x1 + w1, y1, z1), (x0 + w0, y0, z0)], FALL, (1, 1, 1),
                [(0.1, 1 - r * 0.25), (0.1, 0.75 - r * 0.25), (0.9, 0.75 - r * 0.25), (0.9, 1 - r * 0.25)])
for i in range(8):  # the slate ledge it pours over, and foam where it lands
    box(stream, (5.3 + rng.uniform(-0.8, 0.8), -6.6 - i * 0.08, -0.5 - i * 0.22), (0.5, 0.35, 0.4), PLAIN,
        SLATE_WET, jitter=0.06, rng=rng)
for i in range(6):
    blob(stream, (5.15 + rng.uniform(-0.5, 0.5), -7.1 + rng.uniform(-0.15, 0.15), -2.3), rng.uniform(0.15, 0.25),
         PLAIN, FOAM, 0.45, seed=1100 + i, rough=0.15)
for y in (3.2, -1.8):  # thin falls coming down the eastern crags, feeding the stream
    top = Vector((9.0, y, 4.6 * LOWER))
    pts = [top, Vector((8.4, y, 3.0 * LOWER)), Vector((7.9, y, 1.6 * LOWER)), Vector((7.4, y, 0.5 * LOWER)),
           Vector((6.9, y, 0.04))]
    for r, (p, q) in enumerate(zip(pts, pts[1:])):
        w0, w1 = 0.16 + 0.04 * r, 0.2 + 0.04 * r
        stream.face([p + Vector((0, -w0, 0)), q + Vector((0, -w1, 0)), q + Vector((0, w1, 0)), p + Vector((0, w0, 0))],
                    FALL, (1, 1, 1), [(0.3, 1 - r * 0.25), (0.3, 0.75 - r * 0.25), (0.7, 0.75 - r * 0.25), (0.7, 1 - r * 0.25)])
    for i in range(4):
        blob(stream, (6.95 + rng.uniform(-0.2, 0.2), y + rng.uniform(-0.35, 0.35), -0.02), rng.uniform(0.12, 0.2),
             PLAIN, FOAM, 0.45, seed=int(1150 + y * 10 + i), rough=0.15)
for i in range(30):  # stones along the stream
    y = rng.uniform(-7.0, 6.0)
    blob(stream, (6.5 + rng.choice((-0.38, 0.38)), y, -0.02), rng.uniform(0.08, 0.16), PLAIN, SLATE_WET, 0.5,
         seed=1000 + i, rough=0.2)
place("stream", stream.mesh("stream"))

# --- Beyond the right (east) edge: the land does not stop at the board. Mossy slate
# ground runs on to a wall of slate crags, the same cliff as the north rim wrapping round
# the corner, with thin falls coming down into the stream.
beyond = Shape()
for x0, y0, x1, y1 in ((7.2, -6.0, 13.0, 12.6), (6.0, 6.0, 7.2, 12.6)):
    beyond.face([(x0, y0, -0.02), (x1, y0, -0.02), (x1, y1, -0.02), (x0, y1, -0.02)], PLAIN, TURF_DARK)
for i in range(10):  # slate boulders and moss on the slope
    x, y = rng.uniform(7.4, 9.6), rng.uniform(-5.8, 10.0)
    blob(beyond, (x, y, -0.05), rng.uniform(0.25, 0.55), PLAIN,
         rng.choice([SLATE, SLATE_DARK, SLATE_WET, GREENS[0]]), 0.6, seed=1700 + i, rough=0.3)
for i in range(14):
    fern(plants, rng.uniform(7.3, 9.4), rng.uniform(-5.8, 9.8), rng.uniform(0.8, 1.3), seed=1800 + i)
crags = Shape()
y = -6.6
k = 0
while y < 12.0:  # columns of painted cliff, taller toward the north-east corner
    w = rng.uniform(0.9, 1.4)
    x0 = 9.6 + rng.uniform(-0.3, 0.5)
    top = (3.2 + 3.4 * max(0.0, (y + 6.0) / 18.0) + rng.uniform(-0.6, 0.8)) * LOWER
    corners = [(x0, y), (x0, y + w), (x0 + 1.6, y + w), (x0 + 1.6, y)]
    u0 = (k * 0.31) % 1.0
    v = (top + 0.2) / 2.6
    for (ax, ay), (bx, by) in zip(corners, corners[1:]):
        crags.face([(ax, ay, -0.2), (bx, by, -0.2), (bx, by, top), (ax, ay, top)], CLIFF, (1, 1, 1),
                   [(u0, 0), (u0 + 0.4, 0), (u0 + 0.4, v), (u0, v)])
    crags.face([(x0, y, top), (x0 + 1.6, y, top), (x0 + 1.6, y + w, top), (x0, y + w, top)], PLAIN,
               rng.choice([TURF, TURF_DARK]))
    y += w * rng.uniform(0.8, 0.95)
    k += 1
x = 7.4
while x < 10.0:  # the north cliff's columns carried round the corner
    w = rng.uniform(0.9, 1.3)
    top = (6.4 + rng.uniform(-0.5, 0.8)) * LOWER
    corners = [(x, CY - 0.05), (x + w, CY - 0.05), (x + w, CY + 1.25)]
    for (ax, ay), (bx, by) in zip(corners, corners[1:]):
        crags.face([(ax, ay, PZ - 0.2), (bx, by, PZ - 0.2), (bx, by, top), (ax, ay, top)], CLIFF, (1, 1, 1),
                   [(0, 0), (0.4, 0), (0.4, top / 2.6), (0, top / 2.6)])
    crags.face([(x, CY - 0.05, top), (x + w, CY - 0.05, top), (x + w, CY + 1.25, top), (x, CY + 1.25, top)], PLAIN, TURF)
    x += w * 0.9
place("east_crags", crags.mesh("east_crags"))
place("beyond_east", beyond.mesh("beyond_east"))

# --- West: the border with the snowy ridge. Snow breaks up into patches over wet
# slate and moss, reaching 1.2 m over the ridge's edge, short of its fields.
west = Shape()
for i in range(40):
    y = rng.uniform(-6.0, 5.9)
    reach = rng.random() ** 1.6  # thick over the ridge, a few patches on our west lane
    x = -6.0 + 0.45 * reach - 1.1 * (1 - reach) ** 2
    size = (0.32 - 0.2 * reach) * rng.uniform(0.7, 1.2)
    blob(west, (x, y, -0.02), size, PLAIN, SNOW if i % 3 else SNOW_SHADE, 0.3, seed=1200 + i, rough=0.3)
for i in range(40):  # wet slate and moss where the snow has gone, on the west lane
    x, y = -6.0 + rng.uniform(0.1, 0.32), rng.uniform(-5.8, 5.8)
    blob(west, (x, y, -0.03), rng.uniform(0.1, 0.22), PLAIN, rng.choice([SLATE_WET, GREENS[0], GREENS[2]]), 0.35,
         seed=1400 + i, rough=0.25)
place("border_snowy_ridge", west.mesh("border_snowy_ridge"))

# The high pass over the north-west corner: a slate peak on each side and the long rope bridge.
pass_ = Shape()


# The snowy ridge's own peaks stand just west of here (built in snowy_ridge_land.py); the bridge
# leaves the shoulder of its tallest one and crosses the gorge to the cliff's low west shoulder.
bridge_a, bridge_b = Vector((-6.9, 11.0, 6.8)), Vector((-4.2, 11.0, 7.0))
planks = 22
for k in range(planks):
    t = (k + 0.5) / planks
    p = bridge_a.lerp(bridge_b, t) - Vector((0, 0, 0.55 * math.sin(math.pi * t)))
    box(pass_, p, (0.12, 0.6, 0.04), PLAIN, tuple(c * rng.uniform(0.85, 1.15) for c in WOOD), jitter=0.01, rng=rng)
for side in (-0.32, 0.32):
    for lift in (0.0, 0.55):
        pts = [bridge_a.lerp(bridge_b, k / 10) + Vector((0, side, lift - 0.5 * math.sin(math.pi * k / 10))) for k in range(11)]
        for p, q in zip(pts, pts[1:]):
            tube(pass_, p, q, 0.02, 0.02, 3, PLAIN, ROPE)
for end in (bridge_a, bridge_b):
    for side in (-0.34, 0.34):
        tube(pass_, end + Vector((0, side, -0.2)), end + Vector((0, side, 0.75)), 0.05, 0.045, 6, PLAIN, WOOD)
swinging(pass_, 0, bridge_a, bridge_b)
place("high_pass", pass_.mesh("high_pass"))

# --- South: the border with the pirate cove. Sand drifts up from the cove over the
# slate, with a few small palms, reaching 1.2 m over the cove's edge.
south = Shape()
for i in range(44):
    x = rng.uniform(-6.0, 6.0)
    reach = rng.random() ** 1.6
    y = -6.0 + 0.4 * reach - 1.1 * (1 - reach) ** 2
    blob(south, (x, y, -0.03), (0.3 - 0.18 * reach) * rng.uniform(0.7, 1.2), PLAIN,
         tuple(c * rng.uniform(0.9, 1.05) for c in SAND), 0.25, seed=1600 + i, rough=0.25)
place("border_pirate_cove", south.mesh("border_pirate_cove"))

palms = Shape()


def palm(s, x, y, height, seed):
    r = random.Random(seed)
    lean = Vector((r.uniform(-0.4, 0.4), r.uniform(-0.5, -0.1), 0))
    pts = [Vector((x, y, 0)) + lean * (k / 5) ** 2 + Vector((0, 0, height * k / 5)) for k in range(6)]
    for p, q in zip(pts, pts[1:]):
        tube(s, p, q, 0.07, 0.055, 6, PLAIN, linear((132, 104, 72)))
    top = pts[-1]
    for k in range(7):
        a = 2 * math.pi * k / 7 + r.uniform(-0.2, 0.2)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * 0.13
        mid = top + out * 0.42 + Vector((0, 0, 0.08))
        tip = top + out * 0.85 - Vector((0, 0, 0.28))
        for tri in ((top, mid - side, mid + side), (mid - side, tip, mid + side)):
            s.face(list(tri), PALM, GREENS[k % 3])
            s.face(list(tri)[::-1], PALM, GREENS[k % 3])


# As tall as the pirate cove's palms just south of them (#202: one scale, villagers 1 m).
# The east one stands far enough from the cove's north-east field that its crown stays
# off it, so the play view still frames that field at its own height.
for i, (x, y, h) in enumerate(((-5.0, -7.0, 2.5), (-0.9, -7.1, 2.2), (5.4, -6.95, 2.8))):
    palm(palms, x, y, h, 60 + i)
place("palms", palms.mesh("palms"))

place("plants", plants.mesh("plants"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/cliff_falls")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/cliff_falls.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/cliff_falls/cliff_falls.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# Previews: the play view's slant, the view from straight above, and a low painting view.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.36, 0.6, 0.92, 1)
bg.inputs["Strength"].default_value = 0.8
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1.0, 0.96, 0.9), 0.02
sun.rotation_euler = (math.radians(40), 0, math.radians(30))  # high midday sun
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 36),
                                     ("painting", 70, (1600, 912), 2.4, 26)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 15.5, 62 if name == "slant" else 36
    if name == "top":
        camera.location = (0.6, 1.8, 30)
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/cliff_falls_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
