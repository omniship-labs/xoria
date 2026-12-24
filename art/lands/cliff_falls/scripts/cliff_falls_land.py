"""Build the cliff falls land to docs/import-format.md.

    Blender -b -P art/lands/cliff_falls/scripts/cliff_falls_land.py

Needs the textures from cliff_falls_textures.py. Writes models/cliff_falls.blend,
assets/art/cliff_falls/cliff_falls.glb and previews in renders/.

The nine fields are cliff-top meadows on slate stacks, each worn to its own shape, with every
tuft, flower and stone modelled (decision, 22 Dec: they must look grown, not printed). The land
rises above them: past the north edge, slate terraces step up to the cliff and the Bright Fall,
which drops into a turquoise pool on the top terrace. The east edge is the world's edge,
a sheer drop with thin falls spilling over. West, snow from the ridge breaks up into wet
slate and moss under the high pass and its rope bridge; south, sand and palms from the cove.

Every colour and the ground, wall, cliff and fall pictures go through the shared palette
(art/tools/palette.py); the slate picture stays as it is, since the marks share it. Rounded
things shade smooth (kit.Shape); the stacks, terraces, cliff and crags keep their facets, and the
water and the border patches stay as they were, to keep the land within its triangle budget.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
import cliff_falls_plan as plan  # noqa: E402
from kit import Shape, blob, box, disc, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
sys.path.insert(0, os.path.join(repo, "art/tools"))
import palette  # noqa: E402

LAND = "cliff_falls"
art = os.path.join(repo, "art/lands/cliff_falls")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(28)


def linear(rgb):
    """Every colour picked in this script, pulled onto the shared palette."""
    return palette.linear(palette.grade(rgb, LAND))


# The land's own pictures, graded onto the palette; the .glb carries the graded copies.
GRADED = ("ground", "wall", "cliff", "fall")
os.makedirs(os.path.join(tex, "graded"), exist_ok=True)
for name in GRADED:
    palette.grade_image(os.path.join(tex, f"{name}.png"), os.path.join(tex, f"graded/{name}.png"), LAND)
graded = os.path.join(tex, "graded")
GROUND = material("ground", os.path.join(graded, "ground.png"))
WALL = material("wall", os.path.join(graded, "wall.png"))
SLATE_TOP = material("slate", os.path.join(tex, "slate.png"))
PLAIN = material("plain-vcol")
FERN = material("fern-vcol")  # the game sways these in the wind
MEADOW = material("meadow-vcol")  # the fields' plants: u holds each corner's height, for the wind
PALM = material("needles-vcol")
WATER = material("water-vcol")
ROPES = material("rope-vcol")  # bridges: the game swings them in the gusts
RAINBOW = material("rainbow")  # the game paints the bands and fades it
FALL = material("fall", os.path.join(graded, "fall.png"))  # the game scrolls it downward
CLIFF = material("cliff", os.path.join(graded, "cliff.png"))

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


centres = plan.CENTRES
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

plants = Shape()
# --- The fields: each the turf top of its own slate pillar, at its own height ------
# The field empties carry these heights (docs/import-format.md, issue #185). Higher toward
# the falls in the north, never two neighbours alike. Rope bridges join neighbouring tops.
pillars = Shape()
HALF = plan.HALF
for i, (cx, cy) in enumerate(centres):
    h = HEIGHTS[i]
    # Sides: real rock. A grid of the painted cliff whose points push in and out with
    # height and place (the same noise on both faces of a corner, so no cracks), flaring
    # wider toward the foot like a sea stack, with ledges where the strata step out.
    rows = max(3, int(h / 1.3))
    corners = [(-HALF, -HALF), (HALF, -HALF), (HALF, HALF), (-HALF, HALF)]
    cols = plan.SEGMENTS
    rim = plan.rim(i)

    def rock(x, y, z, k_out):
        n = math.sin(x * 2.1 + z * 1.7 + i) * 0.5 + math.sin(y * 2.7 - z * 2.3 + i * 1.3) * 0.5
        strata = 0.12 * math.sin(z * 3.1 + i * 0.7)
        flare = 0.38 * (1 - z / h) ** 1.6
        return k_out * (0.1 + 0.16 * n + strata + flare)

    for k in range(4):
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        normal = Vector((by - ay, ax - bx, 0)).normalized()
        grid = []
        # The rows of rock, then the brow just under the rim, then the rim itself.
        heights = [-0.4 + (h + 0.4) * r / rows for r in range(rows)] + [h - 0.2, h]
        for r, z in enumerate(heights):
            line = []
            for c in range(cols + 1):
                t = c / cols
                x, y = cx + ax + (bx - ax) * t, cy + ay + (by - ay) * t
                if r >= rows:
                    rx, ry = rim[(k * cols + c) % len(rim)]
                    out = 1.0 if r > rows else 1.015 + 0.02 * math.sin(5 * x + 3 * y + i)
                    line.append(Vector((cx + rx * out, cy + ry * out, z)))
                    continue
                d = rock(x, y, z, 1.0)
                corner = Vector((0, 0, 0))
                if c in (0, cols):  # push corners out along both faces' normals, so they meet
                    other = Vector((ay - (corners[k - 1][1]), (corners[k - 1][0]) - ax, 0)).normalized() if c == 0 \
                        else Vector((corners[(k + 2) % 4][1] - by, bx - corners[(k + 2) % 4][0], 0)).normalized()
                    corner = other * d
                line.append(Vector((x, y, z)) + normal * d + corner)
            grid.append(line)
        for r in range(rows + 1):
            for c in range(cols):
                u0, u1 = (i * 0.37 + k * 0.5 + c / cols) % 1.0, (i * 0.37 + k * 0.5 + c / cols) % 1.0 + 1 / cols
                v0, v1 = grid[r][c].z / 2.6 + 0.2, grid[r + 1][c].z / 2.6 + 0.2
                pillars.face([grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]], CLIFF, (1, 1, 1),
                             [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    for _ in range(18):  # keeps everything placed after the fields where it was
        rng.random()
    for j in range(2):  # moss hanging on the sides
        side = rng.choice(((HALF + 0.02, 0), (-HALF - 0.02, 0), (0, HALF + 0.02), (0, -HALF - 0.02)))
        along = rng.uniform(-1.4, 1.4)
        x = cx + (side[0] if side[0] else along)
        y = cy + (side[1] if side[1] else along)
        blob(pillars, (x, y, h * rng.uniform(0.3, 0.9)), rng.uniform(0.15, 0.28), PLAIN, rng.choice(GREENS), 0.8,
             seed=600 + i * 5 + j, rough=0.3)
place("field_pillars", pillars.mesh("field_pillars", soft=False))


# --- The meadows on the stack tops. ------------------------------------------------------------
def turf_height(i, dx, dy):
    """The turf above the stack's height at (dx, dy) from the field's middle: level where the mark
    lies, then uneven hummocks, back to the rock at the rim."""
    d = math.hypot(dx, dy)
    x, y = dx / HALF, dy / HALF
    m = max(abs(x), abs(y))
    k = min(1.0, max(0.0, (d - plan.MARK) / 0.3))
    hummock = 0.06 + 0.05 * math.sin(4.1 * dx + 2.3 * i) * math.cos(3.7 * dy - i) + 0.02 * math.sin(9 * dx + 7 * dy)
    dip = -0.012 * (1 + math.sin(3.3 * dx + i) * math.sin(2.9 * dy + 2 * i))
    return (hummock * k + dip * (1 - k)) * min(1.0, max(0.0, (1.0 - m) / 0.14))


def top_mesh():
    """All nine tops as one smooth mesh on the ground picture."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    n = plan.SEGMENTS * 2
    for i, (cx, cy) in enumerate(centres):
        rim, grid = plan.rim(i), {}
        for a in range(n + 1):
            for b in range(n + 1):
                s_, t_ = a / plan.SEGMENTS - 1, b / plan.SEGMENTS - 1
                m = max(abs(s_), abs(t_))
                if m == 0:
                    x = y = 0.0
                else:  # the same straight pieces as the rock's rim, so no gap opens between them
                    p, q = s_ / m, t_ / m
                    side, along = (0, (p + 1) / 2) if q == -1 else (1, (q + 1) / 2) if p == 1 else \
                        (2, (1 - p) / 2) if q == 1 else (3, (1 - q) / 2)
                    at = along * plan.SEGMENTS
                    c = min(int(at), plan.SEGMENTS - 1)
                    p0, p1 = rim[(side * plan.SEGMENTS + c) % len(rim)], rim[(side * plan.SEGMENTS + c + 1) % len(rim)]
                    x, y = (m * (u + (v - u) * (at - c)) for u, v in zip(p0, p1))
                z = turf_height(i, x, y) if m < 1 else 0.0
                grid[a, b] = bm.verts.new((cx + x, cy + y, HEIGHTS[i] + z))
        for a in range(n):
            for b in range(n):
                f = bm.faces.new((grid[a, b], grid[a + 1, b], grid[a + 1, b + 1], grid[a, b + 1]))
                f.smooth = True
                for loop in f.loops:
                    loop[uv].uv = ((loop.vert.co.x + 6) / 12, (loop.vert.co.y + 6) / 12)
    me = bpy.data.meshes.new("field_turf")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(GROUND)
    return me


