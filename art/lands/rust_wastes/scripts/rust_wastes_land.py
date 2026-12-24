"""Build the rust wastes land to docs/import-format.md.

    Blender -b -P art/lands/rust_wastes/scripts/rust_wastes_land.py

Needs metal.png and dune.png from rust_wastes_paint.py. Writes models/rust_wastes.blend and
assets/art/rust_wastes/rust_wastes.glb. Run art/tools/lighten_land.py rust_wastes after it,
import, then the four bakes in tools/world (terrain, shade, shadows, walk).

A salvage yard in a red desert (reworked 23 Dec). The fields are nine riveted decks of an old
machine that the sand has half swallowed, each in its own worn paint, height and lean. The ground
steps down from the west: the high decks sit on terraces of banded sandstone, the low ones on girders
in the sand, and a dry riverbed of cracked mud winds between them. Crested dunes heap against them and
roll away to the west, where the Old Engine stands mid-repair below banded sandstone buttes and an arch. North, to the pine wood, a timber yard and a
saw cart; east, to the village green, a scrap fence that turns into a hedge; south, to the blossom
hills, a leaking pipeline that dips in and out of the sand, and the first almond trees in flower.

Made light for phones: metal and plain colours share one picture, what stands low is joined up, and
"bits" holds what is too small to see from an upright phone's play view, where the game leaves it out.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Euler, Matrix, Vector, noise

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
from kit import linear  # noqa: E402
from rust_wastes_land_layout import BUGGY, DECKS, ENGINE, HALF, ROCK, WASH, YAW, deck_distance, height, smoothstep, wash  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/rust_wastes")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(85)
TAU = 2 * math.pi
UP = Vector((0, 0, 1))


def material(name, picture=None):
    """Vertex colours, or a picture tinted by them."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    a = n.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    colour = a.outputs["Color"]
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(art, "textures", picture))
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = 1
        link(t.outputs["Color"], mix.inputs["A"])
        link(colour, mix.inputs["B"])
        colour = mix.outputs["Result"]
    link(colour, bsdf.inputs["Base Color"])
    return m


SAND = material("dunes-vcol", "dune.png")
METAL = material("metal-vcol", "metal.png")
PLAIN = material("plain-vcol")  # only the buggy wears it: the island's rocks take theirs from there
LEAF = material("fern-vcol")  # hedge and blossom: the game sways these in the wind

WHITE = (1.0, 1.0, 1.0)
IRON, IRON_DARK = linear((104, 70, 56)), linear((66, 46, 42))
WOOD, WOOD_PALE = linear((140, 98, 62)), linear((196, 156, 106))
COPPER, LAMP = linear((206, 122, 74)), linear((255, 206, 112))
CLOTHS = [linear(c) for c in ((214, 84, 60), (236, 222, 190), (96, 160, 152), (232, 176, 84))]
BANDS = [linear(c) for c in ((198, 138, 114), (216, 166, 136), (182, 122, 104), (230, 200, 170), (206, 150, 124), (170, 112, 98))]
GREENS = [linear((82, 128, 60)), linear((106, 150, 70)), linear((66, 110, 56))]
BLOSSOM = [linear((246, 226, 230)), linear((238, 204, 214)), linear((242, 234, 226))]

# The five plates and the bare rust in metal.png, as (left, bottom) in its 2 by 3 squares.
FLAT = (944 / 1024, 1 - 1104 / 1536)  # the middle of its white patch
CELLS = {"teal": (0, 2), "cream": (1, 2), "ochre": (0, 1), "red": (1, 1), "iron": (0, 0), "rust": (1, 0)}


def cell(kind, u, v, inner=True):
    """A spot in one square of metal.png; `inner` keeps off its riveted edge."""
    if inner:  # there and back, so any length of pipe stays inside the square
        u, v = (abs((q % 2) - 1) for q in (u, v))
        u, v = 0.13 + 0.5 * u, 0.1 + 0.45 * v
    x, y = CELLS[kind]
    return ((x + 0.004 + 0.992 * u) / 2, (y + 0.004 + 0.992 * v) / 3)


def times(c, k):
    return tuple(min(1.0, v * k) for v in c)


def mixed(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


class Piece:
    """Welded points and faces, with a colour per point and a picture spot per corner."""

    def __init__(self, own_plain=False):
        self.own_plain = own_plain
        self.points, self.colours, self.faces = [], [], []

    def add(self, p, colour):
        self.points.append(tuple(p))
        self.colours.append(colour)
        return len(self.points) - 1

    def face(self, corners, mat, uvs=None, smooth=False):
        if mat is PLAIN and not self.own_plain:  # plain colour comes from metal.png's white patch, so it costs no draw
            mat, uvs = METAL, [FLAT] * len(corners)
        self.faces.append((tuple(corners), mat, uvs or [(0, 0)] * len(corners), smooth))

    def poly(self, points, mat, colour, uvs=None):
        self.face([self.add(p, colour) for p in points], mat, uvs)

    def grid(self, rows, colours, mat, uv=None, wrap=False, smooth=True):
        ids = [[self.add(p, c) for p, c in zip(r, cs)] for r, cs in zip(rows, colours)]
        n = len(rows[0])
        uv = uv or (lambda j, i: (0, 0))
        for j in range(len(rows) - 1):
            for i in range(n if wrap else n - 1):
                k = (i + 1) % n
                self.face([ids[j][i], ids[j][k], ids[j + 1][k], ids[j + 1][i]], mat,
                          [uv(j, i), uv(j, i + 1), uv(j + 1, i + 1), uv(j + 1, i)], smooth)
        return ids

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.points, [], [f[0] for f in self.faces])
        used = list(dict.fromkeys(f[1] for f in self.faces))
        for m in used:
            me.materials.append(m)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new().data
        for poly, (corners, mat, uvs, smooth) in zip(me.polygons, self.faces):
            poly.material_index = used.index(mat)
            poly.use_smooth = smooth
            for li, corner, spot in zip(poly.loop_indices, corners, uvs):
                col.data[li].color = (*self.colours[corner], 1)
                uv[li].uv = spot
        return me


def place(name, piece, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, piece.mesh(name) if isinstance(piece, Piece) else piece)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


bits = Piece()  # what is too small to see from far off: the game stops drawing it there


# --- Metal parts. ---------------------------------------------------------------------------------
def frame(d):
    d = Vector(d).normalized()
    x = (UP.cross(d) if abs(d.z) < 0.95 else Vector((1, 0, 0)).cross(d)).normalized()
    return d, x, d.cross(x)


