"""Build the jungle falls land to docs/import-format.md.

    Blender -b -P art/lands/jungle_falls/scripts/jungle_falls_land.py

Needs the textures from jungle_falls_textures.py. Writes models/jungle_falls.blend and
assets/art/jungle_falls/jungle_falls.glb. Run art/tools/lighten_land.py jungle_falls after it,
import, then the four bakes in tools/world (terrain, shade, shadows, walk).

An Amazon jungle (decision, 23 Dec). The fields are nine mossy slabs of stone that the roots under
them have lifted, each at its own height and leaning its own way, standing in a jade river. Leafy
banks close the river in. A flat-topped red-brown mountain stands on the east side, where the
play view sees it, and one tall thin fall drops down its face into the river. Two kapoks with
buttress roots and flat crowns tower at the sides, smaller broad-leaved trees between them. The
village green's canal comes in at the north edge on the east side. No palms.

Made light for phones: leaves are solid shapes, not cut-out cards, low plants are one mesh, and
every tree is one mesh with a crown and a trunk.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Euler, Vector, noise

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
from kit import linear  # noqa: E402
from jungle_falls_land_layout import (FALL_FOOT, FALL_TURN, HALF, ISLETS, KAPOKS, LANES_X, LANES_Y, MH, MR, MX, MY,  # noqa: E402
                                      PLATFORMS, TREES, WATER_Z, bank, height, smoothstep)

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/jungle_falls")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(23)
TAU = 2 * math.pi


def material(name, picture=None, vcol=True, culling=True):
    """Vertex colours, a picture, or the picture tinted by the vertex colours."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = culling
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    colour = None
    if vcol:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        colour = a.outputs["Color"]
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(tex, picture))
        if colour:
            mix = n.new("ShaderNodeMix")
            mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
            mix.inputs["Factor"].default_value = 1
            link(t.outputs["Color"], mix.inputs["A"])
            link(colour, mix.inputs["B"])
            colour = mix.outputs["Result"]
        else:
            colour = t.outputs["Color"]
    link(colour, bsdf.inputs["Base Color"])
    return m


# The game's import script picks each material's shader by the start of its name.
GROUND = material("ground", "ground.png", vcol=False)
MOSS = material("moss-vcol", "moss.png")                     # the platforms' tops, where the marks stand
ROCK = material("rock-vcol", "rock.png")                     # their sides, and the mountain
BARK = material("bark-vcol", "bark.png")                     # the roots under them
CROWN = material("tufts-crown-vcol", "crown.png", culling=False)  # trees: these sway as one
TRUNK = material("tufts-bark-vcol", "bark.png")
LEAF = material("meadow-vcol", culling=False)                # low plants, each bending from its own foot
FALL = material("fall", "fall.png", vcol=False, culling=False)
WATER = material("water-vcol")
PLAIN = material("plain-vcol")

JADE, JADE_DEEP, FOAM = linear((64, 178, 150)), linear((28, 122, 112)), linear((226, 246, 240))
STONE, CLIFF, CLIFF_DARK = linear((255, 236, 204)), linear((250, 218, 196)), linear((208, 170, 148))
WOOD, PALE = linear((190, 150, 112)), linear((250, 236, 212))
GREENS = [linear((92, 158, 58)), linear((66, 134, 58)), linear((128, 182, 70)), linear((52, 116, 62))]
RED, ORANGE = linear((220, 44, 34)), linear((244, 128, 44))
MOSSY = [linear((112, 150, 62)), linear((134, 168, 70)), linear((92, 128, 58))]


def times(c, k):
    return tuple(min(1.0, v * k) for v in c)


def mixed(a, b, t):
    return tuple(p + (q - p) * t for p, q in zip(a, b))


class Piece:
    """Welded points and faces, with a colour per point and a picture spot per corner."""

    def __init__(self):
        self.points, self.colours, self.faces = [], [], []

    def add(self, p, colour):
        self.points.append(tuple(p))
        self.colours.append(colour)
        return len(self.points) - 1

    def face(self, corners, mat, uvs=None, smooth=True):
        self.faces.append((tuple(corners), mat, uvs or [(0, 0)] * len(corners), smooth))

    def grid(self, rows, colours, mat, uv=None, wrap=False, smooth=True):
        """Faces between rows of points; uv(row, column) gives the picture spot."""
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


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