place("field_turf", top_mesh())


class Meadow:
    """Blades, leaves and petals with a colour per corner, pale to the tip, and normals that lean
    to the sky so they take the light softly. Each corner's u is its height above its own foot in
    metres: the stacks stand at many heights, and the wind must bend a tuft by the tuft's height."""

    def __init__(self):
        self.verts, self.cols, self.lifts, self.normals, self.faces = [], [], [], [], []

    def add(self, points, colours, lifts, normal):
        first = len(self.verts)
        self.verts += [tuple(p) for p in points]
        self.cols += colours
        self.lifts += lifts
        n = (Vector(normal) + Vector((0, 0, 1.1))).normalized()
        self.normals += [tuple(n)] * len(points)
        a, b, c = (Vector(p) for p in points[:3])
        ring = list(range(first, first + len(points)))
        self.faces.append(ring if (b - a).cross(c - a).z >= 0 else ring[::-1])  # face the sky

    def blade(self, foot, top, width, dark, light, r):
        a = r.uniform(0, math.pi)
        w = Vector((math.cos(a), math.sin(a), 0)) * width / 2
        foot, top = Vector(foot), Vector(top)
        self.add([foot - w, foot + w, top], [dark, dark, light], [0, 0, abs(top.z - foot.z)], (top - foot).normalized() * 0.6)

    def flower(self, foot, height, size, petal, stalk, r):
        """A stalk and a five-cornered head tipped a little toward the sun."""
        foot = Vector(foot)
        head = foot + Vector((r.gauss(0, 0.02), r.gauss(0, 0.02), height))
        self.blade(foot, head, 0.014, stalk, stalk, r)
        tip, turn = Vector((r.gauss(0, 0.25), r.gauss(-0.2, 0.2), 1)).normalized(), r.uniform(0, 6.28)
        x = tip.orthogonal().normalized()
        y = tip.cross(x)
        pts = [head + (x * math.cos(turn + k * 1.2566) + y * math.sin(turn + k * 1.2566)) * size for k in range(5)]
        self.add(pts, [petal] * 5, [height] * 5, tip)

    def frond(self, foot, turn, length, dark, light):
        """A fern frond: a tapering leaf that arches up and over."""
        out, side = Vector((math.cos(turn), math.sin(turn), 0)), Vector((-math.sin(turn), math.cos(turn), 0))
        foot = Vector(foot)
        spine = [(0.0, 0.0, 0.0), (0.4, 0.42, 0.13), (0.75, 0.46, 0.1), (1.0, 0.3, 0.0)]
        pts = [(foot + out * length * d + Vector((0, 0, length * u)), length * w, length * u, k / 3)
               for k, (d, u, w) in enumerate(spine)]
        for (p, w0, l0, k0), (q, w1, l1, k1) in zip(pts, pts[1:]):
            c0, c1 = (tuple(a + (b - a) * k for a, b in zip(dark, light)) for k in (k0, k1))
            for sd in (-1, 1):
                ring = [p, p + side * w0 * sd, q + side * w1 * sd, q] if w0 and w1 else \
                    [p, q + side * w1 * sd, q] if w1 else [p, p + side * w0 * sd, q]
                shades = [c0, c0, c1, c1] if len(ring) == 4 else [c0, c1, c1] if w1 else [c0, c0, c1]
                lifts = [l0, l0, l1, l1] if len(ring) == 4 else [l0, l1, l1] if w1 else [l0, l0, l1]
                self.add(ring, shades, lifts, side * sd * 0.5)

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        me.materials.append(MEADOW)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new().data
        for f in me.polygons:
            f.use_smooth = True
            for li in f.loop_indices:
                v = me.loops[li].vertex_index
                col.data[li].color = (*self.cols[v], 1)
                uv[li].uv = (self.lifts[v], 0)
        me.normals_split_custom_set_from_vertices(self.normals)
        return me