def turned(s, origin, axis, profile, n=14, kind="iron", tint=WHITE, smooth=True, mat=None, shade=True):
    """A shape turned on a lathe: profile is (distance along the axis, radius) pairs; a radius of 0
    closes an end. Darker underneath, as the ground shades it."""
    d, x, y = frame(axis)
    origin = Vector(origin)
    mat = mat or METAL
    lit = [0.62 + 0.38 * smoothstep(-0.8, 0.5, (x * math.cos(TAU * i / n) + y * math.sin(TAU * i / n)).z) if shade else 1
           for i in range(n)]
    run = 0.0
    for (a0, r0), (a1, r1) in zip(profile, profile[1:]):  # rings aren't shared, so edges stay crisp
        rows = [[origin + d * a + (x * math.cos(TAU * i / n) + y * math.sin(TAU * i / n)) * r for i in range(n)]
                for a, r in ((a0, r0), (a1, r1))]
        length = math.hypot(a1 - a0, r1 - r0)
        far = run + length
        k = 1.0 if abs(a1 - a0) > abs(r1 - r0) else 0.84
        spot = lambda j, i: cell(kind, (run, far)[j] * 1.1, i / n * 4)
        cols = [[times(tint, q * k) for q in lit]] * 2
        if r0 == 0 or r1 == 0:
            flat = rows[1] if r0 == 0 else rows[0]
            mid = origin + d * (a0 if r0 == 0 else a1)
            ring = [s.add(p, c) for p, c in zip(flat, cols[0])]
            m = s.add(mid, times(tint, 0.84))
            r = max(r0, r1)
            for i in range(n):
                j = (i + 1) % n
                three = (ring[i], ring[j], m) if r1 == 0 else (ring[j], ring[i], m)
                spots = [cell(kind, 0.5 + r * math.cos(TAU * q / n), 0.5 + r * math.sin(TAU * q / n)) for q in (i, j)]
                s.face(three, mat, (spots if r1 == 0 else spots[::-1]) + [cell(kind, 0.5, 0.5)])
        else:
            s.grid(rows, cols, mat, spot, wrap=True, smooth=smooth)
        run = far


def pipe(s, points, r, n=7, kind="rust", tint=WHITE, mat=None):
    """A bent pipe or rope through the points, open-ended."""
    points = [Vector(p) for p in points]
    rows, cols, runs, side, run = [], [], [], None, 0.0
    for k, p in enumerate(points):
        d = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
        side = (side - d * side.dot(d)).normalized() if side else frame(d)[1]
        up = d.cross(side)
        ring = [side * math.cos(TAU * i / n) + up * math.sin(TAU * i / n) for i in range(n)]
        rows.append([p + q * r for q in ring])
        cols.append([times(tint, 0.6 + 0.4 * smoothstep(-0.8, 0.5, q.z)) for q in ring])
        run += (p - points[k - 1]).length if k else 0
        runs.append(run)
    s.grid(rows, cols, mat or METAL, lambda j, i: cell(kind, runs[j] * 1.1, i / n * 2), wrap=True)


def block(s, centre, size, turn=None, kind=None, colour=WHITE, whole=False):
    """A box: metal from metal.png (`whole` shows a plate's riveted edge), or a plain colour."""
    c, h = Vector(centre), Vector(size) / 2
    turn = turn or Matrix.Identity(3)
    for axis in range(3):
        for sign in (-1, 1):
            u, v = [a for a in range(3) if a != axis]
            pts, uvs = [], []
            for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                p = Vector((0, 0, 0))
                p[axis], p[u], p[v] = sign * h[axis], du * h[u], dv * h[v]
                pts.append(c + turn @ p)
                uvs.append(((du + 1) / 2, (dv + 1) / 2))
            up = (turn @ Vector([sign if a == axis else 0 for a in range(3)])).z
            tone = times(colour, 0.8 + 0.2 * up)
            if kind:
                big = whole and min(h[u], h[v]) > 0.1
                uvs = [cell(kind, q[0] if big else q[0] * h[u] * 1.5, q[1] if big else q[1] * h[v] * 1.5, not big) for q in uvs]
            s.poly(pts, METAL if kind else PLAIN, tone, uvs)


def gear(s, centre, axis, r, thick, teeth, kind="rust", hole=0.36, tint=WHITE, back=True):
    """A gear wheel with square teeth, a raised rim, a hub and an open middle."""
    d, x, y = frame(axis)
    c = Vector(centre)
    at = lambda a, q, z: c + (x * math.cos(a) + y * math.sin(a)) * q + d * z
    step = TAU / teeth
    outline = []
    for k in range(teeth):
        outline += [(k * step + step * q, rr) for q, rr in ((0.0, 0.85), (0.24, 1.0), (0.5, 1.0), (0.74, 0.85))]
    n = len(outline)
    spot = lambda a, q: cell(kind, 0.5 + math.cos(a) * q * 1.4, 0.5 + math.sin(a) * q * 1.4)
    inner = [a for a, _ in outline[::2]]  # the teeth need every corner, the plate inside them only half
    m = len(inner)
    for side in (-1, 1) if back else (1,):  # darker toward the middle, as if the plate were sunk
        z = side * thick / 2
        rings = ((hole, 0.6),)
        rim = [s.add(at(a, rr * r, z), tint) for a, rr in outline]
        ids = [[s.add(at(a, q * r, z), times(tint, t)) for a in inner] for q, t in rings]
        for k in range(m):
            j = (k + 1) % m
            s.face((rim[2 * k], rim[2 * k + 1], rim[(2 * k + 2) % n], ids[0][j], ids[0][k]), METAL,
                   [spot(*outline[q]) for q in (2 * k, 2 * k + 1, (2 * k + 2) % n)] + [spot(inner[j], rings[0][0]), spot(inner[k], rings[0][0])])
            for a, b, (q0, _), (q1, _) in zip(ids, ids[1:], rings, rings[1:]):
                s.face((a[k], a[j], b[j], b[k]), METAL, [spot(inner[k], q0), spot(inner[j], q0), spot(inner[j], q1), spot(inner[k], q1)])
    s.grid([[at(a, rr * r, z) for a, rr in outline] for z in (-thick / 2, thick / 2)], [[times(tint, 0.7)] * n] * 2, METAL,
           lambda j, i: cell(kind, i * 0.12, j * 0.3), wrap=True, smooth=False)
    s.grid([[at(a, hole * r, z) for a in inner] for z in (thick / 2, -thick / 2)], [[times(tint, 0.45)] * m] * 2, METAL,
           lambda j, i: cell(kind, i * 0.24, j * 0.3), wrap=True, smooth=False)


