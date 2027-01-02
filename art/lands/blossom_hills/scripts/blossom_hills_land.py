"""Build the blossom hills land to docs/import-format.md.

    Blender -b -P art/lands/blossom_hills/scripts/blossom_hills_land.py

Needs the textures from blossom_hills_textures.py and blossom_hills_ground.py. Writes
models/blossom_hills.blend, assets/art/blossom_hills/blossom_hills.glb and previews in renders/
(-- --no-previews leaves those out). Then run art/tools/lighten_land.py and share_textures.py on it.

A Japanese garden among soft rolling hills (decisions, 15 Dec; the look is bh-garden-stream_s105).
Most fields are raked gravel, three are moss and grass, with stepping-stone paths between them.
Decision (24 Dec): the fields lie calmly on one gentle slope instead of sagging between raised
corners; the hills roll outside the board. A stream winds between the left and middle columns,
under two red arched bridges, down into a pond past the south edge. Its koi are not here: they
swim, so assets/art/blossom_hills_koi.gd makes them at import. Past the west edge (the board's
outer edge) the hills rise with the Festival Tree, its tea pavilion and the five-storey pagoda;
past the south edge, the pond, the bamboo spout and the beehives. blossom_hills_garden.py says
where the beds and the water lie.
"""
import math, os, random, sys
from pathlib import Path
import bpy, bmesh
from mathutils import Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, tube  # noqa: E402
sys.path.insert(0, str(here.parent))
from blossom_hills_garden import (CENTRES, HALF, HEAD, LANE_X, LANES_Y, POND_LEVEL, PRX, PRY, PX, PY, STREAM,  # noqa: E402
                                  OUTLET, ARM, ARM_HALF, arm, outlet, smoothstep, stream_x, water_level)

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

# The game's light is strong and its shadows deep: colours any darker than these turn black there.
STONE, STONE_DARK, MOSS_STONE = linear((206, 203, 192)), linear((172, 170, 160)), linear((158, 172, 128))
WOOD, WOOD_DARK, WOOD_PALE = linear((172, 124, 84)), linear((126, 92, 68)), linear((214, 178, 134))
LACQUER, LACQUER_DARK = linear((214, 78, 48)), linear((184, 60, 40))  # vermilion, as garden bridges are painted
IRON = linear((84, 80, 84))
ROOF = linear((112, 120, 134))
PAPER = linear((240, 226, 196))
SAKURA = [linear((246, 198, 212)), linear((240, 186, 204)), linear((250, 214, 222))]
ALMOND = [linear((246, 242, 236)), linear((238, 232, 228))]
MAPLE = [linear((196, 70, 52)), linear((176, 58, 46))]
PINE = [linear((112, 146, 92)), linear((98, 132, 84))]
SHALLOW, WATERS = linear((150, 200, 184)), linear((92, 160, 156))
POND_DEEP = WATERS


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


FLAT = 1.6  # the clear circle in each field's middle lies on the field's own plane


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


def rolling(x, y):
    """The hills past the board, rising gently toward the west and south (the board's outer
    edges) and falling to 0 at the north and east borders, where the neighbours meet."""
    h = 0.5 + 0.3 * math.sin(0.5 * x + 0.9) * math.cos(0.45 * y - 0.2) + 0.18 * math.sin(0.32 * (x - y) + 0.5)
    h -= 0.035 * (x + y)
    return max(0.0, h) * smoothstep(0.0, 3.0, 6 - y) * smoothstep(0.0, 3.0, 6 - x)


# The garden is one gentle slope, down to the south and a little to the east: metres a metre.
SLOPE_X, SLOPE_Y, MIDDLE = -0.012, 0.02, 0.05


def slope(x, y):
    return MIDDLE + SLOPE_X * x + SLOPE_Y * y


def base_height(x, y):
    """The ground before the stream and the pond are cut into it: the slope under the beds, the
    mossy lanes a hand's breadth of nothing higher, and the hills taking over past the board."""
    d = min(max(abs(x - cx), abs(y - cy)) for cx, cy in CENTRES)
    h = slope(x, y) + 0.035 * smoothstep(1.62, 1.85, d)
    h *= smoothstep(0.0, 0.35, 6 - y) * smoothstep(0.0, 0.35, 6 - x)  # 0 right at the north and east borders
    hills = max(smoothstep(0.1, 3.0, -6 - x), smoothstep(0.4, 5.4, -6 - y))
    return h * (1 - hills) + (rolling(x, y) + hills_out(x, y)) * hills


