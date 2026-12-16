"""Build the blossom hills land to docs/import-format.md.

    Blender -b -P art/lands/blossom_hills/scripts/blossom_hills_land.py

Needs the textures from blossom_hills_textures.py. Writes models/blossom_hills.blend,
assets/art/blossom_hills/blossom_hills.glb and previews in renders/.

A Japanese garden over soft rolling hills (decisions, 15 Dec; the look is bh-garden-stream_s105).
Most fields are raked gravel, three are moss and grass, all littered with sakura petals, with
stepping-stone paths between them. A stream with koi runs through the board between the left and
middle columns, under two red arched bridges where the cross paths meet it, out over the south
edge into a pond. The field middles stay flat at height 0, as docs/import-format.md asks, until
fields can stand at their own heights (#185); the ground swells softly between them. Past the
west edge (the board's outer edge) the hills rise with the Festival Tree, its tea pavilion and
the five-storey pagoda; past the south edge, the pond, the bamboo spout and the beehives.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/blossom_hills")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(87)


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


GARDEN = material("garden", "ground.png", vcol=False)  # the 12 m land: gravel, moss, stones, stream bed
HILLS = material("ground", "moss.png", vcol=False)      # the hills past the edges (the game ripples "ground")
BARK = material("bark-vcol", "bark.png")
# Blossom crowns: painted cards, tinted per tree; "tufts" makes the game sway them like the pines.
BLOSSOM = material("tufts-blossom-vcol", "blossom.png", cutout=True, culling=False)
PLAIN = material("plain-vcol")
WATER = material("water-vcol")

STONE, STONE_DARK, MOSS_STONE = linear((168, 166, 156)), linear((122, 120, 112)), linear((118, 132, 96))
WOOD, WOOD_DARK, WOOD_PALE = linear((120, 84, 58)), linear((78, 56, 42)), linear((186, 152, 112))
LACQUER, LACQUER_DARK = linear((178, 52, 38)), linear((128, 36, 30))
ROOF = linear((64, 66, 72))
PAPER = linear((240, 226, 196))
SAKURA = [linear((246, 198, 212)), linear((240, 186, 204)), linear((250, 214, 222))]
ALMOND = [linear((246, 242, 236)), linear((238, 232, 228))]
MAPLE = [linear((196, 70, 52)), linear((176, 58, 46))]
PINE = [linear((82, 112, 70)), linear((70, 100, 62))]
POND, POND_DEEP = linear((120, 170, 176)), linear((88, 138, 150))
KOI = [linear((232, 120, 48)), linear((240, 236, 226)), linear((226, 94, 44))]


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


CENTRES = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
FLAT = 1.75  # the clear circle in each field's middle stays at height 0
STREAM_HALF = 0.26


def stream_x(y):
    """The stream's middle: along the lane between the left and middle columns, barely winding."""
    return -2.0 + 0.08 * math.sin(y * 0.9)


def hills_out(x, y):
    """The soft hills past the board's west and south edges, rising from 0 at the edge."""
    out = max(-6.0 - x, -6.0 - y, 0.0)
    if out <= 0:
        return 0.0
    swell = 1.0 + 0.6 * math.sin(x / 2.3 + 0.7) * math.cos(y / 2.9) + 0.35 * math.sin((x - y) / 1.7)
    h = smoothstep(0.0, 4.0, out) * swell * 1.6
    # the pond south of the board sits in a hollow
    pd = math.hypot((x - PX) / 2.6, (y - PY) / 1.6)
    h *= smoothstep(0.8, 1.6, pd)
    return h


PX, PY = -2.6, -8.4  # the koi pond


def rolling(x, y):
    """The hills the garden is laid over, rising gently toward the west and south (the board's
    outer edges) and falling to 0 at the north and east borders, where the neighbours meet."""
    h = 0.5 + 0.3 * math.sin(0.5 * x + 0.9) * math.cos(0.45 * y - 0.2) + 0.18 * math.sin(0.32 * (x - y) + 0.5)
    h -= 0.035 * (x + y)
    return max(0.0, h) * smoothstep(0.0, 3.0, 6 - y) * smoothstep(0.0, 3.0, 6 - x)


MAX_SLOPE = math.tan(math.radians(9))  # fields tilt gently with the hills, so marks lean but stay put