def limb(s, points, radii, mat, colour, sides=5, foot_dark=1.0, wood=1.0):
    """A root, branch or trunk through the points, closed by its last radius being small."""
    points = [Vector(p) for p in points]
    rows, cols = [], []
    side = None
    for k, p in enumerate(points):
        d = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
        side = (side - d * side.dot(d)).normalized() if side else d.orthogonal().normalized()
        up = d.cross(side)
        rows.append([p + (side * math.cos(TAU * i / sides) + up * math.sin(TAU * i / sides)) * radii[k] for i in range(sides)])
        t = k / (len(points) - 1)
        cols.append([times(colour, (foot_dark + (1 - foot_dark) * t) * (0.86 + 0.14 * math.sin(TAU * i / sides + 1))) for i in range(sides)])
    s.grid(rows, cols, mat, lambda j, i: (i / sides * wood, j * 0.35), wrap=True)


def leaf(s, foot, length, angle, colour, wide=0.2, rise=1.1, droop=1.05, base=0.0, steps=3, mat=None):
    """One solid leaf folded along its midrib, arching out from its foot. Its picture spot holds
    each point's height over the foot, which is how the game knows how far to bend it."""
    c, si = math.cos(angle), math.sin(angle)
    foot = Vector(foot)
    rows, cols, ups = [], [], []
    for k in range(steps + 1):
        t = k / steps
        out, up = length * t * 0.85, length * (rise * t - droop * t * t)
        w = length * wide * math.sin(math.pi * min(1.0, 0.08 + 0.9 * t)) if k < steps else 0.004
        mid = foot + Vector((c * out, si * out, up))
        across = Vector((-si, c, 0)) * w
        lift = Vector((0, 0, w * 0.35))
        rows.append([mid - across + lift, mid, mid + across + lift])
        k_light = 0.5 + 0.55 * t
        cols.append([times(colour, k_light), times(colour, k_light * 1.3), times(colour, k_light * 0.88)])
        ups.append(base + max(0.02, out * 0.5 + max(up, 0)))
    if mat is None:
        s.grid(rows, cols, LEAF, lambda j, i: (ups[j], 0))
    else:  # on a tree: the broad leaf in the crown picture
        a, b = Vector((0.235, 0.5)), Vector((0.375, 0.815))
        cross = Vector((-(b - a).y, (b - a).x)).normalized() * 0.055
        s.grid(rows, [[times((0.9, 1, 0.85), 0.5 + 0.35 * j / steps)] * 3 for j in range(steps + 1)], mat,
               lambda j, i: tuple(a.lerp(b, j / steps) + cross * (i - 1)))


def plant(s, at, size, colour, leaves=6, steps=3, wide=None):
    turn = rng.uniform(0, TAU)
    for i in range(leaves):
        leaf(s, at, size * rng.uniform(0.75, 1.2), turn + i / leaves * TAU + rng.uniform(-0.25, 0.25),
             times(colour, rng.uniform(0.85, 1.15)), wide or rng.uniform(0.17, 0.25), rng.uniform(1.0, 1.35), steps=steps)


def heliconia(s, at, size):
    """A stem of red and orange claws, the jungle's bright flower."""
    at = Vector(at)
    a = rng.uniform(0, TAU)
    for i in range(5):
        z = size * (0.42 + 0.13 * i)
        reach = size * 0.24 * (1 - i * 0.14) * (1 if i % 2 else -1)
        d = Vector((math.cos(a), math.sin(a), 0))
        root, tip = at + Vector((0, 0, z)), at + d * reach + Vector((0, 0, z + size * 0.12))
        ids = [s.add(root + Vector((0, 0, -0.03)), RED), s.add(tip, ORANGE), s.add(root + Vector((0, 0, size * 0.1)), RED)]
        s.face(ids, LEAF, [(z, 0)] * 3)
    ids = [s.add(at + Vector((-0.015, 0, 0)), GREENS[1]), s.add(at + Vector((0.015, 0, 0)), GREENS[1]), s.add(at + Vector((0, 0, size)), RED)]
    s.face(ids, LEAF, [(0, 0), (0, 0), (size, 0)])


