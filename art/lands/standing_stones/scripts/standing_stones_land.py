"""Build the standing stones land to docs/import-format.md.

    Blender -b -P art/lands/standing_stones/scripts/standing_stones_land.py

Needs the textures from standing_stones_textures.py. Writes models/standing_stones.blend,
assets/art/standing_stones/standing_stones.glb and previews in renders/.

A heath on the island's corner (decision, 15 Dec; the day look is ss-c-day_s103, the night mood
ss-b-night_s103). The fields are nine slabs of worn limestone pavement in a loose 3 by 3, each at
its own height with a slight tilt (#185). A great ring of standing stones stands round them, never
on one; two more lean out over the cliff at the south lip. A dark tarn lies in the south-east
corner, as in the painting (decision, 24 Dec: no burn runs from it). The jungle falls'
mountain stands just past the west edge, and its mossy mound reaches in.

The land follows the game's day and night (standing_stones_night.gd): by day the stones are
dormant and the heath is open and low; by night the runes on the stones glow, the heather and
gorse grow up round the slabs and along the lip, the huts' doors light and a telescope stands on
its tripod. So the runes, the bushes, the doors and the telescope are their own objects and
materials here, for the game to wake. Everything that must show stays above -0.05.
"""
import math, os, random, shutil, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Euler, Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
sys.path.insert(0, str(here.parents[3] / "tools"))
from kit import Shape, blob, box, disc, tube  # noqa: E402
import palette  # noqa: E402
from standing_stones_land_layout import (CORNER, COVE_PATH_X, EDGE_STONES, FALLEN, HALF, LANES_X,  # noqa: E402
                                         LANES_Y, MBASE, MX, MY, SLABS, STONES, TR, TX, TY, WATER_Z,
                                         mound, smoothstep)

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/standing_stones")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(89)
LAND = "standing_stones"


def linear(rgb):
    """Every colour picked in this script, pulled onto the shared palette (art/tools/palette.py)."""
    return palette.linear(palette.grade(rgb, LAND))


# The heath's and the slabs' pictures, graded onto the palette; the .glb carries the graded copies.
# The stone picture stays as it is: the marks share it (share_textures.py), and the stones take
# their tone from their vertex colours.
GRADED = ("ground", "limestone")
os.makedirs(os.path.join(tex, "graded"), exist_ok=True)
for _name in GRADED:
    palette.grade_image(os.path.join(tex, f"{_name}.png"), os.path.join(tex, f"graded/{_name}.png"), LAND)


def calm_ground(path):
    """The painting's heath is short, mossy grass, not the busy straw and heather of the ground
    picture (the heather grows up at night, for effect: decision, 24 Dec): soften it and pull the open heath toward
    moss green, leaving the dark paths and the tarn's shore as they are."""
    import numpy as np
    from PIL import Image, ImageFilter
    im = Image.open(path).convert("RGB").filter(ImageFilter.GaussianBlur(2.2))
    a = np.asarray(im).astype(np.float32)
    lum = (a * np.array([0.299, 0.587, 0.114], np.float32)).sum(-1, keepdims=True)
    k = 0.55 * np.clip((lum - 70) / 30, 0, 1)
    moss = np.array(palette.grade((104, 120, 70), LAND), np.float32)
    a = a * (1 - k) + (moss * (0.8 + 0.4 * lum / 160)) * k
    Image.fromarray(np.clip(np.rint(a), 0, 255).astype(np.uint8), "RGB").save(path)


calm_ground(os.path.join(tex, "graded/ground.png"))


def material(name, picture=None, vcol=True, cutout=False, culling=True):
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
        if cutout:
            clip = n.new("ShaderNodeMath")
            clip.operation = "GREATER_THAN"
            clip.inputs[1].default_value = 0.5
            link(t.outputs["Alpha"], clip.inputs[0])
            link(clip.outputs[0], bsdf.inputs["Alpha"])
    link(colour, bsdf.inputs["Base Color"])
    return m


HEATH = material("ground", "graded/ground.png", vcol=False)  # the 12 m land: heath, paths, the tarn's shore
SLAB = material("slab-vcol", "graded/limestone.png")         # the slabs' tops, where the marks stand
SLAB_SIDE = material("slab-side-vcol", "graded/limestone.png")
STONE = material("stone-vcol", "stone.png")                # the standing stones
RUNES = material("runes", "runes.png", vcol=False, cutout=True)  # carved on the stones: the game wakes them
HEATHER = material("bush-heather-vcol", "heather.png", cutout=True, culling=False)  # grow up at night
GORSE = material("bush-gorse-vcol", "gorse.png", cutout=True, culling=False)
TUFT = material("fern-tussock-vcol", "heather.png", cutout=True, culling=False)    # low, always there
PLAIN = material("plain-vcol")
WATER = material("water-vcol")
DOOR = material("door-vcol")                               # the huts' doors: warm at night

# Colours from the day painting (ss-c-day_s103): muted moss greens, grey-green stone with lichen,
# heather a dusty purple.
GREY, GREY_DARK = linear((140, 140, 132)), linear((102, 104, 102))
TURF = [linear((102, 118, 66)), linear((114, 128, 72)), linear((88, 104, 60))]
MOSS, LICHEN = linear((96, 114, 62)), linear((156, 160, 98))
PEAT, PEAT_DARK = linear((92, 70, 52)), linear((64, 48, 38))
HEATHERS = [linear((176, 120, 196)), linear((160, 104, 182)), linear((190, 140, 206))]
GOLD = [linear((236, 200, 90)), linear((222, 186, 70))]
TUSSOCK = linear((172, 162, 110))
WOOL, WOOL_DARK, FACE = linear((232, 228, 216)), linear((208, 202, 190)), linear((52, 46, 42))
WOOD, BRASS = linear((120, 88, 60)), linear((196, 156, 78))
TARN, TARN_DEEP = linear((52, 66, 80)), linear((34, 44, 58))


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


def pose(i):
    x, y, h, ax, ay, yaw = SLABS[i]
    return Vector((x, y, h)), Euler((math.radians(ay), math.radians(-ax), math.radians(yaw))).to_matrix()


def top_point(i, u, v):
    c, r = pose(i)
    return c + r @ Vector((u, v, 0))


def in_slab(x, y, pad=0.0):
    for i in range(9):
        c, r = pose(i)
        d = r.transposed() @ (Vector((x, y, 0)) - Vector((c.x, c.y, 0)))
        if abs(d.x) < HALF + pad and abs(d.y) < HALF + pad:
            return i
    return None