def height(x, y):
    """The ground, with the stream's bed and the pond cut into it."""
    h = base_height(x, y)
    pd = math.hypot((x - PX) / PRX, (y - PY) / PRY)
    pond = 1 - smoothstep(0.7, 1.4, pd)
    h = h * (1 - pond) + (POND_LEVEL - 0.2) * pond
    past, beside = outlet(x, y)
    if past > 0:  # the brook that runs out of it, in a little valley through the hills
        cut = 1 - smoothstep(0.42, 1.7, beside)
        h = min(h, h * (1 - cut) + (POND_LEVEL - 0.11 - 0.02 * past) * cut)
    if x > PX and -9.5 < y < -4.5:  # the arm of the river that feeds it, in a little valley of its own
        off, level = arm(x, y)
        cut = 1 - smoothstep(ARM_HALF - 0.02, ARM_HALF + (1.3 if y < -6.2 else 0.3), off)
        h = min(h, h * (1 - cut) + (level - 0.15) * cut)
    if y > PY:
        # round at the spring where it rises, then an even bed with soft banks
        w = math.hypot(x - stream_x(y), max(0.0, y - HEAD) * 1.3)
        bed = 1 - smoothstep(HALF - 0.16, HALF + 0.17, w)
        h = h * (1 - bed) + min(h, water_level(y) - 0.16) * bed
    return h


def column(u, y):
    """Where the ground's column u runs at y: beside the stream the columns wind with it, so its
    banks are clean lines and not steps from square to square."""
    k = 1 - smoothstep(0.6, 1.9, abs(u - STREAM))
    return u + (stream_x(y) - STREAM) * k


BESIDE = [STREAM + side * d for d in (0.0, 0.12, 0.2, 0.26, 0.31, 0.36, 0.41, 0.46, 0.53, 0.62) for side in (-1, 1)]
COLUMNS = sorted(set(BESIDE) | {-6 + 0.15 * k for k in range(81) if abs(-6 + 0.15 * k - STREAM) > 0.68})


def ground_mesh(name, columns, y0, y1, step, mat, uv_of, banks=""):
    """The ground over some columns. `banks` names the sides where another land begins lower
    down ("n", "e", and "s" for the south side's last metres): there the hill ends in a mossy bank
    instead of an open edge."""
    bm = bmesh.new()
    nx, ny = len(columns) - 1, round((y1 - y0) / step)
    rows = [y0 + (y1 - y0) * j / ny for j in range(ny + 1)]
    grid = [[bm.verts.new((column(u, y), y, height(column(u, y), y))) for y in rows] for u in columns]
    uv = bm.loops.layers.uv.new()
    for i in range(nx):
        for j in range(ny):
            f = bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
            f.smooth = True
            for loop in f.loops:
                loop[uv].uv = uv_of(loop.vert.co)
    for side in banks:
        top = {"n": [grid[i][-1] for i in range(nx, -1, -1)], "e": grid[-1], "s": [g[0] for g, u in zip(grid, columns) if u > 3.8]}[side]
        out = Vector({"n": (0, 1, 0), "e": (1, 0, 0), "s": (0, -1, 0)}[side])
        lines = [top]
        for down, far in ((0.25, 0.1), (0.6, 0.2), (1.0, 0.3)):
            line = []
            for k, v in enumerate(top):
                drop = (v.co.z + 0.5) * down
                bulge = far * (1 + 0.6 * math.sin(k * 1.7 + down * 5) * math.sin(k * 0.61)) * min(1, drop)
                line.append(bm.verts.new(v.co + out * bulge - Vector((0, 0, drop))))
            lines.append(line)
        for upper, lower in zip(lines, lines[1:]):
            for k in range(len(top) - 1):
                f = bm.faces.new((upper[k], lower[k], lower[k + 1], upper[k + 1]))
                f.smooth = True
                for loop in f.loops:
                    p = loop.vert.co
                    loop[uv].uv = uv_of(Vector((p.x, p.y + p.z, 0)) if side != "e" else Vector((p.x + p.z, p.y, 0)))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