def field_plane(cx, cy):
    """Each field is a plane on the hills (#185): its height and slope at its middle."""
    e = 0.05
    a = (rolling(cx + e, cy) - rolling(cx - e, cy)) / (2 * e)
    b = (rolling(cx, cy + e) - rolling(cx, cy - e)) / (2 * e)
    return rolling(cx, cy), max(-MAX_SLOPE, min(MAX_SLOPE, a)), max(-MAX_SLOPE, min(MAX_SLOPE, b))


PLANES = [field_plane(cx, cy) for cx, cy in CENTRES]
POND_LEVEL = 0.0  # set below, once the ground can be measured


def base_height(x, y):
    """The ground before the stream and the pond are cut into it."""
    ds = [math.hypot(x - cx, y - cy) for cx, cy in CENTRES]
    i = min(range(9), key=lambda k: ds[k])
    h0, a, b = PLANES[i]
    cx, cy = CENTRES[i]
    plane = h0 + a * (x - cx) + b * (y - cy)
    blend = smoothstep(FLAT, 2.6, ds[i])
    knolls = max(math.exp(-((x - kx) ** 2 + (y - ky) ** 2) / 1.2) for kx in (-2, 2, 6, -6) for ky in (-2, 2, 6, -6))
    between = rolling(x, y) + 0.18 + 0.2 * knolls
    h = plane * (1 - blend) + between * blend
    h *= smoothstep(0.0, 0.3, 6 - y) * smoothstep(0.0, 0.3, 6 - x)  # 0 right at the north and east borders
    return h + hills_out(x, y)


def water_level(x, y):
    """The stream's surface, a little below its banks, and the pond's, level."""
    if y < PY + 1.0:
        return POND_LEVEL
    return min(base_height(x, y) - 0.08, POND_LEVEL + 0.06 * (y - PY)) if y < -5 else base_height(x, y) - 0.08


def height(x, y):
    """Decision (15 Dec): the fields lie over the hills, each a gently tilted plane at its own height
    (#185), with soft swells between them, highest where the paths cross. 0 at the north and east
    borders. The stream cuts a shallow bed between the left columns, on down to the pond."""
    h = base_height(x, y)
    pd = math.hypot((x - PX) / 2.6, (y - PY) / 1.6)
    pond = 1 - smoothstep(0.85, 1.25, pd)
    h = h * (1 - pond) + (POND_LEVEL - 0.12) * pond
    if y > PY:
        w = abs(x - stream_x(y))
        cut = 1 - smoothstep(STREAM_HALF * 0.6, STREAM_HALF + 0.22, w)
        h = h * (1 - cut) + (water_level(x, y) - 0.12) * cut
    return h


POND_LEVEL = base_height(PX, PY) - 0.05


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


# --- Field empties: at each field's middle, at its height and tilted with it (#185). ----
for i, (x, y) in enumerate(CENTRES):
    h0, a, b = PLANES[i]
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, h0)
    e.rotation_euler = (math.atan(b), -math.atan(a), 0)
    scene.collection.objects.link(e)
    print("FIELD", i, round(h0, 2), "tilt", round(math.degrees(math.atan(math.hypot(a, b))), 1))

# --- Ground: the land's painted 12 m picture, and the mossy hills past the west and south edges.
place("ground", ground_mesh("garden", -6, 6, -6, 6, 0.15, GARDEN, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))
place("hills_west", ground_mesh("hills_west", -14, -6, -6, 6, 0.4, HILLS, lambda p: (p.x / 2.5, p.y / 2.5)))
place("hills_south", ground_mesh("hills_south", -14, 6, -12, -6, 0.4, HILLS, lambda p: (p.x / 2.5, p.y / 2.5)))

nav = Shape()
for line in (-6, -2, 2, 6):
    for k in range(24):
        t0, t1 = -6 + k * 0.5, -6 + (k + 1) * 0.5
        lo, hi = max(-6, line - 0.4), min(6, line + 0.4)
        for quad in (((lo, t0), (hi, t0), (hi, t1), (lo, t1)), ((t0, lo), (t1, lo), (t1, hi), (t0, hi))):
            nav.face([(x, y, max(0.0, height(x, y)) + 0.02) for x, y in quad], PLAIN, STONE)
nav_object = place("paths-navmesh", nav.mesh("paths-navmesh"))