def crown_blob(s, centre, radius, squash, tint, seed, detail=2, mat=None, scale=0.8):
    """A lumpy mass of leaves: smooth, the leaf picture wrapped over it, darker underneath."""
    mat = mat or CROWN
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1)
    centre = Vector(centre)
    ids = []
    for v in bm.verts:
        n = v.co.normalized()
        k = 1 + 0.42 * noise.noise(n * 1.7 + Vector((seed * 7.3, 0, 0))) + 0.2 * noise.noise(n * 4 + Vector((0, seed * 3.1, 0)))
        p = Vector((n.x * k, n.y * k, n.z * k * squash)) * radius
        if n.z < -0.2:
            p.z *= 0.55  # flatter underneath
        light = 0.42 + 0.58 * smoothstep(-0.55, 0.65, n.z)
        ids.append((s.add(centre + p, times(tint, light)), centre + p))
    for f in bm.faces:
        n = f.normal
        axis = max(range(3), key=lambda a: abs(n[a]) * (1.25 if a == 2 else 1))
        u, v = [(1, 2), (0, 2), (0, 1)][axis]
        s.face([ids[c.index][0] for c in f.verts], mat,
               [(ids[c.index][1][u] * scale + seed * 0.37, ids[c.index][1][v] * scale) for c in f.verts])
    bm.free()


# --- Fields: the middle of each platform's top, at its height and tilt (#185). --------------------
def pose(i):
    x, y, h, ax, ay, yaw = PLATFORMS[i]
    return Vector((x, y, h)), Euler((math.radians(ay), math.radians(-ax), math.radians(yaw)))


for i in range(9):
    at, turn = pose(i)
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location, e.rotation_euler = at, turn
    scene.collection.objects.link(e)

# --- Ground and water. ----------------------------------------------------------------------------
STEP = 0.3
ground = Piece()
n = round(12 / STEP)
spots = {}
for i in range(n + 1):
    for j in range(n + 1):
        x, y = -6 + i * STEP, -6 + j * STEP
        spots[i, j] = ground.add((x, y, height(x, y)), (1, 1, 1))
for i in range(n):
    for j in range(n):
        corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        if max(ground.points[spots[c]][2] for c in corners) > WATER_Z - 0.12:  # the rest is under the river
            ground.face([spots[c] for c in corners], GROUND, [(c[0] / n, c[1] / n) for c in corners])
place("ground", ground.mesh("ground"))

water = Piece()
STEP = 0.5
n = round(12 / STEP)
spots = {}
for i in range(n + 1):
    for j in range(n + 1):
        x, y = -6 + i * STEP, -6 + j * STEP
        near = smoothstep(0.0, 0.5, bank(x, y))
        under = min(math.hypot(x - p[0], y - p[1]) for p in PLATFORMS)
        c = mixed(JADE_DEEP, JADE, max(near, smoothstep(1.0, 2.1, under)))
        c = mixed(c, FOAM, 0.85 * (1 - smoothstep(0.15, 1.0, math.hypot(x - FALL_FOOT[0], y - FALL_FOOT[1]))))
        spots[i, j] = water.add((x, y, WATER_Z), c)
for i in range(n):
    for j in range(n):
        corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        if min(bank(-6 + c[0] * STEP, -6 + c[1] * STEP) for c in corners) < 0.92:
            water.face([spots[c] for c in corners], WATER)
place("water", water.mesh("water"))

# --- The platforms: moss over a slab of stone, held up by roots. ----------------------------------
SIDES = 28
MOSS_TINTS = [(1, 1, 0.9), (0.86, 0.96, 0.9), (1, 0.95, 0.75), (0.8, 0.92, 0.8), (0.94, 1, 0.8)]


def rim(a):
    """How far out the slab's edge is at an angle: a square with well rounded corners."""
    c, s = math.cos(a), math.sin(a)
    return HALF * (abs(c) ** 6 + abs(s) ** 6) ** (-1 / 6)