# --- Field empties: at each field's middle, on its height and leaning with the slope (#185). ----
for i, (x, y) in enumerate(CENTRES):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, slope(x, y))
    e.rotation_euler = (math.atan(SLOPE_Y), -math.atan(SLOPE_X), 0)
    scene.collection.objects.link(e)
    print("FIELD", i, round(slope(x, y), 3))

# --- Ground: the land's painted 12 m picture, and the mossy hills past the west and south edges.
place("ground", ground_mesh("garden", COLUMNS, -6, 6, 0.15, GARDEN, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))
WEST_COLUMNS = [-14 + 0.4 * k for k in range(20)] + [-6]
place("hills_west", ground_mesh("hills_west", WEST_COLUMNS, -6, 6, 0.3, HILLS, lambda p: (p.x / 2.5, p.y / 2.5), banks="n"))
place("hills_south", ground_mesh("hills_south", WEST_COLUMNS[:-1] + COLUMNS, -12, -6, 0.3, HILLS, lambda p: (p.x / 2.5, p.y / 2.5), banks="es"))

# A tongue of moss under the jungle's corner, where the arm of the river cuts through both lands' edges.
tongue = Shape()
for k in range(10):
    y0, y1 = -6.9 + 0.13 * k, -6.9 + 0.13 * (k + 1)
    quad = [(5.98, y0, height(6, y0) - 0.004), (6.6, y0, height(6, y0) - 0.02), (6.6, y1, height(6, y1) - 0.02), (5.98, y1, height(6, y1) - 0.004)]
    tongue.face(quad, HILLS, (1, 1, 1), [(x / 2.5, y / 2.5) for x, y, _z in quad])
place("hills_tongue", tongue.mesh("hills_tongue"))

nav = Shape()
for line in (-6, -2, 2, 6):  # the grid lines, over the bridges where they cross the water
    for k in range(24):
        t0, t1 = -6 + k * 0.5, -6 + (k + 1) * 0.5
        lo, hi = max(-6, line - 0.4), min(6, line + 0.4)
        for quad in (((lo, t0), (hi, t0), (hi, t1), (lo, t1)), ((t0, lo), (t1, lo), (t1, hi), (t0, hi))):
            nav.face([(x, y, base_height(x, y) + 0.02) for x, y in quad], PLAIN, STONE)
nav_object = place("paths-navmesh", nav.mesh("paths-navmesh"))

# --- The water: one sheet from the spring down the stream and out over the pond, a little wider
# than its bed so the ground draws its edge. Pale over the shallows, deeper along the middle. The
# koi are made at import (assets/art/blossom_hills_koi.gd).
water = Shape()


def reach_of(y):
    """The sheet's middle and half its width at y."""
    stream = HALF + 0.1 if y > PY + 0.3 else 0.0
    pond = PRX * 1.16 * math.sqrt(max(0.0, 1 - ((y - PY) / (PRY * 1.16)) ** 2))
    return stream_x(y), max(stream, pond)


ACROSS = (-1.0, -0.72, -0.35, 0.0, 0.35, 0.72, 1.0)
TONES = [tuple(a * (1 - k) + b * k for a, b in zip(SHALLOW, WATERS)) for k in (0.0, 0.35, 0.9, 1.0, 0.9, 0.35, 0.0)]
low = PY - PRY * 1.15
ys = [HEAD + 0.4 - (HEAD + 0.4 - low) * k / 44 for k in range(45)]
for y0, y1 in zip(ys, ys[1:]):
    (a, w0), (b, w1) = reach_of(y0), reach_of(y1)
    for k in range(6):
        water.face([(a + ACROSS[k] * w0, y0, water_level(y0)), (b + ACROSS[k] * w1, y1, water_level(y1)),
                    (b + ACROSS[k + 1] * w1, y1, water_level(y1)), (a + ACROSS[k + 1] * w0, y0, water_level(y0))],
                   WATER, [TONES[k], TONES[k], TONES[k + 1], TONES[k + 1]])
# The arm of the river from the jungle falls, into the pond.
line = []
for (x0, y0), (x1, y1) in zip(ARM, ARM[1:]):
    line += [(x0 + (x1 - x0) * k / 4, y0 + (y1 - y0) * k / 4) for k in range(4)]
line.append(ARM[-1])
for _ in range(3):  # no corners
    line = [line[0]] + [tuple((a + 2 * b + c) / 4 for a, b, c in zip(*three)) for three in zip(line, line[1:], line[2:])] + [line[-1]]