# --- The stream's water and the pond, with koi. ---------------------------------
water = Shape()
ys = [6.0 - k * 0.25 for k in range(int((6.0 - PY) / 0.25) + 1)]
for y0, y1 in zip(ys, ys[1:]):
    a, b = stream_x(y0), stream_x(y1)
    w0 = STREAM_HALF + (0.25 if y0 < -6.5 else 0.0)
    w1 = STREAM_HALF + (0.25 if y1 < -6.5 else 0.0)
    z0, z1 = water_level(a, y0), water_level(b, y1)
    water.face([(a - w0, y0, z0), (b - w1, y1, z1), (b + w1, y1, z1), (a + w0, y0, z0)], WATER,
               POND if abs(y0) < 5 else POND_DEEP)
pond = [(PX + 2.3 * math.cos(t) * (1 + 0.08 * math.sin(3 * t)), PY + 1.35 * math.sin(t), POND_LEVEL)
        for t in (2 * math.pi * k / 24 for k in range(24))]
for k in range(24):
    water.face([(PX, PY, POND_LEVEL), pond[k], pond[(k + 1) % 24]], WATER, POND_DEEP)
place("water", water.mesh("water"))

koi = Shape()
for k, (x, y, turn) in enumerate(((-1.95, 3.1, 1.4), (-2.05, -3.4, -1.7), (-2.0, -1.0, 1.6),
                                  (PX + 0.8, PY + 0.3, 0.6), (PX - 0.9, PY - 0.2, 2.5), (PX + 0.1, PY - 0.6, -0.4))):
    box(koi, (x, y, water_level(x, y) - 0.01), (0.07, 0.24, 0.025), PLAIN, KOI[k % 3], turn=Matrix.Rotation(turn, 3, "Z"))
place("koi", koi.mesh("koi"))

# Stones along the banks, mossy.
banks = Shape()
for y in [5.6 - k * 0.55 for k in range(22)]:
    for side in (-1, 1):
        if abs(abs(y) - 2.0) < 0.5 or rng.random() < 0.35:  # gaps by the bridges and here and there
            continue
        x = stream_x(y) + side * (STREAM_HALF + 0.05)
        blob(banks, (x, y + rng.uniform(-0.15, 0.15), height(x, y) - 0.06), rng.uniform(0.09, 0.15), PLAIN,
             rng.choice((STONE, STONE_DARK, MOSS_STONE)), 0.55, seed=400 + int(y * 10) + side, rough=0.25)
for k in range(14):  # round the pond
    t = 2 * math.pi * k / 14 + rng.uniform(-0.1, 0.1)
    x, y = PX + 2.45 * math.cos(t), PY + 1.5 * math.sin(t)
    if abs(x - stream_x(y)) < 0.6 and y > PY:
        continue
    blob(banks, (x, y, height(x, y) - 0.08), rng.uniform(0.14, 0.26), PLAIN, rng.choice((STONE, STONE_DARK, MOSS_STONE)),
         0.6, seed=500 + k, rough=0.25)
place("bank_stones", banks.mesh("bank_stones"))


# --- The red arched bridges where the cross paths meet the stream. ----------------
def bridge(s, x, y):
    span, wide, rise = 1.5, 0.62, 0.3
    n = 10
    z0 = max(height(x - span / 2, y), height(x + span / 2, y)) - 0.02
    arc = [(x - span / 2 + span * k / n, z0 + rise * math.sin(math.pi * k / n)) for k in range(n + 1)]
    for (xa, za), (xb, zb) in zip(arc, arc[1:]):  # the deck, planked
        s.face([(xa, y - wide / 2, za + 0.05), (xb, y - wide / 2, zb + 0.05), (xb, y + wide / 2, zb + 0.05),
                (xa, y + wide / 2, za + 0.05)], PLAIN, WOOD_PALE if int(xa * 13) % 2 else WOOD)
        for side in (-1, 1):  # the deck's edge beams
            yy = y + side * wide / 2
            q = [(xa, yy, za - 0.04), (xb, yy, zb - 0.04), (xb, yy, zb + 0.05), (xa, yy, za + 0.05)]
            s.face(q if side > 0 else q[::-1], PLAIN, LACQUER_DARK)
    for side in (-1, 1):  # red rails on posts
        yy = y + side * (wide / 2 - 0.03)
        for k in range(0, n + 1, 2):
            xa, za = arc[k]
            tube(s, (xa, yy, za + 0.03), (xa, yy, za + 0.36), 0.025, 0.022, 5, PLAIN, LACQUER)
        for (xa, za), (xb, zb) in zip(arc, arc[1:]):
            tube(s, (xa, yy, za + 0.34), (xb, yy, zb + 0.34), 0.022, 0.022, 5, PLAIN, LACQUER)