def spoked(s, centre, axis, r, wide, spokes, kind="rust", tint=WHITE, n=20):
    """A big spoked wheel."""
    d, x, y = frame(axis)
    c = Vector(centre)
    for a0, a1, q0, q1 in ((-wide / 2, wide / 2, 1.0, 1.0), (wide / 2, wide / 2, 1.0, 0.84), (wide / 2, -wide / 2, 0.84, 0.84),
                           (-wide / 2, -wide / 2, 0.84, 1.0)):
        rows = [[c + d * a + (x * math.cos(TAU * i / n) + y * math.sin(TAU * i / n)) * r * q for i in range(n)] for a, q in ((a0, q0), (a1, q1))]
        s.grid(rows, [[times(tint, 0.7 if q0 == q1 else 1.0)] * n] * 2, METAL, lambda j, i: cell(kind, i / n * 6, j * 0.3), wrap=True, smooth=False)
    for k in range(spokes):
        a = TAU * k / spokes
        out = x * math.cos(a) + y * math.sin(a)
        pipe(bits, [c + out * r * 0.12, c + out * r * 0.88], r * 0.05, 3, kind, tint)
    turned(s if r > 0.4 else bits, c - d * wide * 0.8, d, [(0, 0), (0, r * 0.2), (wide * 1.6, r * 0.2), (wide * 1.6, 0)], max(5, n // 2), "iron", tint, False)


# --- Fields: the middle of each deck's top, at its height and lean (#185). ---------------------------
def pose(i):
    x, y, h, ax, ay, yaw, _ = DECKS[i]
    return Vector((x, y, h)), Euler((math.radians(ay), math.radians(-ax), math.radians(yaw)))


for i in range(9):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location, e.rotation_euler = pose(i)
    scene.collection.objects.link(e)

# --- The sand. ----------------------------------------------------------------------------------------
CREST, HOLLOW, DAMP = linear((255, 238, 222)), linear((206, 150, 152)), linear((168, 118, 104))


def sand(x0, x1, y0, y1, step):
    s = Piece()
    nx, ny = round((x1 - x0) / step), round((y1 - y0) / step)
    ids = {}
    for i in range(nx + 1):
        for j in range(ny + 1):
            x, y = x0 + i * step, y0 + j * step
            h = height(x, y)
            bend = (height(x - 0.45, y) + height(x + 0.45, y) + height(x, y - 0.45) + height(x, y + 0.45)) / 4 - h
            c = mixed(CREST, HOLLOW, smoothstep(-0.14, 0.16, bend))
            under = deck_distance(x, y)[0] if x > -6.5 else 9
            c = times(c, 0.6 + 0.4 * smoothstep(-0.25, 0.3, under))  # the decks' shade
            c = mixed(c, DAMP, 0.7 * smoothstep(-5.2, -5.9, y) * (0.5 + 0.5 * math.sin(x * 1.9)) if x > -6 else 0)
            ids[i, j] = s.add((x, y, h), c)
    for i in range(nx):
        for j in range(ny):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            s.face([ids[c] for c in q], SAND, [((x0 + c[0] * step) / 4, (y0 + c[1] * step) / 4) for c in q], True)
    return s


ground = sand(-6, 6, -6, 6, 0.5)  # the drifts on the decks join it below
place("dunes_west", sand(-14, -6, -6, 6, 0.8))

# --- The decks. -----------------------------------------------------------------------------------------
decks, under = Piece(), Piece()


def bed(p, z0=0.0):
    """The colour of the sandstone at a spot: beds that dip and wander a little."""
    k = (p.z + z0) / 0.5 + 0.9 * noise.noise(Vector((p.x * 0.5, p.y * 0.5, p.z * 0.8))) + 0.25 * p.x
    a, b = BANDS[math.floor(k) % 6], BANDS[(math.floor(k) + 1) % 6]
    return times(mixed(a, b, smoothstep(0.75, 1.0, k - math.floor(k))), 0.76 + 0.09 * min(3.0, p.z))


STRATA = [linear(c) for c in ((232, 196, 160), (172, 104, 84), (220, 174, 138), (190, 120, 94), (240, 212, 178), (166, 100, 82))]


def striped(s, rows, colours, seed):
    """A stump or tower of rock, one flat colour a bed: rings aren't shared, so the stripes stay sharp."""
    for k, (low, high) in enumerate(zip(rows, rows[1:])):
        c = colours[(k + seed) % len(colours)]
        s.grid([low, high], [[times(c, 0.8 + 0.07 * min(3.0, p.z)) for p in ring] for ring in (low, high)], PLAIN, wrap=True, smooth=False)


def terrace(s, i):
    """A squarish stump of banded sandstone under a deck: cracked corners, hard beds, scree at its foot."""
    at, turn = pose(i)
    m = turn.to_matrix()
    n, levels = 10, max(3, round((at.z + 0.6) / 0.36))
    rows = []
    for k in range(levels + 1):
        t = k / levels
        ring = []
        for j in range(n):
            a = TAU * j / n
            c, si = math.cos(a), math.sin(a)
            q = (abs(c) ** 5 + abs(si) ** 5) ** -0.2 * (HALF - 0.05)
            q *= 1 + 0.1 * noise.noise(Vector((c * 2.6 + i * 5, si * 2.6, 0.7 * t))) + 0.05 * noise.noise(Vector((c * 7, si * 7 + i, t * 2)))
            q *= 1 + 0.035 * (1 if (k + i) % 2 == 0 else -1) + 0.1 * max(0.0, 0.4 - t) / 0.4 - 0.03 * t
            top = at + m @ Vector((c * q, si * q, -0.2))
            ring.append(Vector((top.x, top.y, -0.6 + (top.z + 0.6) * t)))
        rows.append(ring)
    striped(s, rows, STRATA, i)


def rounded(half, cut):
    """A square with its corners cut, as points going round."""
    a, b = half, half - cut
    return [(a, -b), (a, b), (b, a), (-b, a), (-a, b), (-a, -b), (-b, -a), (b, -a)]


for i, deck in enumerate(DECKS):
    at, turn = pose(i)
    m = turn.to_matrix()
    paint = deck[6]
    P = lambda x, y, z: at + m @ Vector((x, y, z))
    quarter = i % 4  # the same plate looks different turned round

    def spot(x, y):
        u, v = x / (2 * HALF) + 0.5, y / (2 * HALF) + 0.5
        for _ in range(quarter):
            u, v = 1 - v, u
        return cell(paint, min(1, max(0, u)), min(1, max(0, v)), False)

    top = rounded(HALF - 0.05, 0.24)
    decks.face([decks.add(P(x, y, 0), WHITE) for x, y in top], METAL, [spot(x, y) for x, y in top])
    # its bevel, a thick welded rim, and the dark hull under it
    rings = [(rounded(HALF - 0.05, 0.24), 0.0, 1.0), (rounded(HALF, 0.26), -0.05, 0.8), (rounded(HALF, 0.26), -0.2, 0.62)]
    for (a, za, ta), (b, zb, tb) in zip(rings, rings[1:]):
        decks.grid([[P(x, y, zb) for x, y in b], [P(x, y, za) for x, y in a]], [[times(WHITE, tb)] * 8, [times(WHITE, ta)] * 8], METAL,
                   lambda j, k: cell(paint, k * 0.8, j * 0.2), wrap=True, smooth=False)
    a, b = rounded(HALF, 0.26), rounded(HALF - 0.16, 0.26)
    decks.grid([[P(x, y, -0.24) for x, y in b], [P(x, y, -0.2) for x, y in a]], [[times(WHITE, 0.3)] * 8, [times(WHITE, 0.4)] * 8], METAL,
               lambda j, k: cell("rust", k * 0.8, j * 0.2), wrap=True, smooth=False)
    if i in ROCK:
        terrace(under, i)
    c = rounded(HALF - 0.2, 0.3)
    foot = [Vector((*P(x, y, -0.3).xy, -0.6)) for x, y in c]
    if i not in ROCK:
        decks.grid([foot, [P(x, y, -0.23) for x, y in b]], [[times(WHITE, 0.4)] * 8, [times(WHITE, 0.55)] * 8], METAL,
                   lambda j, k: cell("rust", k * 1.1, j * at.z), wrap=True, smooth=False)
    # girders bracing the rim, and one bent pipe out of the hull into the sand
    for k in range(0 if i in ROCK else 6):
        a = TAU * (k + 0.5) / 6 + 0.2
        r = min(HALF / max(abs(math.cos(a)), abs(math.sin(a))), HALF * 1.24)
        high = P(math.cos(a) * r * 0.97, math.sin(a) * r * 0.97, -0.2)
        low = Vector((at.x + math.cos(a) * r * 0.98, at.y + math.sin(a) * r * 0.98, 0))
        low.z = min(height(low.x, low.y) - 0.1, high.z - 0.1)
        pipe(bits, [high, low], 0.06, 3, "iron", times(WHITE, 0.75))
    a = [2.6, 4.4, 5.6, 3.6, 5.2, 4.0, 5.0, 4.3, 3.3][i]
    out = Vector((math.cos(a), math.sin(a), 0))
    r = min(HALF / max(abs(out.x), abs(out.y)), HALF * 1.24)
    start = Vector((at.x, at.y, at.z - 0.42)) + out * (r - 0.3)
    end = Vector((at.x, at.y, 0)) + out * (r + 0.32)
    if wash(end.x, end.y) > 0.6:  # none in the riverbed
        pipe(under, [start, start + out * 0.38, end + UP * max(0.12, at.z - 0.6), end + out * 0.03 + UP * (height(end.x, end.y) - 0.15)], 0.1, 4,
             ("rust", "teal", "ochre")[i % 3])
    # a hatch wheel, a valve or lugs at a corner, clear of the mark
    for k in range(4):
        cx, cy = ((1, 1), (-1, 1), (-1, -1), (1, -1))[k]
        turned(bits, P(cx * (HALF - 0.3), cy * (HALF - 0.3), 0), m @ UP, [(0, 0.085), (0.05, 0.07), (0.05, 0)], 6, "iron", WHITE, False)
    # sand blown over a corner or two, clear of the mark
    for k in ((0, 2), (3,), (1, 2), (0,), (2,), (1, 3), (1,), (0, 3), (2,))[i]:
        cx, cy = ((1, 1), (-1, 1), (-1, -1), (1, -1))[k]
        rows, cols = [], []
        for q, z in ((1.0, 0.004), (0.0, 0.1)):
            ring = []
            for j in range(14):
                b = TAU * j / 14
                w = 0.6 * q * (1 + 0.16 * math.sin(2 * b + i + k) + 0.07 * math.sin(3 * b + i))
                px, py = cx * (HALF - 0.2) + math.cos(b) * w * 1.2, cy * (HALF - 0.2) + math.sin(b) * w * 0.9
                over = max(abs(px) / (HALF + 0.015), abs(py) / (HALF + 0.015), (abs(px) + abs(py)) / (2 * HALF - 0.24))  # it stops at the deck's edge
                ring.append(P(px / max(1, over), py / max(1, over), z if over < 1 else min(z, 0.02) - 0.07))
            rows.append(ring)
            cols.append([times(CREST, 0.86 + 0.14 * (1 - q))] * 14)
        ground.grid(rows, cols, SAND, lambda j, m: (rows[j][m % 14].x / 4, rows[j][m % 14].y / 4), wrap=True)
place("decks", decks)
place("ground", ground)

pebbles = []
# --- Half-buried machinery where the lanes cross. ----------------------------------------------------------
ground_at = lambda x, y, z=0.0: Vector((x, y, height(x, y) + z))
gear(under, ground_at(-2.0, 2.0, 0.22), (0.5, -1, 0.35), 0.62, 0.16, 9, back=False)
gear(under, ground_at(2.45, 2.05, 0.2), (-0.3, -0.7, 0.8), 0.42, 0.15, 10, "iron", tint=times(WHITE, 0.85), back=False)
gear(under, ground_at(1.62, -1.98, 0.2), (0.8, -0.8, 0.5), 0.42, 0.14, 10, back=False)
gear(under, ground_at(-2.0, -2.0, 0.05), (0.2, -0.3, 1), 0.46, 0.14, 9, "ochre", back=False)
gear(bits, ground_at(-1.75, -1.72, 0.2), (0.9, -0.5, 0.6), 0.3, 0.1, 8)
for x, y, a in ((2.0, 5.2, 0.3), (-5.86, 2.0, 1.2), (2.02, -5.0, 1.4)):  # springs and pistons
    d = Vector((math.cos(a), math.sin(a), 0.5)).normalized()
    p = ground_at(x, y, -0.05)
    turned(bits, p, d, [(0, 0.12), (0.34, 0.12), (0.34, 0.06), (0.62, 0.06), (0.62, 0.11), (0.72, 0.11), (0.72, 0)], 8, "iron")
# pipes that surface in the lanes and dive again
for pts in (((-2.0, 0.9), (-2.02, 0.0), (-1.98, -0.9)), ((-0.9, 2.02), (0.1, 2.0), (0.95, 2.04))):
    (ax_, ay_), (bx_, by_), (cx_, cy_) = pts
    a, b, c = ground_at(ax_, ay_, -0.12), ground_at(bx_, by_, 0.1), ground_at(cx_, cy_, -0.12)
    pipe(bits, [a, a.lerp(b, 0.5) + UP * 0.06, b, b.lerp(c, 0.5) + UP * 0.06, c], 0.1, 5, rng.choice(("teal", "rust")))
# the dry riverbed: curling plates of pale cracked mud, and stones rolled down it
MUD = [linear(c) for c in ((250, 230, 198), (238, 212, 176), (255, 242, 218))]
SILT = linear((206, 166, 126))
course = []
for (ax_, ay_), (bx_, by_) in zip(WASH, WASH[1:]):
    a, b = Vector((ax_, ay_)), Vector((bx_, by_))
    course += [a.lerp(b, k / 4) for k in range(4)]
course = [p for p in course if abs(p.y) < 5.98 and p.x < 5.98]
rows = []
for k, p in enumerate(course):
    d = (course[min(k + 1, len(course) - 1)] - course[max(k - 1, 0)]).normalized()
    wide = 0.4 + 0.06 * math.sin(k * 1.7)
    rows.append([Vector((q.x, q.y, height(q.x, q.y) + 0.02)) for q in (p + Vector((-d.y, d.x)) * wide * t for t in (1, 0, -1))])
under.grid(rows, [[times(SILT, t) for t in (0.85, 1.12, 0.85)]] * len(rows), PLAIN)
for (ax_, ay_), (bx_, by_) in zip(WASH, WASH[1:]):
    a, b = Vector((ax_, ay_, 0)), Vector((bx_, by_, 0))
    steps = max(1, round((b - a).length / 0.3))
    side = Vector((-(b - a).normalized().y, (b - a).normalized().x, 0))
    for k in range(steps):
        for lane_ in (-0.24, 0.02, 0.27):
            p = a.lerp(b, (k + rng.uniform(0.3, 0.7)) / steps) + side * (lane_ + rng.uniform(-0.04, 0.04))
            if abs(p.y) > 5.85 or p.x > 5.7:
                continue
            count, r, spin, tone = 5, rng.uniform(0.12, 0.16), rng.uniform(0, 3), rng.choice(MUD)
            z = height(p.x, p.y) + 0.04
            ring = [bits.add((p.x + math.cos(spin + TAU * q / count) * r * rng.uniform(0.85, 1.15),
                               p.y + math.sin(spin + TAU * q / count) * r * rng.uniform(0.85, 1.15), z + rng.uniform(0.0, 0.035)), tone) for q in range(count)]
            bits.face(ring, PLAIN)
    for _ in range(2):
        p = a.lerp(b, rng.random()) + side * rng.choice((-0.5, 0.5))
        if abs(p.y) < 5.6 and p.x < 5.6 and deck_distance(p.x, p.y)[0] > 0.03:
            pebbles.append((p.x, p.y))
for _ in range(34):  # loose nuts, bolts and scraps
    x, y = rng.uniform(-5.9, 5.8), rng.uniform(-5.4, 5.7)
    if deck_distance(x, y)[0] < 0.14:
        continue
    t = Euler((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), rng.uniform(0, 3))).to_matrix()
    if rng.random() < 0.5:
        turned(bits, ground_at(x, y, -0.01), t @ UP, [(0, 0.075), (0.07, 0.075), (0.07, 0)], 6, rng.choice(("iron", "rust")), WHITE, False)
    else:
        block(bits, ground_at(x, y, 0.02), (rng.uniform(0.12, 0.3), rng.uniform(0.08, 0.2), 0.03), t, rng.choice(("teal", "red", "cream", "rust", "ochre")))

# --- The Old Engine: a great boiler on wheels, half sunk in the dunes and mid-repair. ------------------------
engine = Piece()
yaw = math.radians(YAW)
ez = height(*ENGINE)
D = Vector((math.cos(yaw), math.sin(yaw), 0.10)).normalized()  # nose up, over the crest
S = Vector((math.sin(yaw), -math.cos(yaw), 0))                 # its side, toward the camera
U = D.cross(S) * -1
U = U if U.z > 0 else -U
E = lambda d, s, u: Vector((*ENGINE, ez + 0.95)) + D * d + S * s + U * u
R = 0.62
turned(engine, E(-1.15, 0, 0), D, [(0, 0), (0, R), (0.75, R)], 14, "teal")
turned(engine, E(-0.4, 0, 0), D, [(0, R), (0.7, R)], 14, "cream")
turned(engine, E(0.3, 0, 0), D, [(0, R), (0.62, R)], 14, "teal")
turned(engine, E(0.92, 0, 0), D, [(0, R * 1.1), (0.1, R * 1.1), (0.1, R * 1.02), (0.46, R * 1.02), (0.46, R * 1.14), (0.56, R * 1.14), (0.56, R * 0.86),
                                  (0.5, R * 0.8), (0.5, R * 0.42), (0.62, R * 0.38), (0.62, 0)], 14, "rust")
for t in (-1.12, -0.42, 0.28):  # riveted bands
    turned(engine, E(t, 0, 0), D, [(0, R), (0, R * 1.07), (0.12, R * 1.07), (0.12, R)], 14, "ochre")
for k in range(10):  # bolts round the nose
    a = TAU * k / 10
    turned(bits, E(1.46, 0, 0) + (S * math.cos(a) + U * math.sin(a)) * R * 1.0, D, [(0, 0.05), (0.06, 0.04), (0.06, 0)], 5, "iron", WHITE, False)
turned(engine, E(-0.05, 0, R * 0.9), U, [(0, 0.24), (0.16, 0.24), (0.27, 0.16), (0.31, 0)], 8, "ochre")  # the steam dome
turned(engine, E(-0.72, 0, R * 0.92), U, [(0, 0.1), (0.2, 0.1), (0.2, 0.15), (0.26, 0.15), (0.26, 0)], 8, "iron")
# frame, cab and firebox
block(engine, E(0.0, 0, -0.62), (3.0, 0.9, 0.16), Matrix((D, -S, U)).transposed(), "iron")
B = Matrix((D, -S, U)).transposed()
block(engine, E(-1.62, 0, 0.12), (0.95, 1.3, 1.35), B, "red", whole=True)
block(engine, E(-1.62, 0, 0.86), (1.2, 1.55, 0.1), B, "teal")
block(engine, E(-1.7, 0, 0.95), (0.7, 0.9, 0.1), B, "iron")
for s in (-1, 1):
    block(engine, E(-1.62, 0.655 * s, 0.36), (0.44, 0.03, 0.4), B, "cream", LAMP)
    block(engine, E(-1.62, 0.665 * s, 0.36), (0.05, 0.05, 0.44), B, "iron")
    block(engine, E(-1.62, 0.665 * s, 0.36), (0.5, 0.05, 0.05), B, "iron")
block(engine, E(-1.13, 0.4, 0.46), (0.03, 0.26, 0.3), B, "cream", LAMP)
# wheels and rods on the near side; the far side has two
spoked(engine, E(-0.85, 0.84, -0.3), S, 0.72, 0.18, 9, "red", n=14)
spoked(engine, E(0.62, 0.84, -0.42), S, 0.56, 0.16, 8, "red", n=12)
spoked(engine, E(-0.85, -0.84, -0.3), S, 0.72, 0.18, 9, "red", n=12)
pipe(engine, [E(-0.85, 0.98, -0.58), E(0.62, 0.98, -0.66), E(1.12, 0.92, -0.5)], 0.05, 5, "cream")
turned(engine, E(1.0, 0.86, -0.5), D, [(0, 0), (0, 0.17), (0.5, 0.17), (0.5, 0)], 10, "teal")
# pipes looping over the boiler
pipe(bits, [E(-0.72, 0.1, 0.8), E(-0.7, 0.5, 0.66), E(-0.55, 0.72, 0.2), E(-0.1, 0.74, 0.02), E(0.9, 0.72, 0.0), E(1.1, 0.7, -0.3)], 0.06, 6, "ochre")
pipe(bits, [E(0.0, -0.05, 0.86), E(0.3, 0.1, 0.92), E(0.7, 0.2, 0.86), E(0.98, 0.2, 0.62)], 0.055, 6, "ochre")

chimney = Piece()  # tall and crooked, mended with a band of another colour
f = E(1.16, 0, R * 0.8)
bend = f + UP * 0.72 + D * 0.03
top = bend + (UP * 0.78 + D * 0.16 - S * 0.05)
turned(chimney, f, bend - f, [(0, 0.27), (0.12, 0.2), ((bend - f).length, 0.19)], 9, "rust")
turned(chimney, bend - (top - bend).normalized() * 0.05, top - bend, [(0, 0.23), (0.14, 0.23), (0.14, 0.19), (0.72, 0.2), (0.86, 0.33), (0.98, 0.34), (0.98, 0.24), (0.8, 0.12), (0.8, 0)], 9, "cream")
place("engine_chimney", chimney)
print("CHIMNEY_TOP_GODOT", tuple(round(v, 2) for v in (top.x, top.z + 0.25, -top.y)))
print("NOSE_GODOT", tuple(round(v, 2) for v in (lambda p: (p.x, p.z, -p.y))(E(1.7, 0, 0))), "CAB", tuple(round(v, 2) for v in (lambda p: (p.x, p.z, -p.y))(E(-1.62, 0.8, 0.36))))

crane = engine  # behind the engine, lifting a wheel off for mending
base = ground_at(ENGINE[0] - 0.1, ENGINE[1] + 1.35, -0.2)
mast = base + UP * 3.0
tip = mast + (S * 1.25 + D * 1.5 + UP * 0.45)
for off in (D * 0.13, D * -0.13):
    pipe(crane, [base + off * 2.2, mast + off * 0.5], 0.05, 4, "ochre")
for k in range(5):
    a, b = (base.lerp(mast, k / 5 + q) for q in (0.0, 0.2))
    pipe(bits, [a + D * 0.26 * (1 - k / 7), b - D * 0.26 * (1 - (k + 1) / 7)], 0.028, 4, "ochre")
pipe(crane, [mast - (tip - mast) * 0.3, tip], 0.055, 4, "ochre")
pipe(bits, [mast + UP * 0.5, tip], 0.015, 3, "iron")
pipe(crane, [mast, mast + UP * 0.5], 0.045, 4, "ochre")
pipe(bits, [mast + UP * 0.5, mast - (tip - mast) * 0.3], 0.015, 3, "iron")
block(crane, mast - (tip - mast) * 0.27 - UP * 0.12, (0.3, 0.3, 0.3), None, "iron")
hook = tip - UP * 0.75
pipe(bits, [tip, hook], 0.014, 3, "iron")
spoked(crane, hook - UP * 0.5, S, 0.5, 0.13, 6, "red", n=11)

yard = bits  # what the tinkers have left about: a ladder, a workbench, scrap in Pell's neat piles, washing
for d in (0.05,):  # the ladder
    foot = E(d, 1.35, 0)
    foot.z = height(foot.x, foot.y) - 0.05
    head = E(d, 0.62, 0.66)
    for off in (-0.13, 0.13):
        pipe(yard, [foot + D * off, head + D * off + (head - foot) * 0.12], 0.026, 4, tint=WOOD_PALE, kind="cream")
    for k in range(1, 7):
        p = foot.lerp(head, k / 7)
        pipe(yard, [p - D * 0.13, p + D * 0.13], 0.02, 3, tint=WOOD, kind="cream")
for (x, y), kind in (((-6.9, 1.35), "teal"), ((-7.3, 1.0), "rust"), ((-6.55, 0.9), "cream")):
    p = ground_at(x, y)
    for k in range(4):
        block(yard, p + UP * (0.05 + 0.085 * k), (0.42 - 0.05 * k, 0.32 - 0.03 * k, 0.07), Matrix.Rotation(rng.uniform(-0.3, 0.3) + x, 3, "Z"), kind)
for x, y in ((-6.85, 3.6), (-6.6, 3.85)):  # drums
    turned(yard, ground_at(x, y, -0.05), UP, [(0, 0.17), (0.2, 0.17), (0.2, 0.185), (0.24, 0.185), (0.24, 0.17), (0.46, 0.17), (0.46, 0)], 10, rng.choice(("teal", "red", "ochre")))
gear(engine, ground_at(-9.7, 1.0, 0.35), (0.45, -1, 0.3), 0.8, 0.2, 10, back=False)
gear(engine, ground_at(-10.3, 1.35, 0.1), (-0.5, -1, 0.5), 0.55, 0.16, 9, "ochre", back=False)
line0, line1 = E(-1.9, 0.6, 0.85), ground_at(-10.9, 0.1, 1.15)
pipe(yard, [ground_at(-10.9, 0.1, -0.1), line1], 0.035, 5, tint=WOOD, kind="cream")
sag = lambda t: line0.lerp(line1, t) - UP * 0.5 * t * (1 - t)
pipe(yard, [sag(k / 5) for k in range(6)], 0.01, 3, tint=WOOD_PALE, kind="cream")
for k in range(5):
    a, b = sag(0.12 + 0.16 * k), sag(0.22 + 0.16 * k)
    drop = UP * rng.uniform(0.24, 0.4)
    c = CLOTHS[k % 4]
    yard.poly([a, b, b - drop, a - drop], METAL, c, [cell("cream", q, r) for q, r in ((0.3, 0.5), (0.6, 0.5), (0.6, 0.3), (0.3, 0.3))])
    yard.poly([a - drop, b - drop, b, a], METAL, times(c, 0.8), [cell("cream", q, r) for q, r in ((0.3, 0.3), (0.6, 0.3), (0.6, 0.5), (0.3, 0.5))])
place("old_engine", engine)  # the crane is part of it

# --- Wexa's crew's buggy, with a tall flag. Kept in its own colours: the island's rocks wear its material. -----
buggy = Piece(True)
bz = height(*BUGGY)
turn = Matrix.Rotation(math.radians(-28), 3, "Z")
at_ = lambda x, y, z: Vector((*BUGGY, bz)) + turn @ Vector((x, y, z))
block(buggy, at_(0, 0, 0.3), (0.95, 0.4, 0.06), turn, None, IRON_DARK)
block(buggy, at_(0.3, 0, 0.43), (0.42, 0.36, 0.2), turn, "teal", whole=True)
block(buggy, at_(-0.3, 0, 0.46), (0.3, 0.42, 0.26), turn, "red", whole=True)
block(buggy, at_(-0.08, 0, 0.42), (0.2, 0.3, 0.1), turn, None, WOOD)
for y in (-0.19, 0.19):  # a roll cage
    pipe(bits, [at_(0.12, y, 0.45), at_(0.02, y, 0.82), at_(-0.36, y, 0.84), at_(-0.46, y, 0.5)], 0.022, 4, "iron")
for x, r in ((0.36, 0.2), (-0.34, 0.26)):
    for y in (-0.31, 0.31):
        turned(buggy, at_(x, y - 0.08, r), turn @ Vector((0, 1, 0)), [(0, 0), (0, r * 0.94), (0.03, r), (0.13, r), (0.16, r * 0.94), (0.16, 0)],
               8, "iron", (0.42, 0.4, 0.42), False)
        for q in (-0.085, 0.085):
            turned(bits, at_(x, y, r), turn @ Vector((0, 1 if q > 0 else -1, 0)), [(0.1, r * 0.5), (0.1, 0)], 6, "ochre", WHITE, False)
turned(buggy, at_(0.5, 0, 0.44), turn @ Vector((1, 0, 0)), [(0, 0.08), (0.08, 0.1), (0.08, 0)], 8, "cream")
pipe(buggy, [at_(-0.44, 0.15, 0.4), at_(-0.5, 0.15, 1.5)], 0.014, 4, "cream")
wave = [at_(-0.5 - 0.12 * k, 0.15 + 0.05 * math.sin(k * 1.6), 1.49 - 0.015 * k) for k in range(5)]
for k in range(4):
    c = times(CLOTHS[0], 1.0 if k % 2 else 0.85)
    tail = lambda j: UP * (0.32 * (1 - j / 5))
    buggy.poly([wave[k], wave[k + 1], wave[k + 1] - tail(k + 1), wave[k] - tail(k)], PLAIN, c)
    buggy.poly([wave[k] - tail(k), wave[k + 1] - tail(k + 1), wave[k + 1], wave[k]], PLAIN, times(c, 0.85))
place("buggy", buggy)


# --- Banded sandstone: buttes and an arch past the dunes. ---------------------------------------------------------
def butte(s, x, y, r, tall, seed, long=1.0, turn=0.0):
    """A flat-topped tower of sandstone: cracked into buttresses, stepped by its hard beds, on a skirt of scree."""
    n, levels = 12, max(5, round(tall / 0.5))
    z0 = height(x, y) - 0.35
    rows = []
    for k in range(levels + 1):
        t = k / levels
        ring = []
        for i in range(n):
            a = TAU * i / n
            c, si = math.cos(a), math.sin(a)
            q = 1 + 0.34 * noise.noise(Vector((c * 1.1 + seed * 7, si * 1.1, 0.5 * t))) + 0.3 * noise.noise(Vector((c * 3.4, si * 3.4 + seed * 5, 0.6 * t)))
            q *= 1.0 - 0.2 * t + 0.75 * max(0.0, 0.24 - t) / 0.24                  # scree
            q *= 1 + 0.07 * (1 if (k + seed) % 3 == 0 else -0.5)                    # hard beds
            q *= 1 - 0.3 * smoothstep(0.62, 0.72, t) * smoothstep(-0.2, 0.6, math.cos(a - seed * 1.3))  # one shoulder is lower
            u, v = c * q * r * long, si * q * r
            wob = 0.1 * noise.noise(Vector((c * 2, si * 2, k * 1.3 + seed))) if 0 < k else 0
            ring.append(Vector((x + u * math.cos(turn) - v * math.sin(turn), y + u * math.sin(turn) + v * math.cos(turn), z0 + t * (tall + 0.35) + wob)))
        rows.append(ring)
    striped(s, rows, BANDS, seed)
    rim = [s.add(p, BANDS[3]) for p in rows[-1]]
    mid = sum(rows[-1], Vector()) / n + UP * 0.05
    cap = s.add(mid, BANDS[3])
    for i in range(n):
        s.face([rim[i], rim[(i + 1) % n], cap], PLAIN)


sandstone = Piece()  # far from the fields and never in front of them, so all one mesh
for k, (x, y, r, tall, long, turn) in enumerate(((-12.3, 3.0, 0.95, 4.1, 1.35, 0.9), (-13.2, 0.7, 0.62, 2.7, 1.3, 1.4), (-12.4, -1.5, 0.45, 1.7, 1.2, 0.4),
                                                 (-10.9, 5.0, 0.5, 2.5, 1.5, 0.1))):
    butte(sandstone, x, y, r, tall, k + 2, long, turn)

arch = sandstone  # one long span of rock, thick at the feet, bedded like the buttes
FOOT0, FOOT1 = Vector((-11.4, -3.9)), Vector((-8.7, -3.3))
SEG, N = 12, 7
along = (FOOT1 - FOOT0).normalized()
rows = []
for k in range(SEG + 1):
    a = math.pi * k / SEG
    reach = (FOOT1 - FOOT0).length / 2
    c = (FOOT0 + FOOT1) / 2 - along * math.cos(a) * reach
    mid = Vector((c.x, c.y, -0.1 + math.sin(a) ** 0.75 * (2.5 + 0.2 * math.cos(a))))
    radial = Vector((-along.x * math.cos(a), -along.y * math.cos(a), math.sin(a))).normalized()  # outward from the arch's middle
    out = Vector((-along.y, along.x, 0))
    thick = 0.3 + 0.42 * abs(math.cos(a)) ** 1.5
    ring = []
    for i in range(N):
        b = -TAU * i / N
        q = thick * (1 + 0.3 * noise.noise(Vector((math.cos(b) * 1.3 + 3, math.sin(b) * 1.3, k * 0.4))))
        ring.append(mid + radial * math.cos(b) * q * 0.9 + out * math.sin(b) * q * 1.15)
    rows.append(ring)
arch.grid(rows, [[bed(p, 1.0) for p in ring] for ring in rows], PLAIN, wrap=True, smooth=False)
place("sandstone", sandstone)


def boulder(s, at, size, colour, seed, mat=PLAIN, detail=1, squash=0.7, rough=0.5):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=size)
    ids = []
    for v in bm.verts:
        n = v.co.normalized()
        p = v.co * (1 + rough * noise.noise(n * 1.5 + Vector((seed * 3.7, 0, 0))))
        p.z *= squash
        ids.append(s.add(Vector(at) + p, times(colour, 0.72 + 0.28 * smoothstep(-0.6, 0.6, n.z))))
    for f in bm.faces:
        s.face([ids[c.index] for c in f.verts], mat)
    bm.free()