def platform(s, i, plants):
    at, turn = pose(i)
    turn = turn.to_matrix()
    here_ = lambda x, y, z: at + turn @ Vector((x, y, z))
    wob = lambda a, k: 0.055 * noise.noise(Vector((math.cos(a) * 2.4 + i * 5, math.sin(a) * 2.4, k)))
    angles = [TAU * k / SIDES for k in range(SIDES)]

    def ring(share, z, k, rough=1.0, drip=0.0):
        out = []
        for a in angles:
            r = rim(a) * share + wob(a, k) * rough * 2
            out.append(here_(math.cos(a) * r, math.sin(a) * r, z - drip * max(0.0, noise.noise(Vector((a * 2.1, i * 3.3, k))) + 0.25)))
        return out

    # the moss: nearly flat where the mark stands, rolling over the rim and dripping down unevenly
    rows = [ring(0.36, 0.0, 0, 0), ring(0.8, 0.0, 0, 0.3), ring(0.97, -0.02, 1), ring(1.03, -0.09, 1), ring(1.035, -0.17, 1, 1, 0.3)]
    shade = MOSS_TINTS[i % len(MOSS_TINTS)]
    cols = [[times(shade, k)] * SIDES for k in (1.0, 1.0, 0.92, 0.72, 0.5)]
    flat = [[turn.transposed() @ (p - at) for p in r] for r in rows]
    spot = lambda j, k: (flat[j][k % SIDES].x * 0.4 + i * 0.31, flat[j][k % SIDES].y * 0.4 + i * 0.17)
    ids = s.grid(rows, cols, MOSS, spot, wrap=True)
    mid = s.add(here_(0, 0, 0), shade)
    for k in range(SIDES):
        s.face([ids[0][(k + 1) % SIDES], ids[0][k], mid], MOSS, [spot(0, k + 1), spot(0, k), (i * 0.31, i * 0.17)])
    # the stone: two worn courses, narrowing underneath
    rows = [ring(1.0, -0.1, 2), ring(1.0, -0.28, 3, 1.4), ring(0.94, -0.32, 3, 1.4), ring(0.96, -0.46, 4, 1.6), ring(0.7, -0.6, 5)]
    cols = [[times(STONE, k)] * SIDES for k in (0.95, 0.85, 0.6, 0.62, 0.3)]
    run = 4 * 2 * HALF * 0.55
    s.grid(rows, cols, ROCK, lambda j, k: (k / SIDES * round(run), (0, 0.2, 0.25, 0.4, 0.55)[j]), wrap=True, smooth=False)

    # the root mass under it: a fluted trunk of grown-together roots, flaring into the river
    low = -0.32
    rows, cols = [], []
    top = at.z - 0.5
    flutes = 18
    for t, r in ((0, 1.08), (0.4, 0.86), (0.75, 0.94), (1, 1.26)):
        ring_ = []
        for k in range(flutes):
            a = TAU * (k + 0.35 * t * math.sin(i * 2 + k)) / flutes
            q = r * (1.1 if k % 2 else 0.86) * (1 + 0.1 * math.sin(k * 2.6 + i))
            under = at + turn @ Vector((math.cos(a) * q, math.sin(a) * q, -0.48))
            ring_.append(Vector((under.x, under.y, under.z + (low - under.z) * t)) if t < 0.2 else
                         Vector((at.x + math.cos(a) * q, at.y + math.sin(a) * q, top + (low - top) * t)))
        rows.append(ring_)
        cols.append([times(WOOD, (0.8 if k % 2 else 0.36) * (0.62 + 0.38 * math.sin(math.pi * min(t, 0.9)))) for k in range(flutes)])
    s.grid(rows, cols, BARK, lambda j, k: (k / 3, j * 0.6), wrap=True)
    # roots that part from it, hug the slab's belly and snake out into the water
    for k in range(7):
        a = TAU * k / 7 + rng.uniform(-0.25, 0.25) + 0.4
        r = rim(a)
        swing = rng.choice((-1, 1)) * rng.uniform(0.25, 0.5)
        d = lambda q, b=0.0: Vector((math.cos(a + b), math.sin(a + b), 0)) * q
        grip = at + turn @ (d(r * 0.95) + Vector((0, 0, -0.42)))
        waist = Vector((at.x, at.y, 0)) + d(r * 0.74, swing * 0.5)
        waist.z = low + (grip.z - low) * 0.55
        toe = Vector((at.x, at.y, 0)) + d(r * rng.uniform(0.92, 1.0), swing)
        toe.z = WATER_Z + 0.07
        tip = Vector((at.x, at.y, 0)) + d(r * rng.uniform(1.12, 1.28), swing * 1.3)
        tip.z = low
        limb(s, [grip, waist, toe, tip], [rng.uniform(0.12, 0.17), rng.uniform(0.12, 0.16), 0.1, 0.05], BARK, WOOD, 5, 0.7)
    # a few thick ones curl up over the rim and die out in the moss, clear of the mark
    for k in range(4):
        a = TAU * k / 4 + rng.uniform(-0.55, 0.55) + i
        b = a + rng.uniform(-0.3, 0.3)
        p = lambda ang, q, z: here_(math.cos(ang) * rim(ang) * q, math.sin(ang) * rim(ang) * q, z)
        limb(s, [p(b, 0.78, -0.03), p(b, 0.9, 0.05), p(a, 1.03, 0.04), p(a, 1.09, -0.16), p(a, 1.05, -0.45), p(a, 0.8, -0.75)],
             [0.025, 0.055, 0.08, 0.1, 0.12, 0.13], BARK, WOOD, 5)
    # tufts of leaves in the rim's crooks
    for k in range(5):
        a = rng.uniform(0, TAU)
        foot = here_(math.cos(a) * rim(a) * 0.99, math.sin(a) * rim(a) * 0.99, -0.05)
        for _ in range(4):
            leaf(plants, foot, rng.uniform(0.26, 0.42), a + rng.uniform(-1.1, 1.1), rng.choice(GREENS[:3]), 0.17, 1.0, 1.25, steps=2)