bridges = Shape()
for y in (2.0, -2.0):
    bridge(bridges, stream_x(y), y)
place("bridges", bridges.mesh("bridges"))


# --- Low stone lanterns where the other paths cross, and stepping stones. -----------
def stone_lantern(s, x, y, k=1.0):
    z = height(x, y)
    box(s, (x, y, z + 0.06 * k), (0.34 * k, 0.34 * k, 0.12 * k), PLAIN, STONE_DARK, jitter=0.01, rng=rng)
    tube(s, (x, y, z + 0.12 * k), (x, y, z + 0.38 * k), 0.07 * k, 0.06 * k, 6, PLAIN, STONE)
    box(s, (x, y, z + 0.47 * k), (0.24 * k, 0.24 * k, 0.17 * k), PLAIN, STONE, jitter=0.008, rng=rng)
    for dx, dy in ((0, 1), (1, 0), (0, -1), (-1, 0)):  # the light window, dark
        box(s, (x + dx * 0.121 * k, y + dy * 0.121 * k, z + 0.47 * k), (0.09 * k if dy else 0.01, 0.01 if dy else 0.09 * k, 0.08 * k),
            PLAIN, linear((40, 38, 36)))
    roof = [(x - 0.26 * k, y - 0.26 * k), (x + 0.26 * k, y - 0.26 * k), (x + 0.26 * k, y + 0.26 * k), (x - 0.26 * k, y + 0.26 * k)]
    top = (x, y, z + 0.7 * k)
    for a, b in zip(roof, roof[1:] + roof[:1]):
        s.face([(*a, z + 0.57 * k), (*b, z + 0.57 * k), top], PLAIN, MOSS_STONE)
    s.face([(*p, z + 0.57 * k) for p in roof[::-1]], PLAIN, STONE_DARK)
    blob(s, (x, y, z + 0.68 * k), 0.045 * k, PLAIN, STONE, 1.0, seed=int(x * 7 + y * 3), rough=0.1)


lanterns = Shape()
for x, y in ((2.0, 2.0), (2.0, -2.0), (2.0, 5.75), (-5.75, 2.0), (-5.75, -2.0)):
    stone_lantern(lanterns, x, y)
place("stone_lanterns", lanterns.mesh("stone_lanterns"))

steps = Shape()
for line in (-2.0, 2.0):  # along the cross paths, and the path between the middle and right columns
    for horiz in (True, False):
        t = -5.6
        while t < 5.7:
            x, y = (t, line) if horiz else (line, t)
            if abs(x - stream_x(y)) < 0.9 or (horiz and abs(t - 2.0) < 0.3) or (not horiz and line < 0):
                t += 0.62
                continue
            r = rng.uniform(0.17, 0.23)
            disc(steps, (x + rng.uniform(-0.05, 0.05), y + rng.uniform(-0.05, 0.05), max(height(x, y), 0.0) + 0.025),
                 r, r * rng.uniform(0.75, 0.95), PLAIN, rng.choice((STONE, STONE, STONE_DARK)), 9, 0.12, seed=int(t * 50 + line * 7))
            t += rng.uniform(0.55, 0.68)
place("stepping_stones", steps.mesh("stepping_stones"))


# --- Trees: bark trunks with painted blossom cards. ---------------------------------
def crown_cards(s, centre, radius, squash, tint, seed, cards=40, size=(0.45, 0.65)):
    r = random.Random(seed)
    for k in range(cards):
        a = k * 2.39996
        d = math.sqrt((k + 0.5) / cards)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        up = r.uniform(-0.55, 0.85)
        mid = Vector(centre) + out * d * radius + Vector((0, 0, up * radius * squash * (1 - 0.4 * d)))
        sz = r.uniform(*size) * radius
        down = (out * 0.6 + Vector((0, 0, r.uniform(-0.7, 0.2)))).normalized()
        base = mid - down * sz * 0.5
        pts = [base + side * sz * 0.5, base - side * sz * 0.5, base - side * sz * 0.5 + down * sz, base + side * sz * 0.5 + down * sz]
        tone = r.uniform(0.86, 1.04)
        col = r.choice(tint)
        s.face(pts, BLOSSOM, tuple(min(1.0, c * tone) for c in col), [(1, 1), (0, 1), (0, 0), (1, 0)])