rocks = under  # and the timber: low clutter, all in one mesh with the machinery
for k, (x, y) in enumerate(((-6.5, -4.6), (-7.0, -4.95), (-10.2, -2.0), (-9.7, 4.7), (-7.2, 5.0), (-11.6, 1.0), (-8.6, -4.9), (-12.3, -3.0), (-6.4, 4.95), (5.4, 5.3))):
    boulder(bits, ground_at(x, y, 0.03), rng.uniform(0.16, 0.36), BANDS[k % 6], k + 3)
for k, (x, y) in enumerate(pebbles):
    boulder(bits, ground_at(x, y, 0.02), rng.uniform(0.07, 0.14), BANDS[k % 6], k + 40, detail=1)
for k in range(26):  # dry grass
    x, y = rng.uniform(-11, 5.5), rng.choice((rng.uniform(-5.6, -4.6), rng.uniform(4.6, 5.7), rng.uniform(-5, 5)))
    if deck_distance(x, y)[0] < 0.2 or math.hypot(x - ENGINE[0], y - ENGINE[1]) < 2.2:
        continue
    p = ground_at(x, y, -0.02)
    for j in range(5):
        a = rng.uniform(0, TAU)
        o = Vector((math.cos(a), math.sin(a), 0))
        w = Vector((-o.y, o.x, 0)) * 0.018
        c = linear(rng.choice(((214, 178, 104), (188, 150, 84), (228, 196, 128))))
        t = p + o * rng.uniform(0.08, 0.2) + UP * rng.uniform(0.16, 0.32)
        bits.poly([p - w, p + w, t], PLAIN, c)
        bits.poly([p + w, p - w, t], PLAIN, c)