def tint(c, k):
    return tuple(min(1.0, v * k) for v in c)


def shift(c, r, by=0.12):
    """The same colour, a little warmer, cooler, lighter or darker."""
    k = r.uniform(1 - by, 1 + by)
    return (min(1, c[0] * k * r.uniform(0.94, 1.08)), min(1, c[1] * k), min(1, c[2] * k * r.uniform(0.9, 1.08)))


def cushion(s, at, size, colour, r):
    """A low dome of moss or thrift."""
    x, y, z = at
    n, a0 = 8, r.uniform(0, 6.28)
    wide = [size * r.uniform(0.82, 1.15) for _ in range(n)]
    ring = lambda k, up: [Vector((x + wide[t] * k * math.cos(a0 + 0.7854 * t), y + wide[t] * k * math.sin(a0 + 0.7854 * t), z + size * up))
                          for t in range(n)]
    layers = [ring(1.0, -0.1), ring(0.82, 0.24), ring(0.42, 0.42)]
    for (lo, hi), tone in zip(zip(layers, layers[1:]), (1.5, 1.9)):
        for t in range(n):
            s.face([lo[t], lo[(t + 1) % n], hi[(t + 1) % n], hi[t]], PLAIN, tint(colour, tone * r.uniform(0.93, 1.07)))
    s.face(layers[-1], PLAIN, tint(colour, 2.1))