low_plants = Piece()
stands = Piece()
for i in range(9):
    platform(stands, i, low_plants)
place("platforms", stands.mesh("platforms"))

# --- The mountain: flat-topped, steep, banded red-brown rock, green on top. ------------------------
mountain = Piece()
AROUND, UP = 24, 13


def cliff_radius(a, t):
    out = Vector((math.cos(a), math.sin(a)))
    r = MR * (1.08 - 0.1 * t + 0.3 * max(0.0, 0.14 - t) / 0.14)              # steep, on a skirt of fallen rock
    r *= 1 + 0.16 * noise.noise(Vector((out.x * 1.6, out.y * 1.6, 4))) + 0.24 * noise.noise(Vector((out.x * 4, out.y * 4, t * 0.7)))
    r *= 1 + 0.045 * (1 if math.sin(t * 17 + 0.6) > 0 else -1)               # hard ledges
    away = max(0.0, math.cos(a - FALL_TURN + 2.6))                           # a lower shoulder behind the fall
    r *= 1 + 0.34 * away * (1 - smoothstep(0.52, 0.6, t))
    return r * (1 - 0.18 * max(0.0, 1 - abs((a - FALL_TURN + math.pi) % TAU - math.pi) / 0.4))  # the fall's gully


rows, cols = [], []
for k in range(UP + 1):
    t = k / UP
    z = -0.3 + (MH + 0.3) * t
    rows.append([Vector((MX + math.cos(TAU * j / AROUND) * cliff_radius(TAU * j / AROUND, t),
                         MY + math.sin(TAU * j / AROUND) * cliff_radius(TAU * j / AROUND, t),
                         z + (0.12 * noise.noise(Vector((j * 0.9, k, 2))) if 0 < k else 0))) for j in range(AROUND)])
    band = 0.5 + 0.5 * math.sin(t * 17 + 0.6)
    cols.append([times(mixed(CLIFF_DARK, CLIFF, band * 0.75 + 0.25 * rng.random()), 0.8 + 0.25 * t) for _ in range(AROUND)])
ids = mountain.grid(rows, cols, ROCK, lambda j, k: (k / AROUND * 3, j / UP * 2.4), wrap=True, smooth=False)
cap = mountain.add((MX, MY, MH + 0.05), GREENS[1])
for j in range(AROUND):
    mountain.face([ids[-1][j], ids[-1][(j + 1) % AROUND], cap], ROCK, [(0, 0), (0.2, 0), (0.1, 0.1)])
for k in range(7):  # the wood on its top, open where the fall leaves
    a = FALL_TURN + 0.95 + k * (TAU - 1.9) / 6
    d = MR * 0.62
    crown_blob(mountain, (MX + math.cos(a) * d, MY + math.sin(a) * d, MH + 0.02), rng.uniform(0.24, 0.36), 0.75,
               (1, 1, rng.uniform(0.75, 0.95)), 20 + k, 1)