# --- North: the timber yard, where the pine wood meets the wastes. ---------------------------------------------------
timber = rocks


def log(s, a, b, r):
    pipe(s, [a, b], r, 5, tint=WOOD, mat=PLAIN)
    d = (Vector(b) - Vector(a)).normalized()
    for p, q in ((Vector(a), -d), (Vector(b), d)):
        turned(s, p, q, [(0, r), (0.01, 0)], 5, tint=WOOD_PALE, mat=PLAIN, shade=False)


for x, y in ((-5.2, 5.75), (-0.9, 5.9), (1.3, 6.3), (5.0, 6.2), (-1.6, 6.6)):
    log(bits, (x, y, -0.1), (x, y, rng.uniform(0.18, 0.34)), rng.uniform(0.15, 0.22))
for row in range(2):
    for k in range(4 - row):
        y = 6.4 + (k - (3 - row) / 2) * 0.33
        x = rng.uniform(-0.08, 0.08)
        log(timber, (-4.1 + x, y, 0.16 + row * 0.28), (-2.6 + x, y, 0.16 + row * 0.28), 0.16)
cart = Piece()
cx, cy = 3.0, 6.25
block(cart, (cx, cy, 0.5), (1.3, 0.62, 0.09), None, "rust")
block(cart, (cx, cy + 0.2, 0.6), (1.3, 0.09, 0.12), None, "cream")
for x in (-0.4, 0.4):
    for y in (-0.38, 0.38):
        spoked(cart, (cx + x, cy + y, 0.3), (0, 1, 0), 0.3, 0.08, 4, "red", n=8)