sides = []
for k, (x, y) in enumerate(line):
    (xa, ya), (xb, yb) = line[max(k - 1, 0)], line[min(k + 1, len(line) - 1)]
    long_ = math.hypot(xb - xa, yb - ya)
    nx, ny, w = -(yb - ya) / long_, (xb - xa) / long_, ARM_HALF + 0.12
    z = arm(x, y)[1] + 0.002
    sides.append([(x + nx * w * s_, y + ny * w * s_, z) for s_ in (-1, 0, 1)])
for p, q in zip(sides, sides[1:]):
    for k in (0, 1):
        tones = [SHALLOW, SHALLOW, WATERS, WATERS] if k == 0 else [WATERS, WATERS, SHALLOW, SHALLOW]
        water.face([p[k], q[k], q[k + 1], p[k + 1]], WATER, tones)
place("water", water.mesh("water"))

# Stones along the banks, in loose groups.
banks = Shape()
for n, (y, side) in enumerate(((3.7, 1), (3.4, 1), (2.9, -1), (1.1, 1), (0.8, 1), (0.3, -1), (-0.9, -1), (-1.15, -1),
                               (-3.0, 1), (-3.3, 1), (-4.6, -1), (-5.1, 1), (-5.35, 1))):
    x = stream_x(y) + side * (HALF + 0.1)
    blob(banks, (x, y, water_level(y) - 0.05), rng.uniform(0.09, 0.16), PLAIN,
         rng.choice((STONE, STONE_DARK, MOSS_STONE)), 0.6, seed=400 + n, rough=0.12)
for k in range(13):  # round the pond
    t = 2 * math.pi * k / 13 + rng.uniform(-0.12, 0.12)
    x, y = PX + PRX * 1.06 * math.cos(t), PY + PRY * 1.08 * math.sin(t)
    if outlet(x, y)[0] > 0 and outlet(x, y)[1] < 0.6 or arm(x, y)[0] < 0.55:
        continue
    if abs(x - stream_x(y)) < 0.75 and y > PY:
        continue
    blob(banks, (x, y, POND_LEVEL - 0.06), rng.uniform(0.15, 0.27), PLAIN, rng.choice((STONE, STONE_DARK, MOSS_STONE)),
         0.6, seed=500 + k, rough=0.12)
place("bank_stones", banks.mesh("bank_stones"))


# --- The red arched bridges where the cross paths meet the stream. ----------------
def bridge(s, x, y):
    """Level treads of pale wood on a vermilion arch, with vermilion rails and dark caps on the
    end posts. The treads are level so the whole deck takes the same light."""
    span, wide, rise, n = 1.66, 0.62, 0.48, 11  # high enough for the drone to glide under
    foot = min(base_height(x - span / 2, y), base_height(x + span / 2, y))
    arc = lambda t: (x - span / 2 + span * t, foot + 0.02 + rise * math.sin(math.pi * t))
    for k in range(n):
        xa, za = arc((k + 0.5) / n)
        box(s, (xa, y, za + 0.02), (span / n - 0.014, wide, 0.045), PLAIN, WOOD_PALE if k % 3 else tuple(c * 0.86 for c in WOOD_PALE))
    for side in (-1, 1):
        yy = y + side * (wide / 2 + 0.015)
        line = [arc(k / 8) for k in range(9)]
        for (xa, za), (xb, zb) in zip(line, line[1:]):  # the arch's beam, then the hand rail and the one below it
            box_between(s, (xa, yy, za - 0.02), (xb, yy, zb - 0.02), 0.035, 0.1, LACQUER_DARK)
            tube(s, (xa, yy, za + 0.33), (xb, yy, zb + 0.33), 0.024, 0.024, 6, PLAIN, LACQUER)
            tube(s, (xa, yy, za + 0.19), (xb, yy, zb + 0.19), 0.013, 0.013, 4, PLAIN, LACQUER)
        for k in range(0, 9, 2):
            xa, za = line[k]
            end = k in (0, 8)
            tube(s, (xa, yy, za - 0.05), (xa, yy, za + (0.4 if end else 0.33)), 0.034 if end else 0.02, 0.034 if end else 0.02, 6, PLAIN, LACQUER)
            if end:
                blob(s, (xa, yy, za + 0.39), 0.042, PLAIN, IRON, 1.3, seed=3, rough=0.02)