def flat_slate(s, at, size, thick, r):
    """A broken plate of slate lying in the turf, one side lifted."""
    x, y, z = at
    n, a0 = r.randint(5, 7), r.uniform(0, 6.28)
    lean = (r.gauss(0, 0.05), r.gauss(0, 0.05))
    colour = shift(r.choice(LAID), r, 0.1)
    top = []
    for t in range(n):
        a, d = a0 + 6.2832 * t / n, size * r.uniform(0.7, 1.1)
        dx, dy = d * math.cos(a), 0.72 * d * math.sin(a)
        top.append(Vector((x + dx, y + dy, z + thick + lean[0] * dx + lean[1] * dy)))
    s.face(top, PLAIN, tint(colour, 1.1))
    for t in range(n):
        p, q = top[t], top[(t + 1) % n]
        s.face([Vector((p.x, p.y, z - 0.05)), Vector((q.x, q.y, z - 0.05)), q, p], PLAIN, tint(colour, r.uniform(0.7, 0.9)))


# Weathered slate: as pale as the sunlit cliff under it, or it reads as black from the play view.
LAID = [linear(c) for c in ((176, 176, 168), (160, 162, 160), (190, 186, 172), (138, 144, 148))]
LICHEN = linear((196, 186, 112))
meadow, stones = Meadow(), Shape()
for i, (cx, cy) in enumerate(centres):
    field, h, r = plan.FIELDS[i], HEIGHTS[i], random.Random(2200 + i)
    rim = plan.rim(i)
    turf = linear(field["turf"])
    grass = [linear(c) for c in field["grass"]]
    # Pale feet, near the ground's own colour: dark ones read as black specks from the play view.
    foot = tuple(1.1 * (a + b) / 2 for a, b in zip(turf, grass[1]))
    shape = [Vector((*p, 0)) for p in rim]

    def inside(dx, dy, inset):
        """Whether a spot is on the top, `inset` metres in from the rim."""
        m = max(abs(dx), abs(dy))
        if m < 1.0:
            return True
        k = 1 + inset / m
        rx, ry = plan.rim_point(i, dx / m, dy / m)
        return math.hypot(dx, dy) * k <= math.hypot(rx, ry)

    def spot(inset, near=0.0):
        while True:
            dx, dy = r.uniform(-HALF, HALF), r.uniform(-HALF, HALF)
            if math.hypot(dx, dy) >= near and inside(dx, dy, inset):
                return dx, dy

    ground = lambda dx, dy: (cx + dx, cy + dy, h + turf_height(i, dx, dy) - 0.008)

    # The kerb: rough slates laid by hand along the rim, one to three high, some fallen, some
    # gone where the grass has taken over. It opens where a bridge lands.
    lengths = [(shape[(k + 1) % len(shape)] - p).length for k, p in enumerate(shape)]
    t, whole = 0.0, sum(lengths)
    gaps = []
    while t < whole - 0.12:
        size = r.uniform(0.16, 0.42)
        at, k = t + size / 2, 0
        while k < len(lengths) - 1 and at > lengths[k]:
            at -= lengths[k]
            k += 1
        p, q = shape[k], shape[(k + 1) % len(shape)]
        d = (q - p).normalized()
        n_in = Vector((-d.y, d.x, 0))
        mid = p + d * at + n_in * r.uniform(0.08, 0.13)
        t += size + r.uniform(0.0, 0.03)
        if any((mid.x * ex + mid.y * ey) > 1.4 and abs(mid.x * -ey + mid.y * ex) < 0.44 + size / 2 for ex, ey in plan.bridged(i)):
            continue
        if math.sin(1.9 * t + 2.3 * i) + r.uniform(-0.6, 0.6) < -0.95:
            gaps.append(mid)
            continue
        z, turn0 = h - 0.03, math.atan2(d.y, d.x)
        for layer in range(r.choice((1, 2, 2, 3))):
            thick = r.uniform(0.05, 0.1)
            colour = shift(r.choice(LAID), r, 0.12)
            if r.random() < 0.08:
                colour = tuple((a + b) / 2 for a, b in zip(colour, LICHEN))
            turn = Matrix.Rotation(turn0 + r.gauss(0, 0.09), 3, "Z") @ Matrix.Rotation(r.gauss(0, 0.05), 3, "X")
            box(stones, (cx + mid.x + r.uniform(-0.02, 0.02), cy + mid.y + r.uniform(-0.02, 0.02), z + thick / 2),
                (size * r.uniform(0.86, 1.02), r.uniform(0.15, 0.24), thick), PLAIN, colour, turn=turn, jitter=0.014, rng=r)
            for part in (stones.faces, stones.mats, stones.cols, stones.uvs):  # its underside never shows
                del part[-2]
            z += thick * 0.94

    # Slate showing through the turf: flush in the middle, where a mark lies, prouder outside.
    plates = []
    for k in range(field["slate"]):
        dx, dy = spot(0.35, 0.0 if k % 3 == 0 else 1.2)
        mid = math.hypot(dx, dy) < plan.MARK
        size = r.uniform(0.12, 0.26)
        flat_slate(stones, ground(dx, dy), size, r.uniform(0.012, 0.022) if mid else r.uniform(0.04, 0.1), r)
        plates.append((dx, dy, size))

    for colour, count in field["cushions"]:  # moss or thrift, thickest by the kerb
        for _ in range(count):
            dx, dy = spot(0.2, 1.35)
            size = r.uniform(0.07, 0.15)
            cushion(stones, ground(dx, dy), size, shift(linear(colour), r), r)

    # Grass: tufts gather in drifts, short and thin where a mark lies, long by the kerb, and
    # worn away on the paths in from the bridges.
    def drift(dx, dy):
        return 0.5 + 0.3 * math.sin(3.1 * dx + 1.9 * dy + i) + 0.3 * math.sin(4.3 * dy - 2.2 * dx + 2.1 * i)

    def tuft(dx, dy, tall, blades, spread=0.1):
        x, y, z = ground(dx, dy)
        light = shift(r.choice(grass), r)
        for _ in range(blades):
            a, d = r.uniform(0, 6.28), r.uniform(0.3, 1.0) * spread
            top = (x + d * math.cos(a) + 0.25 * tall, y + d * math.sin(a) - 0.1 * tall, z + tall * r.uniform(0.7, 1.1))
            meadow.blade((x + r.gauss(0, 0.012), y + r.gauss(0, 0.012), z), top, r.uniform(0.026, 0.042), foot, light, r)

    planted = 0
    while planted < 620:
        dx, dy = spot(0.06)
        middle = math.hypot(dx, dy) < plan.MARK
        if drift(dx, dy) < r.uniform(-0.1, 0.75) or plan.trodden(i, dx, dy) > r.uniform(0.15, 0.6):
            planted += 0.25  # a thin place
            continue
        if any(math.hypot(dx - a, (dy - b) / 0.72) < c for a, b, c in plates):
            continue
        planted += 1
        tuft(dx, dy, r.uniform(0.045, 0.1) if middle else field["tall"] * r.uniform(0.5, 1.1), 3 if middle else 4)
    for mid in gaps:  # grass through the gaps in the kerb
        for _ in range(3):
            tuft(mid.x * r.uniform(0.95, 1.0), mid.y * r.uniform(0.95, 1.0), field["tall"] * r.uniform(0.8, 1.3), 5)
    for _ in range(90):  # and turf hanging over the edge of the rock
        k, u = r.randrange(len(shape)), r.random()
        p = shape[k].lerp(shape[(k + 1) % len(shape)], u)
        out = p.normalized()
        a = Vector((cx, cy, h)) + p * 0.985
        for _ in range(2):
            tip = a + out * r.uniform(0.06, 0.14) + Vector((r.gauss(0, 0.04), r.gauss(0, 0.04), -r.uniform(0.03, 0.2)))
            meadow.blade(a, tip, 0.05, foot, shift(r.choice(grass), r), r)

    for colour, count in field["flowers"]:  # flowers grow in drifts, one kind together
        hearts = [spot(0.2) for _ in range(6)]
        for _ in range(count):
            hx, hy = r.choice(hearts)
            dx, dy = hx + r.gauss(0, 0.22), hy + r.gauss(0, 0.22)
            if not inside(dx, dy, 0.12) or plan.trodden(i, dx, dy) > 0.4:
                continue
            tall = r.uniform(0.06, 0.12) if math.hypot(dx, dy) < plan.MARK else r.uniform(0.6, 1.0) * field["tall"]
            meadow.flower(ground(dx, dy), tall, r.uniform(0.024, 0.04), shift(linear(colour), r, 0.08), foot, r)

    for k in range(field["ferns"]):  # ferns in the shelter of the kerb
        dx, dy = spot(0.24, 1.6)
        if plan.trodden(i, dx, dy) > 0.2:
            continue
        light = linear((178, 128, 64)) if i == 6 and k % 2 else linear((112, 152, 72))
        a0, n = r.uniform(0, 6.28), r.randint(6, 8)
        for f in range(n):
            green = shift(light, r)
            meadow.frond(ground(dx, dy), a0 + 6.2832 * f / n + r.gauss(0, 0.15), r.uniform(0.22, 0.36), tint(green, 1.0), tint(green, 1.5))