def outline(n_corner=4):
    """A slab's rounded square, as (u, v) from its middle, anticlockwise."""
    pts = []
    for cx, cy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for k in range(n_corner + 1):
            a = math.radians(a0 + 90 * k / n_corner)
            pts.append((cx * (HALF - CORNER) + CORNER * math.cos(a), cy * (HALF - CORNER) + CORNER * math.sin(a)))
    return pts


# --- The ground: a rolling heath, 0 at the north edge (the cove's sand) and along the cliff's lip,
# the jungle mountain's mound at the west, raised a little under each slab so it sits in the turf.
def heath(x, y):
    # kept above 0.1 m: the game lays its play glow at 0.07 m, under the ground of a painted land
    h = 0.22 + 0.05 * math.sin(x * 0.7 + 0.4) * math.cos(y * 0.6 - 0.3) + 0.02 * math.sin((x + y) * 1.9)
    h *= smoothstep(0.0, 0.25, 6 - y) * smoothstep(0.0, 0.25, 6 + x) * smoothstep(-0.2, 0.25, 6 - x) \
        * smoothstep(-0.2, 0.25, 6 + y)
    return max(h, 0.0) + mound(x, y)


def height(x, y):
    h = heath(x, y)
    for i in range(9):
        c, r = pose(i)
        d = r.transposed() @ (Vector((x, y, 0)) - Vector((c.x, c.y, 0)))
        out = max(abs(d.x) - HALF, abs(d.y) - HALF, 0.0)
        k = 1 - smoothstep(0.0, 0.6, out)
        h = h * (1 - k) + (c.z - 0.26) * k   # the turf rises to under the slab's top: a thick slab stands proud
    k = 1 - smoothstep(0.8, 1.2, math.hypot(x - TX, (y - TY) * 1.15) / TR)
    return h * (1 - k) + (WATER_Z - 0.12) * k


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


# --- Field empties: the middle of each slab's top, at its height and tilt (#185). ----------------
for i in range(9):
    x, y, h, ax, ay, yaw = SLABS[i]
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, h)
    e.rotation_euler = (math.radians(ay), math.radians(-ax), math.radians(yaw))
    scene.collection.objects.link(e)

place("ground", ground_mesh("heath", -6, 6, -6.15, 6, 0.2, HEATH, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))