def box_between(s, a, b, wide, high, colour):
    """A beam from a to b along x, `wide` across and `high` up and down."""
    (xa, y, za), (xb, _, zb), w, h = a, b, wide / 2, high / 2
    s.face([(xa, y - w, za + h), (xb, y - w, zb + h), (xb, y + w, zb + h), (xa, y + w, za + h)], PLAIN, colour)
    s.face([(xa, y - w, za - h), (xb, y - w, zb - h), (xb, y - w, zb + h), (xa, y - w, za + h)], PLAIN, colour)
    s.face([(xb, y + w, zb - h), (xa, y + w, za - h), (xa, y + w, za + h), (xb, y + w, zb + h)], PLAIN, colour)
    s.face([(xb, y - w, zb - h), (xa, y - w, za - h), (xa, y + w, za - h), (xb, y + w, zb - h)], PLAIN, colour)


bridges = Shape()
for y in LANES_Y:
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
            PLAIN, linear((92, 80, 66)))
    roof = [(x - 0.26 * k, y - 0.26 * k), (x + 0.26 * k, y - 0.26 * k), (x + 0.26 * k, y + 0.26 * k), (x - 0.26 * k, y + 0.26 * k)]
    top = (x, y, z + 0.7 * k)
    for a, b in zip(roof, roof[1:] + roof[:1]):
        s.face([(*a, z + 0.57 * k), (*b, z + 0.57 * k), top], PLAIN, MOSS_STONE)
    s.face([(*p, z + 0.57 * k) for p in roof[::-1]], PLAIN, STONE_DARK)
    blob(s, (x, y, z + 0.68 * k), 0.045 * k, PLAIN, STONE, 1.0, seed=int(x * 7 + y * 3), rough=0.1)


lanterns = Shape()
for x, y in ((LANE_X, 2.0), (LANE_X, -2.0), (LANE_X, 5.6), (-5.95, 2.0), (-5.95, -2.0)):
    stone_lantern(lanterns, x, y)
    print("LANTERN", x, y, round(height(x, y) + 0.47, 2))  # its light, for game/world/land_night.gd
place("stone_lanterns", lanterns.mesh("stone_lanterns"))

steps = Shape()
for line in (*LANES_Y, LANE_X):  # along the cross paths, and the lane between the middle and right columns
    across = line != LANE_X
    t = -5.45
    while t < 5.7:
        x, y = (t, line) if across else (line, t)
        near_lantern = abs(x - LANE_X) < 0.34 and min(abs(y - k) for k in (*LANES_Y, 5.6)) < 0.34
        if (across and abs(x - stream_x(y)) < 1.1) or near_lantern:
            t += 0.2
            continue
        r = rng.uniform(0.17, 0.21)
        a = (x + rng.uniform(-0.03, 0.03), y + rng.uniform(-0.03, 0.03))
        disc(steps, (*a, height(x, y) + 0.03), r, r * rng.uniform(0.8, 0.95), PLAIN,
             rng.choice((STONE, STONE, STONE_DARK)), 10, 0.07, seed=int(t * 50 + line * 7))
        t += rng.uniform(0.5, 0.58)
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


girth_of = {"sakura": 0.11, "almond": 0.11, "maple": 0.11, "festival": 0.32}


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
    tube(s, fork, centre, girth_of[kind] * 0.6, girth_of[kind] * 0.2, 5, BARK, (1, 1, 1))  # one limb up the middle, into the crown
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
SOUTH = [(-5.6, -7.4, 2.7, "sakura"), (0.9, -8.9, 2.5, "sakura"), (3.6, -7.9, 2.9, "almond"), (5.4, -9.6, 3.2, "sakura"),
         (0.7, -11.2, 2.6, "maple"), (-6.2, -10.6, 3.0, "sakura"), (2.2, -11.0, 2.4, "pine"), (-9.8, -8.6, 2.8, "almond")]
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
    for i in range(4):  # the cap over the top storey
        s.face([top[i], top[(i + 1) % 4], (x, y, zc + 0.12)], PLAIN, ROOF)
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
    x, y = stream_x(HEAD) + 0.5 * math.cos(a), HEAD + 0.38 * math.sin(a)
    blob(spring, (x, y, water_level(y) - 0.05), rng.uniform(0.12, 0.18), PLAIN, rng.choice((STONE, MOSS_STONE)), 0.55,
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

if "--no-previews" in sys.argv:
    sys.exit(0)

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