def branches(s, base, height_, spread, seed, girth=0.11):
    """A short trunk splitting into a few leaning limbs; returns the limb tips."""
    r = random.Random(seed)
    fork = Vector(base) + Vector((r.uniform(-0.15, 0.15), r.uniform(-0.15, 0.15), height_ * 0.4))
    tube(s, base, fork, girth, girth * 0.8, 7, BARK, (1, 1, 1))
    tips = []
    for k in range(4):
        a = k * math.pi / 2 + r.uniform(-0.4, 0.4)
        tip = fork + Vector((math.cos(a) * spread, math.sin(a) * spread, height_ * r.uniform(0.35, 0.5)))
        tube(s, fork, tip, girth * 0.6, girth * 0.25, 5, BARK, (1, 1, 1))
        tips.append(tip)
    return fork, tips


def tree(name, x, y, tall, kind, seed):
    """Sakura (pink), almond (white) or maple (red), 2.2 to 3.3 m like the pine wood's trees."""
    s = Shape()
    base = Vector((x, y, height(x, y) - 0.05))
    spread = tall * (0.32 if kind != "festival" else 0.5)
    fork, tips = branches(s, base, tall * 0.62, spread, seed, 0.11 if kind != "festival" else 0.32)
    tint = {"sakura": SAKURA, "almond": ALMOND, "maple": MAPLE, "festival": SAKURA}[kind]
    radius = tall * (0.42 if kind != "festival" else 0.62)
    centre = fork + Vector((0, 0, tall * 0.42))
    crown_cards(s, centre, radius, 0.55, tint, seed, 44 if kind != "festival" else 110)
    for t in tips:  # small clusters at the limb tips, so the crown isn't one ball
        crown_cards(s, t + Vector((0, 0, 0.1)), radius * 0.45, 0.6, tint, seed * 7 + int(t.x * 10), 8)
    return place(name, s.mesh(name))


def pine(name, x, y, tall, seed):
    """A cloud-pruned pine: a crooked trunk with flat pads of needles."""
    r = random.Random(seed)
    s = Shape()
    p = Vector((x, y, height(x, y) - 0.05))
    for k in range(4):
        q = p + Vector((r.uniform(-0.25, 0.25), r.uniform(-0.25, 0.25), tall / 4))
        tube(s, p, q, 0.09 - 0.015 * k, 0.075 - 0.015 * k, 6, BARK, (0.7, 0.66, 0.62))
        if k:
            a = r.uniform(0, 6.28)
            pad = q + Vector((math.cos(a) * 0.45, math.sin(a) * 0.45, -0.05))
            tube(s, q, pad, 0.04, 0.03, 4, BARK, (0.7, 0.66, 0.62))
            blob(s, pad, 0.42 - 0.05 * k, PLAIN, r.choice(PINE), 0.4, seed=seed * 10 + k, rough=0.18)
        p = q
    blob(s, p, 0.36, PLAIN, PINE[0], 0.45, seed=seed * 10 + 9, rough=0.18)
    return place(name, s.mesh(name))


# Past the west edge: sakura, almond, a few maples and pines on the hills; past the south edge the same.
WEST = [(-7.2, -4.6, 2.6, "sakura"), (-7.0, 4.4, 2.4, "almond"), (-11.2, 1.2, 3.0, "sakura"), (-7.4, 0.2, 2.2, "maple"),
        (-11.5, -3.6, 2.7, "almond"), (-12.4, 4.6, 3.1, "sakura"), (-7.3, -1.9, 2.3, "pine")]
SOUTH = [(-5.6, -7.4, 2.7, "sakura"), (0.6, -7.2, 2.5, "sakura"), (3.6, -7.6, 2.9, "almond"), (5.4, -9.6, 3.2, "sakura"),
         (-0.4, -10.4, 2.6, "maple"), (-6.2, -10.6, 3.0, "sakura"), (2.2, -11.0, 2.4, "pine"), (-9.8, -8.6, 2.8, "almond")]
for k, (x, y, tall, kind) in enumerate(WEST + SOUTH):
    if kind == "pine":
        pine(f"pine_{k}", x, y, tall, 700 + k)
    else:
        tree(f"{kind}_{k}", x, y, tall, kind, 600 + k)