# --- The slabs: worn limestone pavement, as in the painting cracked into a few big pieces with dark,
# mossy cracks between them, rounded at the corners, their tops open for the marks. ----------------
def clip(poly, n, d):
    """The part of a convex (u, v) outline where n . p <= d."""
    out = []
    for k in range(len(poly)):
        p, q = poly[k], poly[(k + 1) % len(poly)]
        fp, fq = n[0] * p[0] + n[1] * p[1] - d, n[0] * q[0] + n[1] * q[1] - d
        if fp <= 0:
            out.append(p)
        if (fp < 0) != (fq < 0) and abs(fp - fq) > 1e-9:
            t = fp / (fp - fq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def pieces(i, gap=0.035):
    """A slab's rounded square cut into big pieces round a few jittered seeds, `gap` apart."""
    r = random.Random(500 + i)
    cols, rows = r.choice(((2, 2), (2, 3), (3, 2)))
    seeds = [(HALF * (2 * (cx + 0.5) / cols - 1) + r.uniform(-0.28, 0.28),
              HALF * (2 * (cy + 0.5) / rows - 1) + r.uniform(-0.28, 0.28)) for cx in range(cols) for cy in range(rows)]
    out = []
    for a, sa in enumerate(seeds):
        poly = list(RIM)
        for b, sb in enumerate(seeds):
            if a == b:
                continue
            n = (sb[0] - sa[0], sb[1] - sa[1])
            ln = math.hypot(*n)
            n = (n[0] / ln, n[1] / ln)
            m = ((sa[0] + sb[0]) / 2, (sa[1] + sb[1]) / 2)
            poly = clip(poly, n, n[0] * m[0] + n[1] * m[1] - gap / 2)
            if len(poly) < 3:
                break
        if len(poly) >= 3:
            out.append(poly)
    return out


def slab_uv(u, v):
    return ((u + HALF) / (2 * HALF), (v + HALF) / (2 * HALF))


def on_slab(i, u, v, dz=0.0):
    c, r = pose(i)
    return c + r @ Vector((u, v, dz))


slabs = Shape()
RIM = outline()
CRACK = linear((58, 64, 46))   # moss and peat down in the cracks
for i in range(9):
    r = random.Random(700 + i)
    centre = top_point(i, 0, 0)
    for k in range(len(RIM)):  # the floor under the cracks, a little below the pieces
        (ua, va), (ub, vb) = RIM[k], RIM[(k + 1) % len(RIM)]
        slabs.face([on_slab(i, 0, 0, -0.07), on_slab(i, ua, va, -0.07), on_slab(i, ub, vb, -0.07)], SLAB, CRACK,
                   [(0.5, 0.5), slab_uv(ua, va), slab_uv(ub, vb)])
    for poly in pieces(i):
        mu, mv = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
        # the pieces sit at their own heights, a step of a few centimetres, the one under the
        # field's middle (where a mark stands) level with it
        middle = all((q[0] - p[0]) * (0 - p[1]) - (q[1] - p[1]) * (0 - p[0]) >= 0
                     for p, q in zip(poly, poly[1:] + poly[:1]))
        lift = 0.0 if middle else -r.uniform(0.01, 0.035)
        for k in range(len(poly)):  # the piece's own edge, down into the crack
            (ua, va), (ub, vb) = poly[k], poly[(k + 1) % len(poly)]
            slabs.face([on_slab(i, ua, va, -0.07), on_slab(i, ub, vb, -0.07), on_slab(i, ub, vb, lift), on_slab(i, ua, va, lift)],
                       SLAB_SIDE, (0.5, 0.5, 0.48), [(0, 0), (0.3, 0), (0.3, 0.03), (0, 0.03)])
        tone = r.uniform(0.66, 0.84)
        clean = (tone, tone, tone * 0.98)
        for k in range(len(poly)):
            (ua, va), (ub, vb) = poly[k], poly[(k + 1) % len(poly)]
            cols = [clean]
            for u, v in ((ua, va), (ub, vb)):  # moss and lichen creep in from the cracks and the rim
                w = r.random()
                edge = tuple(c * (1 - 0.45 * w) + m * 0.45 * w for c, m in zip(clean, MOSS if w > 0.5 else LICHEN))
                cols.append(edge)
            slabs.face([on_slab(i, mu, mv, lift), on_slab(i, ua, va, lift), on_slab(i, ub, vb, lift)], SLAB, cols,
                       [slab_uv(mu, mv), slab_uv(ua, va), slab_uv(ub, vb)])
    for k in range(len(RIM)):
        # the side: a rough edge down into the turf, darker below
        (ua, va), (ub, vb) = RIM[k], RIM[(k + 1) % len(RIM)]
        p0, p1 = top_point(i, ua, va), top_point(i, ub, vb)
        out0 = (p0 - centre).normalized() * 0.04
        out1 = (p1 - centre).normalized() * 0.04
        q0 = Vector((p0.x, p0.y, height(p0.x, p0.y) - 0.12)) + out0
        q1 = Vector((p1.x, p1.y, height(p1.x, p1.y) - 0.12)) + out1
        slabs.face([q0, q1, p1, p0], SLAB_SIDE, (0.6, 0.6, 0.57), [(k / 6, 0), ((k + 1) / 6, 0), ((k + 1) / 6, 0.08), (k / 6, 0.08)])
place("slabs", slabs.mesh("slabs", soft=False))

# Turf and small tussocks round each slab's rim, low enough to stay by day; the night's heather
# grows out of them (below).
rims = Shape()
for i in range(9):
    for k in range(22):
        u, v = RIM[rng.randrange(len(RIM))]
        p = top_point(i, u * 1.06, v * 1.06)
        p.z = height(p.x, p.y)
        disc(rims, p + Vector((0, 0, 0.01)), rng.uniform(0.12, 0.22), rng.uniform(0.08, 0.14), PLAIN, rng.choice(TURF), 7,
             0.25, i * 100 + k)
place("slab_turf", rims.mesh("slab_turf"))


# --- The standing stones. Each its own object, so the game can fade it from the play view and wake
# its runes at night (they spell words: standing_stones_runes.py). A stone is a rough tapering slab, wider than deep, with a rounded top; its
# runes are cards on its south face (the play view looks north), with u along the stone's height.
WORDS = len(STONES) + len(EDGE_STONES) + len(FALLEN)  # columns in runes.png


def stone_shape(s, tall, seed, lean, lean_dir, turn, wide=0.92, deep=0.42, word=0):
    """As in the painting: a broad slab with flat faces and rounded edges, a sloped, rounded top,
    grey-green with lichen."""
    r = random.Random(seed)
    tilt = Matrix.Rotation(math.radians(turn), 3, "Z")
    lean_m = Matrix.Rotation(math.radians(lean), 3, Vector((-math.sin(math.radians(lean_dir)),
                                                           math.cos(math.radians(lean_dir)), 0)))
    n, rings = 12, 9
    slope = r.uniform(-0.22, 0.22)       # one shoulder higher than the other
    bulge = [r.uniform(0.95, 1.05) for _ in range(n)]
    spots = [(r.uniform(-0.5, 0.5), r.uniform(0.1, 0.9), r.uniform(0.12, 0.24)) for _ in range(4)]  # lichen patches

    def section(a):  # a rounded rectangle: flat faces front and back, round at the sides
        c, sn = math.cos(a), math.sin(a)
        return (math.copysign(abs(c) ** 0.55, c), math.copysign(abs(sn) ** 0.55, sn))

    def tone(x, t):
        g = 0.62 + 0.18 * t + 0.04 * math.sin(x * 9 + seed) * math.cos(t * 11 + seed)
        col = (g * 0.96, g * 0.97, g)
        for sx, st, sr in spots:
            d = math.hypot(x / max(wide, 0.01) - sx, (t - st) * tall / max(wide, 0.01))
            if d < sr:
                k = 0.4 * (1 - d / sr)
                lc = LICHEN if (sx > 0) == (seed % 2 == 0) else MOSS
                col = tuple(c * (1 - k) + l * k * 1.2 for c, l in zip(col, lc))
        return col

    pts, cols = [], []
    for k in range(rings + 1):
        t = k / rings
        z = -0.25 + (tall + 0.25) * t
        taper = 1 - 0.16 * t
        if t > 0.7:  # the rounded top
            taper *= math.sqrt(max(0.0, 1 - ((t - 0.7) / 0.32) ** 2))
        ring, crow = [], []
        for j in range(n):
            a = 2 * math.pi * (j + 0.5) / n
            sx, sy = section(a)
            x = sx * wide * 0.5 * taper * bulge[j]
            p = Vector((x, sy * deep * 0.5 * taper * bulge[j], z + slope * x * smoothstep(0.55, 1.0, t)))
            ring.append(lean_m @ (tilt @ p))
            crow.append(tone(x, t))
        pts.append(ring)
        cols.append(crow)
    for k in range(rings):
        for j in range(n):
            jj = (j + 1) % n
            q = [pts[k][j], pts[k][jj], pts[k + 1][jj], pts[k + 1][j]]
            s.face(q, STONE, [cols[k][j], cols[k][jj], cols[k + 1][jj], cols[k + 1][j]],
                   [(j / n * 1.5, k / rings * tall / 1.2), ((j + 1) / n * 1.5, k / rings * tall / 1.2),
                    ((j + 1) / n * 1.5, (k + 1) / rings * tall / 1.2), (j / n * 1.5, (k + 1) / rings * tall / 1.2)])
    top = sum(pts[-1], Vector()) / n + lean_m @ Vector((0, 0, 0.02))
    for j in range(n):
        s.face([pts[-1][j], pts[-1][(j + 1) % n], top], STONE, [cols[-1][j], cols[-1][(j + 1) % n], cols[-1][j]],
               [(0, 0), (1, 0), (0.5, 0.3)])
    # the runes: a strip of carved signs up the face that looks most to the south
    best = max(range(n), key=lambda j: -((pts[2][j] + pts[2][(j + 1) % n]) / 2 - lean_m @ Vector((0, 0, pts[2][j].z))).normalized().y)
    for k0, k1 in ((1, 4), (4, 7)):
        a, b = pts[k0][best], pts[k0][(best + 1) % n]
        c, d = pts[k1][(best + 1) % n], pts[k1][best]
        mid = (a + b + c + d) / 4
        lift = Vector((mid.x, mid.y, 0)).normalized() * 0.012
        shrink = [mid + (p - mid) * 0.96 + lift for p in (a, b, c, d)]
        v0 = 0.0 if k0 == 1 else 0.5
        u0, u1 = word / WORDS, (word + 1) / WORDS  # this stone's column of runes.png
        s.face(shrink, RUNES, (1, 1, 1), [(u0, v0), (u1, v0), (u1, v0 + 0.5), (u0, v0 + 0.5)])
    return s


for k, (x, y, tall, turn, lean, lean_dir) in enumerate(STONES):
    front = y < -4.5   # between the play view and the slabs: slim and as tall as before, so none hides a field
    if front:
        s = stone_shape(Shape(), tall, 900 + k, lean, lean_dir, turn, wide=0.66, word=k)
    else:  # as in the painting, the rest of the ring are great broad slabs
        s = stone_shape(Shape(), min(tall * 1.35, 2.25), 900 + k, lean, lean_dir, turn, wide=1.18, deep=0.5, word=k)  # under 2.6 m (test_land_scale)
    o = place(f"stone_{k}", s.mesh(f"stone_{k}"), (x, y, height(x, y)))
    print("STONE_TOP", k, round(x, 2), round(y, 2), round(height(x, y) + max(v.co.z for v in o.data.vertices), 3))
for k, (x, y, tall, turn, lean, lean_dir) in enumerate(EDGE_STONES):
    s = stone_shape(Shape(), tall, 950 + k, lean, lean_dir, turn, wide=0.58, deep=0.34, word=len(STONES) + k)
    place(f"edge_stone_{k}", s.mesh(f"edge_stone_{k}"), (x, y, height(x, y) - 0.05))
for k, (x, y, turn) in enumerate(FALLEN):  # lying on its side in the heather, half sunk
    s = stone_shape(Shape(), 1.6, 980 + k, 86, turn + 180, turn, word=len(STONES) + len(EDGE_STONES) + k)  # its top toward the west, clear of the slabs
    place(f"fallen_stone_{k}", s.mesh(f"fallen_stone_{k}"), (x, y, height(x, y) + 0.08))

# Small boulders about the heath, never on a slab or in the tarn.
rocks = Shape()
for k in range(26):
    x, y = rng.uniform(-5.8, 5.8), rng.uniform(-5.8, 5.8)
    if in_slab(x, y, 0.25) is not None or math.hypot(x - TX, y - TY) < TR + 0.2:
        continue
    if any(abs(x - lx) < 0.3 for lx in LANES_X) or any(abs(y - ly) < 0.3 for ly in LANES_Y):
        continue
    blob(rocks, (x, y, height(x, y) - 0.04), rng.uniform(0.08, 0.17), PLAIN, rng.choice((GREY, GREY_DARK)), 0.6,
         seed=200 + k, rough=0.3)
place("boulders", rocks.mesh("boulders"))

# --- Paths: trodden ways between the slabs, the cove's path in from the north, and a way to the
# huts. The navmesh follows them; the ground picture paints them.
nav = Shape()


def lane(points, half=0.28):
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        d = Vector((bx - ax, by - ay, 0)).normalized()
        side = Vector((-d.y, d.x, 0)) * half
        a, b = Vector((ax, ay, 0)), Vector((bx, by, 0))
        nav.face([(p.x, p.y, height(p.x, p.y) + 0.02) for p in (a - side, b - side, b + side, a + side)], PLAIN, PEAT)


PATHS = [[(lx, -5.4 + k * 0.5) for k in range(22)] for lx in LANES_X] + \
        [[(-5.0 + k * 0.5, ly) for k in range(20)] for ly in LANES_Y] + \
        [[(COVE_PATH_X, 6.0), (0.9, 5.3), (1.4, 4.9), (LANES_X[1], 4.5)]]
for p in PATHS:
    lane(p)
nav_object = place("paths-navmesh", nav.mesh("paths-navmesh"))

# --- The tarn. ------------------------------------------------------------------------------
water = Shape()
ring = [(TX + TR * 1.08 * math.cos(t) * (1 + 0.07 * math.sin(3 * t + 1)), TY + TR * 0.94 * math.sin(t), WATER_Z)
        for t in (2 * math.pi * k / 26 for k in range(26))]
for k in range(26):
    water.face([(TX, TY, WATER_Z), ring[k], ring[(k + 1) % 26]], WATER, TARN_DEEP)
place("water", water.mesh("water"))

banks = Shape()
for k in range(14):  # peaty banks and stones round the tarn
    t = 2 * math.pi * k / 14 + rng.uniform(-0.1, 0.1)
    x, y = TX + TR * 1.2 * math.cos(t), TY + TR * 1.1 * math.sin(t)
    blob(banks, (x, y, height(x, y) - 0.05), rng.uniform(0.09, 0.16), PLAIN, rng.choice((GREY, GREY_DARK, PEAT_DARK)), 0.55,
         seed=300 + k, rough=0.28)
place("banks", banks.mesh("banks"))

# --- Peat stacks by the tarn, Wenna's work, and two turf huts on the west strip. ---------------
peat = Shape()
for k, (x, y) in enumerate(((3.3, -4.75), (2.75, -5.05))):
    for j in range(9):  # bricks stacked in a little pyramid
        row = 0 if j < 5 else (1 if j < 8 else 2)
        col = j if row == 0 else (j - 5 if row == 1 else 0)
        n = (5, 3, 1)[row]
        off = (col - (n - 1) / 2) * 0.13
        box(peat, (x + off, y, height(x, y) + 0.05 + row * 0.08), (0.12, 0.2, 0.08), PLAIN, rng.choice((PEAT, PEAT_DARK)),
            Matrix.Rotation(rng.uniform(-0.15, 0.15), 3, "Z"), 0.01, rng)
place("peat_stacks", peat.mesh("peat_stacks"))

HUTS = [(-5.25, -0.1, 0.0), (-4.35, 5.3, -0.6)]
for k, (x, y, turn) in enumerate(HUTS):
    # As in the painting: a low beehive of dry stone, its courses stepping in to a mossy crown, its
    # back dug into a grassy bank, an arched door in a short stone porch, facing the slabs.
    s = Shape()
    rad, wall_h, tall = 0.88, 0.85, 1.84  # a villager (1 m) walks in under the lintel (#202); a house is 1.8 m or more
    base = Vector((x, y, height(x, y) - 0.06))
    face = Matrix.Rotation(turn, 3, "Z")
    out = face @ Vector((1, 0, 0))
    n = 18

    # the courses: upright to wall_h, then stepping in on a round dome to the crown
    rings = [(rad, wall_h * r_ / 3) for r_ in range(4)]
    rings += [(rad * math.cos(math.radians(phi)), wall_h + (tall - wall_h) * math.sin(math.radians(phi)))
              for phi in (16, 32, 47, 61, 73, 84)]
    rows = len(rings) - 1
    for row in range(rows):  # stone by stone, every other course offset by half a stone
        (r0, z0), (r1, z1) = rings[row], rings[row + 1]
        shift = 0.5 * (row % 2)
        for j in range(n):
            a0, a1 = 2 * math.pi * (j + shift) / n, 2 * math.pi * (j + shift + 1) / n
            w = rng.uniform(0.99, 1.03)
            pts = [base + Vector((math.cos(a) * rr * w, math.sin(a) * rr * w, z))
                   for a, rr, z in ((a0, r0, z0), (a1, r0, z0), (a1, r1, z1), (a0, r1, z1))]
            mossy = z0 > 0.95 and rng.random() < 0.35 + 0.5 * (z0 - 0.95) / (tall - 0.95)
            if mossy:
                s.face(pts, PLAIN, rng.choice(TURF + [MOSS, MOSS]))
            else:
                g = rng.uniform(0.7, 0.98)
                s.face(pts, STONE, (g * 0.96, g * 0.98, g), [(j / 4, z0 * 2), ((j + 1) / 4, z0 * 2), ((j + 1) / 4, z1 * 2), (j / 4, z1 * 2)])
    crown = base + Vector((0, 0, tall + 0.02))
    rt, zt = rings[-1]
    ring_top = [base + Vector((math.cos(2 * math.pi * (j + 0.5 * (rows % 2)) / n) * rt, math.sin(2 * math.pi * (j + 0.5 * (rows % 2)) / n) * rt, zt))
                for j in range(n)]
    for j in range(n):
        s.face([ring_top[j], ring_top[(j + 1) % n], crown], PLAIN, MOSS)
    for j in range(5):  # tufts of heather and grass in the crown's moss
        a, phi = rng.uniform(0, 2 * math.pi), math.radians(rng.uniform(40, 80))
        p = base + Vector((math.cos(a) * rad * math.cos(phi), math.sin(a) * rad * math.cos(phi), wall_h + (tall - wall_h) * math.sin(phi)))
        disc(s, p + Vector((0, 0, 0.01)), 0.09, 0.07, PLAIN, rng.choice(TURF + [TUSSOCK]), 6)
    back = base - out * 0.7  # the bank it is dug into, behind and round its sides
    blob(s, (back.x, back.y, base.z - 0.12), 0.9, PLAIN, TURF[2], 0.8, seed=880 + k, rough=0.18)
    side = face @ Vector((0, 1, 0))
    for sign in (1, -1):  # the porch: short side walls and a lintel, standing out from the dome
        box(s, base + out * (rad + 0.1) + side * sign * 0.33 + Vector((0, 0, 0.58)), (0.42, 0.16, 1.16), STONE,
            (0.82, 0.84, 0.84), face, 0.01, rng)
    box(s, base + out * (rad + 0.1) + Vector((0, 0, 1.2)), (0.46, 0.84, 0.16), STONE, (0.8, 0.82, 0.82), face, 0.01, rng)
    disc(s, base + out * (rad + 0.1) + Vector((0, 0, 1.285)), 0.24, 0.24, PLAIN, MOSS, 8)  # moss on the lintel
    place(f"hut_{k}", s.mesh(f"hut_{k}"))
    door = Shape()  # an arched wooden door between the jambs: lit from inside at night
    arch = [(-0.25, 0.0), (0.25, 0.0)] + [(0.25 * math.cos(math.pi * i / 6), 0.82 + 0.25 * math.sin(math.pi * i / 6))
                                          for i in range(7)]
    pts = [base + face @ Vector((rad + 0.03, sx, z)) for sx, z in arch]
    if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(out) < 0:
        pts = pts[::-1]
    door.face(pts, DOOR, linear((110, 78, 52)))
    place(f"hut_door_{k}", door.mesh(f"hut_door_{k}"))

# --- The rune circle: a ring of signs cut into the turf round the slabs, joining the stones' feet.
# Dark cuts by day like the stones' runes; at night it lights last, once every stone is awake
# (standing_stones_night.gd). A rounded square just outside the slabs, broken where a hut, the tarn
# or a stone stands on its line.
ring_cut = Shape()
R_HALF, R_CORNER, R_WIDTH = 5.0, 0.45, 0.28
SOLID = (304 / 1792, 1 - 32 / 384)  # a point inside a stroke of runes.png: the circle's edge lines glow whole


def ring_point(t):
    """A point round the rounded square, t from 0 to 1, anticlockwise from the east side's middle."""
    straight = 2 * (R_HALF - R_CORNER)
    arc = math.pi / 2 * R_CORNER
    side = straight + arc
    d = (t % 1.0) * 4 * side
    k, d = int(d // side), d % side
    c = R_HALF - R_CORNER
    # each quarter: half a side, the corner, half the next side; turned by k * 90 degrees
    if d < straight / 2:
        p, out = Vector((R_HALF, d, 0)), Vector((1, 0, 0))
    elif d < straight / 2 + arc:
        a = (d - straight / 2) / R_CORNER
        p, out = Vector((c + R_CORNER * math.cos(a), c + R_CORNER * math.sin(a), 0)), Vector((math.cos(a), math.sin(a), 0))
    else:
        p, out = Vector((c - (d - straight / 2 - arc), R_HALF, 0)), Vector((0, 1, 0))
    turn = Matrix.Rotation(k * math.pi / 2, 3, "Z")
    return turn @ p, turn @ out


def on_ring_line(p):
    if any(math.hypot(p.x - hx, p.y - hy) < 1.15 for hx, hy, _ in HUTS):
        return False
    if math.hypot(p.x - TX, p.y - TY) < TR * 1.35:
        return False
    if any(math.hypot(p.x - sx, p.y - sy) < 0.55 for sx, sy, *_ in STONES + EDGE_STONES):
        return False
    return in_slab(p.x, p.y, 0.05) is None


STEPS = 160
for k in range(STEPS):
    (a, oa), (b, ob) = ring_point(k / STEPS), ring_point((k + 1) / STEPS)
    if not (on_ring_line(a) and on_ring_line(b)):
        continue
    pts = []
    for p, o in ((a, oa), (b, ob)):
        for side in (-1, 1):
            q = p + o * side * R_WIDTH / 2
            pts.append(Vector((q.x, q.y, height(q.x, q.y) + 0.015)))
    word = k // 4 % WORDS  # a sign every 4 steps along, each from a stone's column of runes.png
    u0, u1 = word / WORDS, (word + 1) / WORDS
    v0, v1 = (k % 4) / 8, (k % 4 + 1) / 8
    ring_cut.face([pts[0], pts[1], pts[3], pts[2]], RUNES, (1, 1, 1), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    for edge in (-1, 1):  # a thin line along each side of the circle
        line = []
        for p, o in ((a, oa), (b, ob)):
            for off in (0.0, 0.035):
                q = p + o * edge * (R_WIDTH / 2 + 0.02 + off)
                line.append(Vector((q.x, q.y, height(q.x, q.y) + 0.016)))
        quad = [line[0], line[1], line[3], line[2]] if edge > 0 else [line[1], line[0], line[2], line[3]]
        ring_cut.face(quad, RUNES, (1, 1, 1), [SOLID] * 4)
place("rune_ring", ring_cut.mesh("rune_ring", soft=False))

# --- The telescope on its tripod by the middle crossing: out at night only. --------------------
scope = Shape()
foot = Vector((LANES_X[1] + 0.05, LANES_Y[0] + 0.05, 0))
foot.z = height(foot.x, foot.y)
head = foot + Vector((0, 0, 0.75))
for a in (0.3, 2.4, 4.5):
    tube(scope, foot + Vector((math.cos(a) * 0.25, math.sin(a) * 0.25, 0)), head, 0.015, 0.012, 4, PLAIN, WOOD)
tube(scope, head + Vector((-0.08, -0.25, -0.1)), head + Vector((0.1, 0.32, 0.25)), 0.05, 0.035, 8, PLAIN, BRASS)
place("telescope", scope.mesh("telescope"), (0, 0, 0))


# --- Bushes: heather and gorse that grow up at night round the slabs, along the paths and the
# cliff lip, and sink back at dawn (bush_grow.gdshader). Each clump's cards keep its foot in their
# second UV (east, north) and the vertex colour's alpha (height), so the shader can grow every
# clump out of its own foot.
class Bushes:
    def __init__(self):
        self.verts, self.faces, self.mats, self.cols, self.uvs, self.feet = [], [], [], [], [], []

    def card(self, foot, base, out, size, mat, tint, bend=0.3, width=0.5):
        out = Vector(out).normalized()
        side = out.cross(Vector((0, 0, 1)))
        side = (side.normalized() if side.length > 0.01 else Vector((1, 0, 0))) * size * width * 0.5
        mid = base + out * size * 0.5
        tip = base + out * size - Vector((0, 0, bend * size))
        tone = rng.uniform(0.85, 1.08)
        col = tuple(min(1.0, c * tone) for c in tint)
        for pts, uvs in (([base - side * 0.3, base + side * 0.3, mid + side, mid - side], [(0.35, 0), (0.65, 0), (1, 0.5), (0, 0.5)]),
                         ([mid - side, mid + side, tip + side * 0.2, tip - side * 0.2], [(0, 0.5), (1, 0.5), (0.6, 1), (0.4, 1)])):
            first = len(self.verts)
            self.verts += [tuple(p) for p in pts]
            self.faces.append(tuple(range(first, first + 4)))
            self.mats.append(mat)
            self.cols.append(col)
            self.uvs.append(uvs)
            self.feet.append(foot)

    def clump(self, x, y, size, seed, kind):
        r = random.Random(seed)
        z = height(x, y)
        foot = (x, y, z)
        base = Vector(foot) - Vector((0, 0, 0.03))
        n = 9 if kind == "heather" else 7
        for k in range(n):
            a = 2 * math.pi * k / n + r.uniform(-0.3, 0.3)
            self.card(foot, base, (math.cos(a), math.sin(a), r.uniform(0.9, 1.8)), size * r.uniform(0.75, 1.1),
                      HEATHER if kind == "heather" else GORSE, r.choice(HEATHERS if kind == "heather" else GOLD),
                      bend=0.25, width=0.6)

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        used = list(dict.fromkeys(self.mats))
        for m in used:
            me.materials.append(m)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new(name="UVMap").data
        feet = me.uv_layers.new(name="foot").data
        for f, m, colour, uvs, foot in zip(me.polygons, self.mats, self.cols, self.uvs, self.feet):
            f.material_index = used.index(m)
            for k, li in enumerate(f.loop_indices):
                col.data[li].color = (*colour, min(1.0, max(0.0, foot[2])))
                uv[li].uv = uvs[k]
                feet[li].uv = (foot[0], foot[1])
        return me


def clear_for_bush(x, y, pad):
    if in_slab(x, y, pad) is not None:
        return False
    if math.hypot(x - TX, y - TY) < TR + 0.2:
        return False
    if any(math.hypot(x - sx, y - sy) < 0.45 for sx, sy, *_ in STONES + EDGE_STONES):
        return False
    if any(math.hypot(x - hx, y - hy) < 0.75 for hx, hy, _ in HUTS):
        return False
    return not any(min(math.hypot(x - px, y - py) for px, py in p) < 0.3 for p in PATHS)


bushes = Bushes()
for i in range(9):  # round each slab's rim, never on its top
    for k in range(10):
        u, v = RIM[rng.randrange(len(RIM))]
        p = top_point(i, u * 1.18, v * 1.18)
        if clear_for_bush(p.x, p.y, 0.05):
            bushes.clump(p.x, p.y, rng.uniform(0.28, 0.42), i * 1000 + k, "heather" if rng.random() < 0.8 else "gorse")
for k in range(220):  # over the open heath and in the stones' ring
    x, y = rng.uniform(-5.85, 5.85), rng.uniform(-5.85, 5.85)
    if clear_for_bush(x, y, 0.25) and rng.random() < 0.6:
        bushes.clump(x, y, rng.uniform(0.3, 0.5), 5000 + k, "heather" if rng.random() < 0.7 else "gorse")
for k in range(36):  # thick along the cliff lip, south and east
    if k < 22:
        x, y = -5.8 + k * 0.55 + rng.uniform(-0.15, 0.15), -5.95 + rng.uniform(0, 0.25)
    else:
        x, y = 5.95 - rng.uniform(0, 0.15), -5.5 + (k - 22) * 0.8 + rng.uniform(-0.2, 0.2)
    if clear_for_bush(x, y, 0.05):
        bushes.clump(x, y, rng.uniform(0.35, 0.55), 7000 + k, "heather" if k % 3 else "gorse")
place("night_bushes", bushes.mesh("night_bushes"))

# Low tussocks by day and night on the open heath, so it never looks bare.
tufts = Shape()
for k in range(160):
    x, y = rng.uniform(-5.9, 5.9), rng.uniform(-5.9, 5.9)
    if not clear_for_bush(x, y, 0.15):
        continue
    base = Vector((x, y, height(x, y) - 0.02))
    for j in range(5):
        a = 2 * math.pi * j / 5 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), rng.uniform(1.0, 2.2))).normalized()
        side = out.cross(Vector((0, 0, 1))).normalized() * 0.04
        tip = base + out * rng.uniform(0.14, 0.24)
        tufts.face([base - side, base + side, tip + side * 0.2, tip - side * 0.2], TUFT, TUSSOCK,
                   [(0.35, 0), (0.65, 0), (0.6, 1), (0.4, 1)])