gear(cart, (cx - 0.1, cy, 0.75), (0, 1, 0), 0.48, 0.03, 10, "iron", 0.1)
place("saw_cart", cart)


# --- East: scrap panels that slowly turn into a green hedge. ---------------------------------------------------------
fence, hedge = under, Piece()
n = 20
for k in range(n):
    y = 5.6 - 11.2 * k / (n - 1)
    t = k / (n - 1)
    if rng.random() > t * 1.05:
        tall = rng.uniform(0.42, 0.75)
        lean = Matrix.Rotation(rng.uniform(-0.14, 0.14), 3, "X") @ Matrix.Rotation(rng.uniform(-0.12, 0.12), 3, "Y")
        block(fence, (5.84, y, tall / 2 - 0.06), (0.05, rng.uniform(0.46, 0.62), tall), lean, rng.choice(("teal", "red", "cream", "ochre", "iron", "rust")), whole=True)
    if rng.random() < t + 0.08:
        boulder(hedge, (5.84 + rng.uniform(-0.07, 0.07), y, 0.24), rng.uniform(0.28, 0.4), rng.choice(GREENS), 60 + k, LEAF, 1, 0.95, 0.7)
for k in range(5):
    pipe(bits, [(5.88, 5.5 - 2.3 * k, -0.1), (5.88, 5.5 - 2.3 * k, 0.78)], 0.035, 5, "iron")