crown_blob(mountain, (MX, MY + 0.12, MH + 0.12), 0.42, 0.8, (0.92, 1, 0.85), 29, 1)
for k in range(4):  # on its shoulder
    a = FALL_TURN - 2.6 + (k - 1.5) * 0.55
    crown_blob(mountain, (MX + math.cos(a) * MR * 1.08, MY + math.sin(a) * MR * 1.08, MH * 0.57), rng.uniform(0.32, 0.44), 0.8, (0.95, 1, 0.8), 34 + k, 1)
for k in range(9):  # and green on its ledges
    a, t = FALL_TURN + rng.uniform(0.6, TAU - 0.6), rng.uniform(0.12, 0.82)
    r = cliff_radius(a, t) * 0.98
    crown_blob(mountain, (MX + math.cos(a) * r, MY + math.sin(a) * r, MH * t), rng.uniform(0.2, 0.36), 0.8, (0.9, 0.95, 0.8), 40 + k, 1)

# --- The Hidden Fall: from the notch in its top down to the river. Part of the mountain's mesh, so
# both fade together when they stand in front of a neighbour's fields. ---------------------------------
d = Vector((math.cos(FALL_TURN), math.sin(FALL_TURN), 0))
side = Vector((-d.y, d.x, 0))
rows = []
COUNT = 12
foot = Vector((*FALL_FOOT, WATER_Z))
for k in range(COUNT + 1):
    t = k / COUNT
    z = MH + 0.1 - (MH + 0.1 - WATER_Z) * t
    face_ = Vector((MX, MY, 0)) + d * (max(cliff_radius(FALL_TURN + q, max(0, 1 - t)) for q in (-0.3, 0, 0.3)) + 0.05)
    out = face_ + d * (0.06 + 0.08 * t)
    if k == 0:
        out = face_ - d * 0.35
    w = 0.13 + 0.17 * t
    rows.append([Vector((out.x, out.y, z)) + side * w * q + d * 0.09 * (1 - q * q) for q in (-1, 0, 1)])
mountain.grid(rows, [[(1, 1, 1)] * 3] * (COUNT + 1), FALL, lambda j, i: (i / 2, -j / COUNT * 3.2 + 3.2))
place("mountain", mountain.mesh("mountain"))


# --- The kapoks. -----------------------------------------------------------------------------------
def kapok(tall, seed):
    s = Piece()
    r = 0.24
    limb(s, [(0, 0, -0.1), (0.04, 0.02, tall * 0.4), (0, 0, tall * 0.86)], [r * 1.25, r, r * 0.62], TRUNK, PALE, 7, 0.75, 2)
    for k in range(6):  # buttress roots, tall thin fins
        a = TAU * k / 6 + rng.uniform(-0.2, 0.2)
        reach, up = rng.uniform(0.6, 0.85), tall * rng.uniform(0.2, 0.3)
        c, si = math.cos(a), math.sin(a)
        rows = []
        for t in (0, 0.3, 0.65, 1):
            q = r * 0.6 + reach * t
            zz = up * (1 - t) ** 2 + 0.02
            for_ = lambda w, z: Vector((c * q - si * w, si * q + c * w, z))
            rows.append([for_(-0.07, -0.25), for_(-0.03, zz), for_(0.03, zz), for_(0.07, -0.25)])
        s.grid(rows, [[times(PALE, 0.62), PALE, PALE, times(PALE, 0.62)]] * 4, TRUNK, lambda j, i: (i / 3, j * 0.4))
    top = tall * 0.86
    for k in range(5):  # a flat spreading crown on a few big limbs
        a = TAU * k / 5 + rng.uniform(-0.2, 0.2)
        d = rng.uniform(0.72, 0.9)  # a crown over a field's middle would count as its top
        end = Vector((math.cos(a) * d, math.sin(a) * d, top + rng.uniform(-0.1, 0.12)))
        limb(s, [(0, 0, top - 0.55), end * 0.55 + Vector((0, 0, top * 0.45 - 0.12)), end], [0.13, 0.09, 0.05], TRUNK, PALE, 4)
        tint = (rng.uniform(0.88, 1), 1, rng.uniform(0.75, 0.9))
        crown_blob(s, end + Vector((0, 0, 0.12)), rng.uniform(0.58, 0.7), 0.55, tint, seed * 10 + k, 2 if k < 3 else 1)
        if k % 2 == 0:  # lianas
            f = Vector((end.x * 1.12, end.y * 1.12, 0))
            limb(s, [f + Vector((0, 0, top)), f + Vector((0.05, 0, top * 0.75)), f + Vector((0, 0.03, top * rng.uniform(0.4, 0.55)))],
                 [0.022, 0.018, 0.012], TRUNK, GREENS[1], 3)
    crown_blob(s, (0, 0, top + 0.34), 0.85, 0.55, (1, 1, 0.85), seed * 10 + 9, 2)
    return s