place("tussocks", tufts.mesh("tussocks"))


# --- Sheep grazing by day between the slabs, and a hare. -------------------------------------
flock = Shape()
for k, (x, y, turn) in enumerate(((-1.8, 0.7, 0.4), (1.25, -1.9, 2.2), (-2.1, -4.6, 1.1), (4.3, 2.9, -0.8), (-4.6, 2.0, 2.8))):
    z = height(x, y)
    t = Matrix.Rotation(turn, 3, "Z")
    blob(flock, Vector((x, y, z + 0.12)), 0.2, PLAIN, rng.choice((WOOL, WOOL_DARK)), 0.75, seed=600 + k, rough=0.12)
    box(flock, Vector((x, y, z)) + t @ Vector((0.24, 0, 0.24)), (0.13, 0.09, 0.1), PLAIN, FACE, t, 0.005, rng)
    for dx, dy in ((0.1, 0.07), (0.1, -0.07), (-0.1, 0.07), (-0.1, -0.07)):
        p = Vector((x, y, z)) + t @ Vector((dx, dy, 0))
        tube(flock, p, p + Vector((0, 0, 0.14)), 0.02, 0.02, 4, PLAIN, FACE)
place("sheep", flock.mesh("sheep"))

# --- The cliff: rocks along the south and east lip, short turf curling over. By day it is bare;
# the night's heather grows along it, and a mist spills over it (the game's particles).
edge = Shape()
for k in range(20):
    x = -5.7 + k * 0.6 + rng.uniform(-0.2, 0.2)
    if any(abs(x - sx) < 0.4 for sx, sy, *_ in EDGE_STONES):
        continue
    blob(edge, (x, -6.08, height(x, -6.0) - 0.08), rng.uniform(0.14, 0.24), PLAIN, rng.choice((GREY, GREY_DARK, TURF[2])),
         0.6, seed=700 + k, rough=0.3)