boulder(bits, (5.8, -0.2, 0.74), 0.06, linear((240, 130, 160)), 9)  # a flower tied to the last scrap
place("hedge", hedge)

# --- South: the leaking pipeline, dipping in and out of the sand, and the first almond trees. ---------------------------
line = under
for x0, x1, kind in ((-5.7, -3.1, "rust"), (-1.5, 1.3, "teal"), (2.9, 5.7, "rust")):
    pts = [(x0 + (x1 - x0) * q, -5.74 + 0.05 * math.sin(q * 3), z) for q, z in ((0, -0.2), (0.1, 0.06), (0.24, 0.16), (0.76, 0.16), (0.9, 0.06), (1, -0.2))]
    pipe(line, pts, 0.13, 5, kind)
    for q in (0.27, 0.73):
        turned(bits, (x0 + (x1 - x0) * q - 0.05, -5.74 + 0.05 * math.sin(q * 3), 0.16), (1, 0, 0), [(0, 0.13), (0, 0.19), (0.1, 0.19), (0.1, 0.13)], 8, "iron", WHITE, False)
for x in (-3.0, 1.4, 2.8):  # puddles where it leaks
    m = line.add((x, -5.8, 0.03), linear((96, 134, 140)))
    ring = [line.add((x + math.cos(TAU * k / 12) * 0.34 * (1 + 0.2 * math.sin(k * 2.1 + x)), -5.8 + math.sin(TAU * k / 12) * 0.17, 0.02), linear((112, 72, 60))) for k in range(12)]
    for k in range(12):
        line.face([ring[k], ring[(k + 1) % 12], m], PLAIN)