for k, (x, y, tall) in enumerate(KAPOKS):
    place(f"kapok_{k}", kapok(tall, k + 3).mesh(f"kapok_{k}"), (x, y, max(0.0, height(x, y))), rng.uniform(0, TAU))


# --- Smaller broad-leaved trees. The round island's fill copies these by name. ----------------------
def tree(seed):
    """A tree 3 m tall; each one placed is scaled from it."""
    s = Piece()
    lean = Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 0))
    limb(s, [(0, 0, -0.15), lean * 0.4 + Vector((0, 0, 1.0)), lean + Vector((0, 0, 2.1))], [0.13, 0.08, 0.05], TRUNK, PALE, 5, 0.7)
    tint = [(1, 1, 0.8), (0.8, 0.95, 0.85), (1, 0.94, 0.7), (0.86, 1, 0.8)][seed % 4]
    for k in range(3):
        a = TAU * k / 3 + seed
        crown_blob(s, lean + Vector((math.cos(a) * 0.48, math.sin(a) * 0.48, 1.95 + 0.17 * k)), rng.uniform(0.58, 0.72), 0.68, tint,
                   seed * 5 + k, 1 if k else 2, scale=0.95)
    crown_blob(s, lean + Vector((0, 0, 2.5)), 0.6, 0.7, tint, seed * 5 + 4, 1, scale=0.95)
    for k in range(11):  # broad leaves breaking its outline
        a = TAU * k / 11 + rng.uniform(-0.2, 0.2)
        q = rng.uniform(0.62, 0.85)
        z = rng.uniform(1.75, 2.75)
        q *= 1.05 - 0.45 * max(0.0, z - 2.1)
        leaf(s, lean + Vector((math.cos(a) * q, math.sin(a) * q, z)), rng.uniform(0.42, 0.6), a, GREENS[0], 0.24, 0.6, 1.0,
             steps=3, mat=CROWN)
    return s.mesh(f"jungle_tree_{seed}")


shapes = [tree(k) for k in range(4)]
for k, (x, y, tall, shape, turn) in enumerate(TREES):
    top = max(v.co.z for v in shapes[shape].vertices)
    o = place(f"jungle_tree_{k}", shapes[shape], (x, y, max(0.0, height(x, y))), turn)
    o.scale = [tall / top] * 3

# --- The banks: broad leaves, heliconias, mossy stones and fallen logs. ------------------------------


def clear(x, y, pad):
    for p in PLATFORMS:
        if max(abs(x - p[0]), abs(y - p[1])) < HALF + pad:
            return False
    return math.hypot(x - MX, y - MY) > MR + 0.15 and math.hypot(x - FALL_FOOT[0], y - FALL_FOOT[1]) > 0.7


placed = []
for _ in range(900):
    x, y = rng.uniform(-5.95, 5.95), rng.uniform(-5.95, 5.95)
    if len(placed) >= 74 or bank(x, y) < 0.35 or not clear(x, y, 0.12):
        continue
    if min((math.hypot(x - a, y - b) for a, b in placed), default=9) < 0.42:
        continue
    placed.append((x, y))
    at = Vector((x, y, height(x, y) - 0.03))
    if len(placed) % 6 == 0:
        heliconia(low_plants, at, rng.uniform(0.6, 0.85))
        plant(low_plants, at, 0.4, GREENS[1], 4)
    else:
        plant(low_plants, at, rng.uniform(0.42, 0.85), rng.choice(GREENS), rng.randrange(5, 8), wide=rng.choice((0.13, 0.2, 0.25)))