# --- The Festival Tree on its hill west of the board, lanterns in its branches, its swing and seats.
FX, FY = -9.4, -0.6
festival = tree("festival_tree", FX, FY, 3.3, "festival", 87)
props = Shape()
for k in range(14):  # paper lanterns hung round the crown's rim
    a = 2 * math.pi * k / 14 + rng.uniform(-0.1, 0.1)
    top = Vector((FX + 1.8 * math.cos(a), FY + 1.6 * math.sin(a), height(FX, FY) + 2.4 + rng.uniform(-0.2, 0.2)))
    tube(props, top + Vector((0, 0, 0.25)), top, 0.006, 0.006, 3, PLAIN, WOOD_DARK)
    blob(props, top - Vector((0, 0, 0.09)), 0.09, PLAIN, PAPER, 1.35, seed=900 + k, rough=0.04)
for k in range(5):  # stone seats in a ring
    a = 2 * math.pi * k / 5 + 0.4
    x, y = FX + 1.25 * math.cos(a), FY + 1.25 * math.sin(a)
    blob(props, (x, y, height(x, y) - 0.05), 0.17, PLAIN, rng.choice((STONE, MOSS_STONE)), 0.7, seed=950 + k, rough=0.12)
sx, sy = FX + 1.1, FY - 0.6  # the swing on the east bough
sz = height(FX, FY) + 1.75
for dy in (-0.16, 0.16):
    tube(props, (sx, sy + dy, sz), (sx, sy + dy, sz - 1.2), 0.008, 0.008, 3, PLAIN, WOOD_PALE)
box(props, (sx, sy, sz - 1.22), (0.16, 0.42, 0.03), PLAIN, WOOD)
place("festival_props", props.mesh("festival_props"))


def tea_pavilion(s, x, y, k=1.0):
    z = height(x, y) - 0.02
    box(s, (x, y, z + 0.12 * k), (1.3 * k, 1.1 * k, 0.24 * k), PLAIN, STONE_DARK, jitter=0.01, rng=rng)
    box(s, (x, y, z + 0.27 * k), (1.15 * k, 0.95 * k, 0.06 * k), PLAIN, WOOD_PALE)
    for dx in (-0.5, 0.5):
        for dy in (-0.4, 0.4):
            tube(s, (x + dx * k, y + dy * k, z + 0.3 * k), (x + dx * k, y + dy * k, z + 1.2 * k), 0.04 * k, 0.04 * k, 5, PLAIN, WOOD_DARK)
    box(s, (x - 0.3 * k, y + 0.4 * k, z + 0.75 * k), (0.55 * k, 0.03, 0.9 * k), PLAIN, PAPER)  # a paper screen on one side
    eave = [(x - 0.85 * k, y - 0.72 * k), (x + 0.85 * k, y - 0.72 * k), (x + 0.85 * k, y + 0.72 * k), (x - 0.85 * k, y + 0.72 * k)]
    ridge = [(x - 0.35 * k, y), (x + 0.35 * k, y)]
    zt, zr = z + 1.18 * k, z + 1.7 * k
    s.face([(*eave[0], zt), (*eave[1], zt), (*ridge[1], zr), (*ridge[0], zr)], PLAIN, ROOF)
    s.face([(*eave[2], zt), (*eave[3], zt), (*ridge[0], zr), (*ridge[1], zr)], PLAIN, ROOF)
    s.face([(*eave[1], zt), (*eave[2], zt), (*ridge[1], zr)], PLAIN, tuple(c * 0.85 for c in ROOF))
    s.face([(*eave[3], zt), (*eave[0], zt), (*ridge[0], zr)], PLAIN, tuple(c * 0.85 for c in ROOF))
    s.face([(*p, zt) for p in eave[::-1]], PLAIN, WOOD_DARK)


pav = Shape()
tea_pavilion(pav, -7.7, 2.9, 1.4)  # a villager (1 m) stands under its eaves (#202)
place("tea_pavilion", pav.mesh("tea_pavilion"))