for k in range(14):
    y = -5.6 + k * 0.85 + rng.uniform(-0.2, 0.2)
    if abs(y - 6) < 0.6:
        continue
    blob(edge, (6.08, y, height(6.0, y) - 0.08), rng.uniform(0.14, 0.22), PLAIN, rng.choice((GREY, GREY_DARK, TURF[2])),
         0.6, seed=760 + k, rough=0.3)
place("cliff_lip", edge.mesh("cliff_lip"))

# The cliff face itself, under the south and east lip: round columns of grey rock (decision,
# 15 Dec: the edges are rounded), each in a few drums that narrow as they fall away to the clouds,
# so the tops of the lower drums make ledges, some turfed. They stand close and overlap, darker
# and bluer the lower they go, with turf curling over the top. The game's own rock island sits
# behind them.
face_ = Shape()
UP = Vector((0, 0, 1))


def drum(s, c, r_top, r_bot, z_hi, z_lo, col, n, seed, top_mat=None, top_col=None):
    """One drum of a round column, centre c (x, y), its side and its top; jittered so it is no lathe."""
    rr = random.Random(seed)
    jit = [rr.uniform(0.9, 1.08) for _ in range(n)]
    ring_hi = [Vector((c.x + math.cos(2 * math.pi * i / n) * r_top * jit[i], c.y + math.sin(2 * math.pi * i / n) * r_top * jit[i], z_hi)) for i in range(n)]
    ring_lo = [Vector((c.x + math.cos(2 * math.pi * i / n) * r_bot * jit[i], c.y + math.sin(2 * math.pi * i / n) * r_bot * jit[i], z_lo)) for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        shade = rr.uniform(0.9, 1.06) * (0.85 + 0.25 * max(0.0, math.cos(2 * math.pi * (i + 0.5) / n - 0.8)))
        s.face([ring_lo[i], ring_lo[j], ring_hi[j], ring_hi[i]], STONE, tuple(min(1.0, ch * shade) for ch in col),
               [(i / n * 2, z_lo), ((i + 1) / n * 2, z_lo), ((i + 1) / n * 2, z_hi), (i / n * 2, z_hi)])
    if top_mat is not None:
        s.face(ring_hi, top_mat, top_col, [(0.5 + 0.5 * math.cos(2 * math.pi * i / n), 0.5 + 0.5 * math.sin(2 * math.pi * i / n)) for i in range(n)])


def cliff_run(start, end, outward, seed):
    r = random.Random(seed)
    start, end, outward = Vector(start), Vector(end), Vector(outward)
    along = (end - start).normalized()
    length = (end - start).length
    t = 0.0
    while t <= length:
        rad = r.uniform(0.24, 0.36) if r.random() < 0.55 else r.uniform(0.42, 0.62)  # mixed, a few broad
        c = start + along * t + outward * (rad * r.uniform(0.35, 0.75))
        top = height(*(start + along * t - outward * 0.1).xy) - 0.03
        if r.random() < 0.35:  # some stand lower, a turfed ledge just under the lip
            top -= r.uniform(0.25, 0.7)
        bottom = -r.uniform(1.8, 4.6) * (0.7 + rad)
        top_lip = height(*(start + along * t - outward * 0.1).xy) - 0.03
        zs = [top] + sorted((r.uniform(bottom * 0.85, min(-0.45, top - 0.3)) for _ in range(2)), reverse=True) + [bottom]
        for b in range(3):
            shade = r.uniform(0.44, 0.6) * (1.0 - 0.12 * b)
            col = (shade * 1.02, shade, shade * 0.98) if b == 0 else (shade * 0.95, shade, shade * 1.08)
            r_hi = rad * (1.0 - 0.14 * b)
            r_lo = r_hi * r.uniform(0.82, 0.95)
            green = (b > 0 and r.random() < 0.5) or (b == 0 and zs[0] < top_lip - 0.2)
            drum(face_, c, r_hi, r_lo, zs[b], zs[b + 1], col, 9, r.randrange(9999),
                 (PLAIN if green else STONE) if (b > 0 or green) else None, r.choice(TURF) if green else col)
        t += rad * r.uniform(1.25, 1.55)
    k = 0
    while k * 0.3 < length:  # turf curling over the lip
        p = start + along * k * 0.3
        z = height(*(p - outward * 0.1).xy)
        q = [p - outward * 0.12 + UP * (z + 0.01), p + along * 0.32 - outward * 0.12 + UP * (z + 0.01),
             p + along * 0.32 + outward * 0.3 + UP * (z - 0.06), p + outward * 0.3 + UP * (z - 0.06)]
        if (q[1] - q[0]).cross(q[3] - q[0]).dot(UP) < 0:
            q = q[::-1]
        face_.face(q, PLAIN, r.choice(TURF))
        k += 1


cliff_run((-6.0, -6.0, 0), (6.0, -6.0, 0), (0, -1, 0), 41)
cliff_run((6.0, -6.0, 0), (6.0, 6.0, 0), (1, 0, 0), 43)
place("cliff_face", face_.mesh("cliff_face"))

# --- The border to the jungle falls (west). Decision (15 Dec): a low dry-stone wall of the heath's
# grey stone runs along the edge, and the jungle comes over it: the vine weavers' creepers drape
# across its top with leaves and a few jungle flowers, and where a gap is left (north of the first
# hut, which is dug into the wall's line) they have woven an arch of vines over it, a gate between
# the two lands, as the Weave tells. The jungle's mountain foot rises at the south end; the wall
# stops short of it.
wall = Shape()
vines = Shape()
WALL_X = -5.78
GATE = (2.4, 3.1)
SPANS = [(-3.3, -0.85), (0.72, GATE[0]), (GATE[1], 5.8)]
LEAF = [linear((70, 118, 52)), linear((88, 136, 60)), linear((58, 100, 46))]
BLOOM = [linear((236, 120, 60)), linear((226, 92, 120)), linear((246, 196, 80))]
wr = random.Random(77)


def leaf(s, base, d, size):
    d = Vector(d).normalized()
    side = d.cross(UP)
    side = (side.normalized() if side.length > 0.01 else Vector((1, 0, 0))) * size * 0.3
    mid, tip = base + d * size * 0.5, base + d * size
    col = wr.choice(LEAF)
    s.face([base, mid - side, tip], PLAIN, col)
    s.face([base, tip, mid + side], PLAIN, col)
    s.face([base, tip, mid - side], PLAIN, col)  # seen from both sides
    s.face([base, mid + side, tip], PLAIN, col)


def creeper(s, pts, flowers=0.25):
    for p, q in zip(pts, pts[1:]):
        tube(s, p, q, 0.022, 0.02, 4, PLAIN, wr.choice(LEAF[1:]))
        if wr.random() < 0.7:
            leaf(s, p, Vector((wr.uniform(-1, 1), wr.uniform(-1, 1), wr.uniform(-0.6, 0.4))), wr.uniform(0.12, 0.2))
        if wr.random() < flowers:
            disc(s, p + Vector((0, 0, 0.03)), 0.045, 0.045, PLAIN, wr.choice(BLOOM), 6)


for y0, y1 in SPANS:
    steps = max(1, int((y1 - y0) / 0.3))
    for i in range(steps):
        ya, yb = y0 + (y1 - y0) * i / steps, y0 + (y1 - y0) * (i + 1) / steps
        g = height(WALL_X, (ya + yb) / 2) - 0.04
        for course in range(3):  # three courses of rough blocks, every other one offset
            off = 0.5 * (course % 2) * (yb - ya)
            yy = min(max((ya + yb) / 2 + off, y0 + 0.12), y1 - 0.12)
            sh = wr.uniform(0.62, 0.86)
            box(wall, (WALL_X + wr.uniform(-0.02, 0.02), yy, g + 0.07 + course * 0.13),
                (0.32 - course * 0.03, (yb - ya) * 0.96, 0.13), STONE, (sh, sh, sh * 0.97),
                Matrix.Rotation(wr.uniform(-0.05, 0.05), 3, "Z"), 0.015, wr)
        if wr.random() < 0.5:  # moss on the cap
            disc(wall, (WALL_X, (ya + yb) / 2, g + 0.4), 0.12, 0.09, PLAIN, TURF[0], 6)
    y = y0 + 0.2
    while y < y1 - 0.15:  # creepers over the top from the jungle side, down the heath side
        g = height(WALL_X, y)
        dy = wr.uniform(-0.15, 0.15)
        creeper(vines, [Vector((-6.05, y, g - 0.05)), Vector((-5.98, y + dy * 0.3, g + 0.3)),
                        Vector((WALL_X, y + dy * 0.6, g + 0.44)), Vector((WALL_X + 0.2, y + dy, g + 0.32)),
                        Vector((WALL_X + 0.24, y + dy * 1.2, g + wr.uniform(0.05, 0.2)))])
        y += wr.uniform(0.35, 0.7)

# The vine arch over the gate: three twisted strands from wall end to wall end, leaves hanging.
g0 = height(WALL_X, GATE[0])
for strand in range(3):
    pts = []
    for i in range(13):
        t = i / 12
        y = GATE[0] - 0.05 + (GATE[1] - GATE[0] + 0.1) * t
        ph = strand * 2 * math.pi / 3 + t * 6
        pts.append(Vector((WALL_X + 0.05 * math.cos(ph), y, g0 + 0.36 + math.sin(math.pi * t) * 0.78 + 0.05 * math.sin(ph))))
    creeper(vines, pts, flowers=0.45)
for i in range(7):  # leaves hanging from the arch
    t = (i + 0.5) / 7
    y = GATE[0] + (GATE[1] - GATE[0]) * t
    top = Vector((WALL_X, y, g0 + 0.36 + math.sin(math.pi * t) * 0.78))
    leaf(vines, top, Vector((wr.uniform(-0.3, 0.3), 0, -1)), wr.uniform(0.16, 0.26))
place("border_wall", wall.mesh("border_wall"))
place("border_vines", vines.mesh("border_vines"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total, "objects", len(scene.collection.objects))

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/standing_stones")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/standing_stones.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/standing_stones/standing_stones.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)
for _name in GRADED:  # the game's copies of the graded pictures, beside the model
    shutil.copyfile(os.path.join(tex, f"graded/{_name}.png"), os.path.join(repo, f"assets/art/standing_stones/standing_stones_{_name}.png"))
if "--no-previews" in sys.argv:
    sys.exit(0)

# Previews: from straight above, the play view's slant from the south, and a painting view from the north.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.8, 0.86, 0.9, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1.0, 0.96, 0.88), 0.03
sun.rotation_euler = (math.radians(55), 0, math.radians(120))
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
aim = bpy.data.objects.new("aim", None)
scene.collection.objects.link(aim)
track = camera.constraints.new("TRACK_TO")
track.target, track.track_axis, track.up_axis = aim, "TRACK_NEGATIVE_Z", "UP_Y"
for name, loc, target, size, kind in (("top", (0, 0, 40), (0, 0.01, 0), (1100, 1100), "ORTHO"),
                                      ("slant", (0, -26, 26), (0, 0.5, 0.5), (1200, 1200), "PERSP"),
                                      ("painting", (-3, 17, 13), (0.3, -1.2, 0.8), (1600, 912), "PERSP")):
    camera.location, aim.location = loc, target
    cam.type = kind
    cam.ortho_scale, cam.lens = 13, (55 if name == "slant" else 26)
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/standing_stones_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