place("ferns_and_leaves", low_plants.mesh("ferns_and_leaves"))


def boulder(s, at, size, colour, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
    ids = []
    for v in bm.verts:
        n = v.co.normalized()
        p = v.co * (1 + 0.5 * noise.noise(n * 1.5 + Vector((seed * 3.7, 0, 0))))
        p.z *= 0.65
        ids.append(s.add(Vector(at) + p, mixed(colour, rng.choice(MOSSY), smoothstep(0.35, 0.8, n.z))))
    for f in bm.faces:
        s.face([ids[c.index] for c in f.verts], PLAIN, smooth=False)
    bm.free()


GREY = linear((150, 138, 116))
edge = Piece()  # low mossy mounds; the round island's ground wears this material (art/island/scripts/island_edges.py)
for k in range(9):
    at = Vector((-5.4 + k * 1.35 + rng.uniform(-0.2, 0.2), -5.9, 0.1))
    count, r = 9, rng.uniform(0.3, 0.55)
    top = edge.add(at + Vector((0, 0, 0.16)), (0.9, 1, 0.85))
    ring = [edge.add(at + Vector((math.cos(TAU * j / count) * r, math.sin(TAU * j / count) * r * 0.7, -0.12)), (0.6, 0.7, 0.55)) for j in range(count)]
    for j in range(count):
        three = (ring[j], ring[(j + 1) % count], top)
        edge.face(three, MOSS, [(edge.points[q][0] * 0.4, edge.points[q][1] * 0.4) for q in three])
place("south_edge", edge.mesh("south_edge"))
stones = Piece()
for k in range(26):
    for _ in range(40):
        x, y = rng.uniform(-5.8, 5.8), rng.uniform(-5.6, 5.8)
        if 0.05 < bank(x, y) < 0.6 and clear(x, y, 0.08):
            boulder(stones, (x, y, max(height(x, y), WATER_Z - 0.05)), rng.uniform(0.1, 0.24), GREY, 20 + k)
            break
for k in range(5):  # rocks round the foot of the fall
    a = FALL_TURN + (k - 2) * 0.62
    boulder(stones, (FALL_FOOT[0] + math.cos(a) * 0.55, FALL_FOOT[1] + math.sin(a) * 0.4 - 0.05, WATER_Z), rng.uniform(0.12, 0.2), GREY, 60 + k)
place("bank_stones", stones.mesh("bank_stones"))

# --- Where people may walk (docs/import-format.md). ---------------------------------------------------
nav = Piece()


def lane(a, b, half=0.3):
    a, b = Vector((*a, 0)), Vector((*b, 0))
    d = (b - a).normalized()
    across = Vector((-d.y, d.x, 0)) * half
    count = round((b - a).length / 0.5)
    rows = [[a.lerp(b, k / count) + across * q + Vector((0, 0, 0.02)) for q in (1, -1)] for k in range(count + 1)]
    nav.grid(rows, [[(1, 1, 1)] * 2] * len(rows), PLAIN)


for lx in LANES_X:
    lane((lx, 5.9), (lx, -5.9))
for ly in LANES_Y:
    lane((-5.9, ly), (5.9 if ly < 0 else 3.9, ly))
lane((5.0, -0.8), (5.0, -5.7))
lane((-5.7, -5.7), (5.0, -5.7))
place("lanes-navmesh", nav.mesh("lanes-navmesh"))

# Every closed shape faces outward.
for me in {o.data for o in scene.collection.objects if o.type == "MESH"}:
    if me.name.split(".")[0] == "ferns_and_leaves":
        continue
    bm = bmesh.new()
    bm.from_mesh(me)
    if me.name.split(".")[0] in ("ground", "water", "lanes-navmesh"):
        for f in bm.faces:
            if f.normal.z < 0:
                f.normal_flip()
    else:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
        print(f"  {o.name:20} {len(o.data.loop_triangles):6} triangles, {len(o.data.materials)} materials")
print("TRIS land", total, "objects", len(scene.collection.objects))

for d in (os.path.join(art, "models"), os.path.join(repo, "assets/art/jungle_falls")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/jungle_falls.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/jungle_falls/jungle_falls.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)