# --- The five-storey pagoda on the hill at the north-west, past the board's edge. --------
def pagoda(s, x, y, tall=3.6):
    z = height(x, y) - 0.05
    storey = tall * 0.17
    box(s, (x, y, z + 0.12), (1.5, 1.5, 0.24), PLAIN, STONE_DARK, jitter=0.01, rng=rng)
    zc = z + 0.24
    for k in range(5):
        w = 1.05 - 0.13 * k
        box(s, (x, y, zc + storey * 0.35), (w, w, storey * 0.7), PLAIN, WOOD if k % 2 else WOOD_DARK)
        for dx, dy in ((0, 1), (1, 0), (0, -1), (-1, 0)):  # balcony rails in lacquer red
            box(s, (x + dx * w * 0.51, y + dy * w * 0.51, zc + storey * 0.12), (w if dy else 0.03, 0.03 if dy else w, 0.08),
                PLAIN, LACQUER)
        # a flared roof: wide eaves turned up at the corners, rising to the next storey
        e, inner = w * 0.85, w * 0.5
        zt = zc + storey * 0.7
        corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        outer = [(x + cx * e, y + cy * e, zt + 0.07) for cx, cy in corners]
        mid = [(x + (cx * e + (corners[(i + 1) % 4][0] * e)) / 2, y + (cy * e + corners[(i + 1) % 4][1] * e) / 2, zt - 0.02)
               for i, (cx, cy) in enumerate(corners)]
        top = [(x + cx * inner, y + cy * inner, zt + storey * 0.3) for cx, cy in corners]
        for i in range(4):
            j = (i + 1) % 4
            s.face([outer[i], mid[i], top[j], top[i]], PLAIN, ROOF)
            s.face([mid[i], outer[j], top[j]], PLAIN, ROOF)
            s.face([outer[j], mid[i], outer[i]], PLAIN, tuple(c * 0.7 for c in ROOF))  # the eave's underside
        zc = zt + storey * 0.3
    tube(s, (x, y, zc - 0.05), (x, y, zc + tall * 0.2), 0.035, 0.02, 5, PLAIN, linear((120, 96, 60)))  # the spire
    for k in range(5):
        tube(s, (x, y, zc + 0.05 + k * 0.1), (x, y, zc + 0.08 + k * 0.1), 0.07, 0.07, 6, PLAIN, linear((120, 96, 60)))


pag = Shape()
pagoda(pag, -11.2, 5.0)
place("pagoda", pag.mesh("pagoda"))

# --- South, past the edge: the bamboo spout and stone basin by the pond, and the beehives.
south = Shape()
bx, by = PX + 2.6, PY + 1.0
bz = height(bx, by)
blob(south, (bx, by, bz - 0.05), 0.24, PLAIN, STONE, 0.6, seed=31, rough=0.1)
disc(south, (bx, by, bz + 0.15), 0.13, 0.13, PLAIN, POND_DEEP, 10)
tube(south, (bx + 0.45, by, bz), (bx + 0.45, by, bz + 0.55), 0.03, 0.03, 6, PLAIN, linear((150, 150, 80)))
tube(south, (bx + 0.45, by, bz + 0.5), (bx + 0.05, by, bz + 0.36), 0.025, 0.025, 6, PLAIN, linear((160, 162, 88)))
for k in range(4):
    x, y = 2.0 + k * 0.85, -8.6 - (k % 2) * 0.3
    z = height(x, y)
    box(south, (x, y, z + 0.2), (0.42, 0.42, 0.4), PLAIN, WOOD_PALE)
    box(south, (x, y, z + 0.44), (0.5, 0.5, 0.06), PLAIN, WOOD_DARK)
place("pond_and_hives", south.mesh("pond_and_hives"))

# --- North, where the wastes' leaking pipeline waters the garden: dark wet earth is in the ground
# picture; the spring that feeds the stream is a ring of stones at the north edge.
spring = Shape()
for k in range(7):
    a = math.pi * k / 6
    x, y = stream_x(5.7) + 0.5 * math.cos(a), 5.75 + 0.25 * math.sin(a)
    blob(spring, (x, y, height(x, y) - 0.05), rng.uniform(0.1, 0.16), PLAIN, rng.choice((STONE, MOSS_STONE)), 0.55,
         seed=60 + k, rough=0.2)
place("spring", spring.mesh("spring"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/blossom_hills")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/blossom_hills.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/blossom_hills/blossom_hills.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# Previews: the play view's slant, the view from straight above, and a low painting view.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.78, 0.84, 0.92, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1.0, 0.97, 0.92), 0.02
sun.rotation_euler = (math.radians(50), 0, math.radians(70))  # soft morning light from the east
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 36),
                                     ("painting", 66, (1600, 912), 1.2, 26)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 15.5, 62 if name == "slant" else 32
    if name == "top":
        camera.location = (-1.5, -1.5, 30)
        cam.ortho_scale = 21
    if name == "painting":
        camera.location.x -= 2.0
        camera.rotation_euler = (t, 0, math.radians(-8))
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/blossom_hills_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