place("field_stones", stones.mesh("field_stones"))
place("field_meadow", meadow.mesh("field_meadow"))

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
place("terraces", north.mesh("terraces", soft=False))

# The pool on the top terrace, and the slate cliff behind it.
pool = Shape()
PX, PY, PZ = 2.4, 9.25, 1.8
disc(pool, (PX, PY, PZ + 0.02), 2.0, 0.95, WATER, POOL, 32, 0.04, 2)
disc(pool, (PX + 0.2, PY + 0.25, PZ + 0.03), 1.1, 0.5, WATER, POOL_DEEP, 24, 0.08, 5)
for i in range(26):  # a rim of wet slate stones
    a = 2 * math.pi * i / 26
    blob(pool, (PX + math.cos(a) * 2.05, PY + math.sin(a) * 1.0, PZ - 0.05), rng.uniform(0.16, 0.26), PLAIN,
         SLATE_WET if math.sin(a) > 0 else SLATE, 0.55, seed=700 + i, rough=0.2)
place("pool", pool.mesh("pool", soft=False))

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
place("cliff", cliff.mesh("cliff", soft=False))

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
place("bright_fall", fall.mesh("bright_fall", soft=False))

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
place("east_edge", east.mesh("east_edge", soft=False))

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
place("stream", stream.mesh("stream", soft=False))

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
place("east_crags", crags.mesh("east_crags", soft=False))
place("beyond_east", beyond.mesh("beyond_east", soft=False))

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
place("border_snowy_ridge", west.mesh("border_snowy_ridge", soft=False))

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
place("high_pass", pass_.mesh("high_pass", soft=False))

# --- South: the border with the pirate cove. Sand drifts up from the cove over the
# slate, with a few small palms, reaching 1.2 m over the cove's edge.
south = Shape()
for i in range(44):
    x = rng.uniform(-6.0, 6.0)
    reach = rng.random() ** 1.6
    y = -6.0 + 0.4 * reach - 1.1 * (1 - reach) ** 2
    blob(south, (x, y, -0.03), (0.3 - 0.18 * reach) * rng.uniform(0.7, 1.2), PLAIN,
         tuple(c * rng.uniform(0.9, 1.05) for c in SAND), 0.25, seed=1600 + i, rough=0.25)
place("border_pirate_cove", south.mesh("border_pirate_cove", soft=False))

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
# Godot takes the land's pictures out of the .glb as cliff_falls_<name>.png; keep the graded ones in step.
import shutil  # noqa: E402
for name in GRADED:
    shutil.copyfile(os.path.join(graded, f"{name}.png"), os.path.join(repo, f"assets/art/cliff_falls/cliff_falls_{name}.png"))
if "--no-previews" in sys.argv:
    raise SystemExit(0)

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