place("machinery", under)  # everything low, all in one


def almond(x, y, tall, seed):
    """An almond in flower. The round island's fill copies these by name."""
    r = random.Random(seed)
    s = Piece()
    bark = linear((104, 74, 60))
    fork = Vector((x + 0.06, y, tall * 0.42))
    pipe(s, [(x, y, -0.1), fork], 0.055, 5, tint=bark, mat=LEAF)  # all one material, so a tree is one draw
    for k in range(5):
        a = TAU * k / 5 + r.uniform(-0.3, 0.3)
        end = fork + Vector((math.cos(a) * tall * 0.24, math.sin(a) * tall * 0.2, tall * r.uniform(0.2, 0.38)))
        pipe(s, [fork, end], 0.025, 3, tint=bark, mat=LEAF)
        boulder(s, end + UP * 0.05, tall * r.uniform(0.11, 0.16), BLOSSOM[k % 3], seed * 9 + k, LEAF, 1, 0.75, 0.8)
    boulder(s, fork + UP * tall * 0.44, tall * 0.17, BLOSSOM[0], seed * 9 + 7, LEAF, 1, 0.75, 0.8)
    return s


for k, (x, y, tall) in enumerate(((-5.65, -6.7, 1.5), (-2.0, -7.0, 1.3), (5.6, -6.7, 1.6))):
    place(f"almond_{k}", almond(x, y, tall, 90 + k))

place("bits", bits)

# --- Where people may walk: the lanes between the decks and out to the engine. ---------------------------------------------
nav = Piece()


def lane(a, b, half=0.28):
    a, b = Vector((*a, 0)), Vector((*b, 0))
    d = (b - a).normalized()
    side = Vector((-d.y, d.x, 0)) * half
    count = round((b - a).length / 0.5)
    rows = []
    for k in range(count + 1):
        p = a.lerp(b, k / count)
        rows.append([Vector((q.x, q.y, height(q.x, q.y) + 0.02)) for q in (p + side, p - side)])
    nav.grid(rows, [[WHITE] * 2] * len(rows), PLAIN)


for q in (-2.0, 2.0):
    lane((q, 5.9), (q, -5.6))
    lane((-6.6, q), (5.6, q))
lane((-6.2, 4.5), (-6.2, -4.5))
lane((-6.2, 1.0), (-9.4, 0.4))
nav_object = place("lanes-navmesh", nav)

# Every closed shape faces outward.
for me in {o.data for o in scene.collection.objects if o.type == "MESH"}:
    bm = bmesh.new()
    bm.from_mesh(me)
    if me.name in ("ground", "dunes_west", "lanes-navmesh"):
        for f in bm.faces:
            if f.normal.z < 0:
                f.normal_flip()
    bm.to_mesh(me)
    bm.free()

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
        print(f"  {o.name:20} {len(o.data.loop_triangles):6} triangles, {len(o.data.materials)} materials, {o.dimensions.z:.2f} m")
print("TRIS land", total, "objects", len(scene.collection.objects))

for d in (os.path.join(art, "models"), os.path.join(repo, "assets/art/rust_wastes")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/rust_wastes.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/rust_wastes/rust_wastes.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)
