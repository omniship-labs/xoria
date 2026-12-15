"""Build the jungle falls land to docs/import-format.md.

    Blender -b -P art/lands/jungle_falls/scripts/jungle_falls_land.py

Needs the textures from jungle_falls_textures.py. Writes models/jungle_falls.blend,
assets/art/jungle_falls/jungle_falls.glb and previews in renders/.

A dense jungle round an old ruin (decision, 15 Dec; the look is jf-concept-ruins_s103). The
fields are nine old mossy stone platforms, a little west of the land's middle, each at its own
height and tilted a little where roots lifted it (#185). Lanes of trodden earth run between them.
The village green's river branch comes in at the north edge on the east side and runs south to
the pool at the foot of the tall fall. The slim jungle mountain stands in the south-east corner
(the board floats, so it has to stand on the island) and the fall drops from high on its north
face into the pool. The pool overflows round the mountain's foot and pours over the island's
cliff at the south border, where roots and vines hang down the rock. Everything that must show
stays above -0.05, the floating island's top.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Euler, Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
sys.path.insert(0, str(here.parent))
from kit import Shape, blob, box, disc, linear, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/jungle_falls")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(88)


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


JUNGLE = material("jungle", "ground.png", vcol=False)     # the 12 m land: floor, lanes, river bed
ROCK = material("rock-vcol", "rock.png")                  # the mountain, mossy where it is gentle
TOP = material("stone-top", "stone.png", vcol=False)      # the platforms' tops, where the marks stand
WALL = material("wall-vcol", "wall.png")                  # the platforms' sides
BARK = material("bark-vcol", "bark.png")
# Crowns and plants: painted leaf cards. "tufts" sways like the pines, "fern" like low plants.
LEAF = material("tufts-leaf-vcol", "leaf.png", cutout=True, culling=False)
PALM = material("tufts-palm-vcol", "palm.png", cutout=True, culling=False)
FERN = material("fern-vcol", "fern.png", cutout=True, culling=False)
FALL = material("fall", "fall.png", vcol=False, culling=False)           # the game scrolls it downward
PLAIN = material("plain-vcol")
WATER = material("water-vcol")
ROPES = material("rope-vcol")                             # vine bridges: the game swings them

STONE, STONE_DARK = linear((150, 146, 132)), linear((104, 100, 90))
MOSS = [linear((86, 124, 54)), linear((104, 140, 62)), linear((70, 104, 46))]
VINE, VINE_DARK = linear((84, 112, 52)), linear((58, 80, 40))
ROOT = linear((96, 74, 54))
WOOD, ROPE = linear((126, 92, 62)), linear((150, 128, 88))
GREENS = [linear((96, 150, 70)), linear((80, 136, 62)), linear((112, 160, 78)), linear((70, 122, 64))]
FLOWERS = [linear((214, 48, 38)), linear((232, 120, 36)), linear((200, 36, 60))]
POOL, POOL_DEEP = linear((70, 176, 172)), linear((44, 136, 140))
WATER_Z = -0.03  # as the village green's canals, just above the island's top


def place(name, mesh, at=(0, 0, 0), turn=0.0):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler = at, (0, 0, turn)
    scene.collection.objects.link(o)
    return o


from jungle_falls_land_layout import (HALF, LANES_X, LANES_Y, MX, MY, PLATFORMS, PR, PX, PY, RHALF, SOUTH_LANE,  # noqa: E402
                                      SPILL, river_x, smoothstep)


def pose(i):
    x, y, h, ax, ay, yaw = PLATFORMS[i]
    return Vector((x, y, h)), Euler((math.radians(ay), math.radians(-ax), math.radians(yaw))).to_matrix()


def top_point(i, u, v):
    c, r = pose(i)
    return c + r @ Vector((u, v, 0))


def in_platform(x, y, pad=0.0):
    for i in range(9):
        c, r = pose(i)
        d = r.transposed() @ (Vector((x, y, 0)) - Vector((c.x, c.y, 0)))
        if abs(d.x) < HALF + pad and abs(d.y) < HALF + pad:
            return i
    return None


# --- The mountain: slim and tall, standing in the south-east corner (it has to stand on the island).
MH = 12.5        # its top
MBASE = 1.2      # its radius at the foot


def spire_radius(a, z):
    """The mountain's radius at angle a and height z: wide at the foot, a slim neck, a knobbly top,
    with ribs and ledges, and a notch on the north face where the fall comes out."""
    t = max(0.0, z) / MH
    r = MBASE * (1 - 0.62 * t ** 0.7)
    r += 0.16 * max(0.0, math.sin(z * 1.9)) ** 3          # ledges every metre or so, jutting out
    r += 0.09 * math.sin(a * 5 + z * 0.7) + 0.07 * math.sin(a * 3 - z * 1.3)  # buttresses and gullies
    r *= 1 + 0.14 * math.sin(a * 2 + 0.6)
    if abs(a - math.pi / 2) < 0.35 and z > 3:              # the gully the fall has cut
        r -= 0.12
    return max(0.15, r)


def spire_centre(z):
    """It leans a little to the south-east as it rises, away from the board."""
    return MX + 0.025 * z, MY - 0.03 * z


def floor(x, y):
    """The jungle floor: low and rolling, 0 at the north, west and east edges; a mossy mound round
    the mountain's foot; the island's lip along the south edge."""
    # kept above 0.1 m: the game lays its play glow at 0.07 m, under the ground of a painted land
    h = 0.2 + 0.05 * math.sin(x * 1.3 + 0.4) * math.cos(y * 1.1) + 0.03 * math.sin((x - y) * 2.3)
    h *= smoothstep(0.0, 0.4, 6 - y) * smoothstep(0.0, 0.4, 6 + x) * smoothstep(0.0, 0.4, 6 - x)
    h += 0.5 * (1 - smoothstep(MBASE, MBASE + 1.3, math.hypot(x - MX, y - MY))) * smoothstep(-6.4, -5.6, y)
    return h


def cut(h, x, y, along, half, depth):
    """Lower the ground to `depth` along a water course."""
    w = min(math.hypot(x - ax, y - ay) for ax, ay in along)
    k = 1 - smoothstep(half * 0.6, half + 0.25, w)
    return h * (1 - k) + depth * k


RIVER = [(river_x(y), y) for y in [6.2 - k * 0.2 for k in range(int((6.2 - PY) / 0.2) + 1)]]
SPILL_LINE = [(SPILL[k][0] + (SPILL[k + 1][0] - SPILL[k][0]) * t / 4, SPILL[k][1] + (SPILL[k + 1][1] - SPILL[k][1]) * t / 4)
              for k in range(len(SPILL) - 1) for t in range(4)] + [SPILL[-1]]


def height(x, y):
    h = floor(x, y)
    h = cut(h, x, y, RIVER, RHALF, WATER_Z - 0.06)
    h = cut(h, x, y, SPILL_LINE, 0.16, WATER_Z - 0.05)
    pd = math.hypot(x - PX, (y - PY) * 1.1) / PR
    k = 1 - smoothstep(0.85, 1.25, pd)
    return h * (1 - k) + (WATER_Z - 0.14) * k


def ground_mesh(name, x0, x1, y0, y1, step, mat, uv_of, colour_of=None):
    bm = bmesh.new()
    nx, ny = round((x1 - x0) / step), round((y1 - y0) / step)
    grid = [[bm.verts.new((x0 + i * step, y0 + j * step, height(x0 + i * step, y0 + j * step)))
             for j in range(ny + 1)] for i in range(nx + 1)]
    uv = bm.loops.layers.uv.new()
    col = bm.loops.layers.color.new("Col") if colour_of else None
    for i in range(nx):
        for j in range(ny):
            f = bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
            f.smooth = True
            for loop in f.loops:
                loop[uv].uv = uv_of(loop.vert.co)
                if col:
                    loop[col] = (*colour_of(loop.vert.co, f), 1)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return me


# --- Field empties: the middle of each platform's top, at its height and tilt (#185). ----
for i in range(9):
    x, y, h, ax, ay, yaw = PLATFORMS[i]
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, h)
    e.rotation_euler = (math.radians(ay), math.radians(-ax), math.radians(yaw))
    scene.collection.objects.link(e)

# --- Ground: the land's painted 12 m picture, with a strip out to the island's cliff at the south.
place("ground", ground_mesh("jungle", -6, 6, -6.2, 6, 0.2, JUNGLE, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))


def rock_colour(p, normal):
    """Moss and green low down and on the ledges, bare warm rock on the steep upper face."""
    green = 0.55 + 0.45 * math.sin(p.z * 1.9 + math.atan2(p.y - MY, p.x - MX) * 2) ** 2  # bands of growth on the ledges
    green *= 1 - smoothstep(8.5, 12.0, p.z) * 0.75                                    # the bare rocky top
    k = 0.88 + 0.18 * math.sin(p.x * 3.1 + p.z * 1.7)
    return tuple((r * (1 - green) + g * green) * k for r, g in zip((1.0, 0.95, 0.88), (0.34, 0.58, 0.24)))


def spire():
    """The mountain as rings of rock from the foot to a rounded top. Its own object, so the game can
    fade it when it stands between the camera and a field."""
    s = Shape()
    n, rings = 12, 26
    zs = [-0.3 + (MH + 0.3) * (k / rings) ** 0.9 for k in range(rings + 1)]
    pts = []
    for z in zs:
        cx, cy = spire_centre(z)
        ring = []
        for j in range(n):
            a = 2 * math.pi * j / n
            r = spire_radius(a, z) * rng.uniform(0.9, 1.1)
            ring.append(Vector((cx + r * math.cos(a), cy + r * math.sin(a), z + rng.uniform(-0.08, 0.08))))
        pts.append(ring)
    for k in range(rings):
        for j in range(n):
            q = [pts[k][j], pts[k][(j + 1) % n], pts[k + 1][(j + 1) % n], pts[k + 1][j]]
            normal = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
            mid = sum(q, Vector()) / 4
            s.face(q, ROCK, rock_colour(mid, normal), [(j / n * 2, zs[k] / 3), ((j + 1) / n * 2, zs[k] / 3),
                                                       ((j + 1) / n * 2, zs[k + 1] / 3), (j / n * 2, zs[k + 1] / 3)])
    top = Vector((*spire_centre(MH + 0.5), MH + 0.5))
    for j in range(n):
        s.face([pts[-1][j], pts[-1][(j + 1) % n], top], ROCK, (0.95, 0.9, 0.84), [(0, 0), (1, 0), (0.5, 0.4)])
    return s


place("mountain", spire().mesh("mountain"))

nav = Shape()


def lane(points, half=0.3):
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        d = Vector((bx - ax, by - ay, 0)).normalized()
        side = Vector((-d.y, d.x, 0)) * half
        a, b = Vector((ax, ay, 0)), Vector((bx, by, 0))
        quad = [a - side, b - side, b + side, a + side]
        nav.face([(p.x, p.y, height(p.x, p.y) + 0.02) for p in quad], PLAIN, STONE)


for lx in LANES_X:  # north-south lanes between the platforms
    lane([(lx, -5.9 + k * 0.5) for k in range(24)])
for ly in LANES_Y:  # east-west lanes
    lane([(-5.9 + k * 0.5, ly) for k in range(19)])
lane([(-5.9 + k * 0.5, SOUTH_LANE) for k in range(19)])   # along the south, short of the spill
lane([(4.45, 5.9 - k * 0.5) for k in range(12)])           # the east bank, down to the pool
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))


# --- The platforms: old blocks of stone, mossy, their tops open for the marks. ----------
def platform(s, i):
    c, r = pose(i)
    n = 4
    # the top, in a 4 by 4 grid so the stone picture lies flat across it
    for a in range(n):
        for b in range(n):
            u0, u1 = -HALF + 2 * HALF * a / n, -HALF + 2 * HALF * (a + 1) / n
            v0, v1 = -HALF + 2 * HALF * b / n, -HALF + 2 * HALF * (b + 1) / n
            pts = [top_point(i, u, v) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
            uvs = [((u + HALF) / (2 * HALF), (v + HALF) / (2 * HALF)) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
            s.face(pts, TOP, (1, 1, 1), uvs)
    # the sides: straight down from the top's edge into the ground, a little battered (wider at the foot)
    corners = [(-HALF, -HALF), (HALF, -HALF), (HALF, HALF), (-HALF, HALF)]
    for k in range(4):
        (ua, va), (ub, vb) = corners[k], corners[(k + 1) % 4]
        for m in range(3):
            t0, t1 = m / 3, (m + 1) / 3
            p0 = top_point(i, ua + (ub - ua) * t0, va + (vb - va) * t0)
            p1 = top_point(i, ua + (ub - ua) * t1, va + (vb - va) * t1)
            out = (r @ Vector(((ua + ub) / 2, (va + vb) / 2, 0))).normalized() * 0.12
            q0 = Vector((p0.x, p0.y, min(height(p0.x, p0.y), p0.z) - 0.3)) + out
            q1 = Vector((p1.x, p1.y, min(height(p1.x, p1.y), p1.z) - 0.3)) + out
            along = (ua + (ub - ua) * t0 + va + (vb - va) * t0 + 3) / 3, (ua + (ub - ua) * t1 + va + (vb - va) * t1 + 3) / 3
            shade = (0.92, 0.92, 0.88) if k % 2 else (0.78, 0.78, 0.74)
            s.face([q0, q1, p1, p0], WALL, shade,
                   [(along[0], 0), (along[1], 0), (along[1], (p1.z - q1.z) / 1.6), (along[0], (p0.z - q0.z) / 1.6)])
    # a lip of moss and small ferns round the top's rim, leaving the middle clear
    for k in range(18):
        side = k % 4
        t = rng.uniform(-HALF + 0.1, HALF - 0.1)
        u, v = [(t, -HALF), (HALF, t), (t, HALF), (-HALF, t)][side]
        p = top_point(i, u * 0.97, v * 0.97)
        if k < 6:
            blob(s, p - Vector((0, 0, 0.04)), rng.uniform(0.12, 0.2), PLAIN, rng.choice(MOSS), 0.45,
                 seed=i * 100 + k, rough=0.3)
        else:  # flat cushions of moss along the rim
            disc(s, p + Vector((0, 0, 0.012)), rng.uniform(0.12, 0.22), rng.uniform(0.08, 0.14), PLAIN,
                 rng.choice(MOSS), 7, 0.25, i * 100 + k)


plats = Shape()
for i in range(9):
    platform(plats, i)
place("platforms", plats.mesh("platforms"))

# Fallen blocks at the platforms' feet, and roots creeping over their edges.
rubble = Shape()
for i in range(9):
    c, r = pose(i)
    for k in range(3):
        a = rng.uniform(0, 2 * math.pi)
        x, y = c.x + math.cos(a) * (HALF + 0.3), c.y + math.sin(a) * (HALF + 0.3)
        if abs(x) > 5.8 or abs(y) > 5.8 or abs(x - river_x(y)) < 0.6 or in_platform(x, y, 0.05) is not None \
                or math.hypot(x - MX, y - MY) < MBASE + 0.4:
            continue
        sz = rng.uniform(0.22, 0.34)
        box(rubble, (x, y, height(x, y) + sz * 0.3), (sz * 1.3, sz, sz * 0.8), PLAIN, rng.choice((STONE, STONE_DARK)),
            Matrix.Rotation(rng.uniform(0, 3), 3, "Z") @ Matrix.Rotation(rng.uniform(-0.3, 0.3), 3, "X"), 0.03, rng)
    for k in range(3):  # roots: from the top's edge, over the lip and down the side into the ground
        side = rng.randrange(4)
        t = rng.uniform(-HALF + 0.3, HALF - 0.3)
        u, v = [(t, -HALF), (HALF, t), (t, HALF), (-HALF, t)][side]
        rim = top_point(i, u * 0.92, v * 0.92)
        edge = top_point(i, u * 1.04, v * 1.04)
        out = (edge - rim).normalized()
        foot = edge + out * 0.35
        foot.z = height(foot.x, foot.y) - 0.05
        mid = edge + out * 0.1 - Vector((0, 0, (edge.z - foot.z) * 0.5))
        for a, b, ra, rb in ((rim, edge, 0.03, 0.045), (edge, mid, 0.045, 0.05), (mid, foot, 0.05, 0.06)):
            tube(rubble, a, b, ra, rb, 5, PLAIN, ROOT)
place("rubble_and_roots", rubble.mesh("rubble_and_roots"))

# Vines hanging down the platforms' sides.
vines = Shape()
for i in range(9):
    for k in range(5):
        side = rng.randrange(4)
        t = rng.uniform(-HALF + 0.15, HALF - 0.15)
        u, v = [(t, -HALF), (HALF, t), (t, HALF), (-HALF, t)][side]
        p = top_point(i, u * 1.08, v * 1.08)
        low = min(p.z - 0.15, height(p.x, p.y) + rng.uniform(0.05, 0.4))
        pts = [p + Vector((0.03 * math.sin(j * 1.7), 0.03 * math.cos(j * 1.3), -(p.z - low) * j / 4)) for j in range(5)]
        for a, b in zip(pts, pts[1:]):
            tube(vines, a, b, 0.016, 0.014, 3, PLAIN, rng.choice((VINE, VINE_DARK)))
        for j in range(1, 4):  # small leaves along it
            disc(vines, pts[j] + Vector((0.03, 0, 0)), 0.05, 0.03, PLAIN, rng.choice(GREENS), 5)
place("platform_vines", vines.mesh("platform_vines"))

# --- The river, the pool and its overflow to the island's edge. ------------------------------
water = Shape()
for (ax, ay), (bx, by) in zip(RIVER, RIVER[1:]):
    water.face([(ax - RHALF, ay, WATER_Z), (bx - RHALF, by, WATER_Z), (bx + RHALF, by, WATER_Z), (ax + RHALF, ay, WATER_Z)],
               WATER, POOL)
ring = [(PX + PR * 1.12 * math.cos(t) * (1 + 0.06 * math.sin(3 * t)), PY + PR * math.sin(t), WATER_Z)
        for t in (2 * math.pi * k / 28 for k in range(28))]
for k in range(28):
    water.face([(PX, PY, WATER_Z), ring[k], ring[(k + 1) % 28]], WATER, POOL_DEEP)
for (ax, ay), (bx, by) in zip(SPILL_LINE, SPILL_LINE[1:]):
    d = Vector((bx - ax, by - ay, 0)).normalized()
    sx, sy = -d.y * 0.15, d.x * 0.15
    water.face([(ax - sx, ay - sy, WATER_Z), (bx - sx, by - sy, WATER_Z), (bx + sx, by + sy, WATER_Z), (ax + sx, ay + sy, WATER_Z)],
               WATER, POOL)
place("water", water.mesh("water"))

banks = Shape()
for k in range(16):  # mossy stones round the pool, gaps where the river comes in and the overflow leaves
    t = 2 * math.pi * k / 16 + rng.uniform(-0.08, 0.08)
    x, y = PX + PR * 1.22 * math.cos(t), PY + PR * 1.1 * math.sin(t)
    if abs(t - math.pi / 2 - 0.4) < 0.5 or abs(t - 4.1) < 0.4:
        continue
    blob(banks, (x, y, height(x, y) - 0.06), rng.uniform(0.12, 0.22), PLAIN, rng.choice((STONE, STONE_DARK, MOSS[0])),
         0.6, seed=300 + k, rough=0.25)
for k, (x, y) in enumerate(RIVER[2:-4:3] + SPILL_LINE[2::2]):  # and along the river and the overflow
    for side in (-1, 1):
        if rng.random() < 0.45:
            continue
        xx = x + side * (RHALF + 0.06 if y > PY else 0.2)
        if xx > 5.95 or in_platform(xx, y, 0.05) is not None:
            continue
        blob(banks, (xx, y + rng.uniform(-0.1, 0.1), height(xx, y) - 0.05), rng.uniform(0.07, 0.12), PLAIN,
             rng.choice((STONE, STONE_DARK, MOSS[1])), 0.55, seed=400 + k * 2 + side, rough=0.25)
place("bank_stones", banks.mesh("bank_stones"))


def ribbon(s, path, width, v_scale=5.0):
    """A falling sheet of water along `path` (points from top to bottom), widening as it falls."""
    for k in range(len(path) - 1):
        t0, t1 = k / (len(path) - 1), (k + 1) / (len(path) - 1)
        (p0, w0), (p1, w1) = path[k], path[k + 1]
        s.face([p0 - Vector((w0, 0, 0)), p1 - Vector((w1, 0, 0)), p1 + Vector((w1, 0, 0)), p0 + Vector((w0, 0, 0))],
               FALL, (1, 1, 1), [(0, t0 * v_scale), (0, t1 * v_scale), (1, t1 * v_scale), (1, t0 * v_scale)])


# --- The Hidden Fall: from a notch high on the mountain's north face into the pool. ------------
LIPZ = 10.5
lx, ly = spire_centre(LIPZ)
LIP = Vector((lx - 0.05, ly + spire_radius(math.pi / 2, LIPZ) + 0.05, LIPZ))
fall = Shape()
path = []
for k in range(15):
    t = k / 14
    # it leaves the lip outward, then drops nearly straight into the pool's south side
    y = LIP.y + 0.45 * math.sqrt(t) + (PY - 0.45 - LIP.y - 0.45) * t ** 2.2
    path.append((Vector((LIP.x + 0.05 * math.sin(t * 9), y, LIP.z + (WATER_Z - LIP.z) * t ** 1.15)), 0.16 + 0.22 * t))
ribbon(fall, path, 0.2)
for k in range(7):  # white water where it lands, and wet rocks in the notch
    a = 2 * math.pi * k / 7
    blob(fall, (PX + 0.3 * math.cos(a), PY - 0.45 + 0.2 * math.sin(a), WATER_Z - 0.04), rng.uniform(0.1, 0.17), PLAIN,
         linear((236, 244, 246)), 0.35, seed=500 + k, rough=0.3)
for k in range(3):
    blob(fall, LIP + Vector((rng.uniform(-0.3, 0.3), -0.12, rng.uniform(-0.15, 0.25))), rng.uniform(0.14, 0.22), PLAIN,
         STONE_DARK, 0.8, seed=520 + k, rough=0.3)
place("hidden_fall", fall.mesh("hidden_fall"))

# --- The south border: the island's cliff. The overflow pours over the edge into the clouds, roots
# and vines hang down the rock, and ferns and leaves lean out over the drop. --------------------
EDGE = -6.25
over = Shape()
sx, sy = SPILL[-1]
path = []
for k in range(13):
    t = k / 12
    path.append((Vector((sx + 0.04 * math.sin(t * 7), EDGE - 0.15 - 0.6 * math.sqrt(t) - 0.3 * t, WATER_Z - 9.0 * t ** 1.3)),
                 0.13 + 0.35 * t))
ribbon(over, path, 0.15, 4.0)
place("edge_fall", over.mesh("edge_fall"))

edge = Shape()
for k in range(20):  # roots and vines over the lip and down the island's rock
    x = -5.8 + k * 0.58 + rng.uniform(-0.2, 0.2)
    if abs(x - sx) < 0.35:
        continue
    top = Vector((x, -6.0, height(x, -6.0) - 0.02))
    lip = Vector((x + rng.uniform(-0.05, 0.05), EDGE - 0.05, -0.08))
    low = lip + Vector((rng.uniform(-0.15, 0.15), -0.15 - rng.uniform(0, 0.15), -rng.uniform(0.3, 1.1)))
    root = rng.random() < 0.3
    for a, b in ((top, lip), (lip, low)):
        tube(edge, a, b, 0.03 if root else 0.015, 0.025 if root else 0.012, 4 if root else 3, PLAIN,
             ROOT if root else rng.choice((VINE, VINE_DARK)))
    if not root:
        for j in range(3):
            disc(edge, lip.lerp(low, (j + 1) / 4) + Vector((0, -0.03, 0)), 0.05, 0.03, PLAIN, rng.choice(GREENS), 5)
for k in range(9):  # mossy rocks along the lip
    x = -5.6 + k * 1.3 + rng.uniform(-0.3, 0.3)
    if abs(x - sx) < 0.4 or x > 4.0:
        continue
    blob(edge, (x, -6.05, height(x, -6.0) - 0.06), rng.uniform(0.14, 0.24), PLAIN, rng.choice((STONE, STONE_DARK, MOSS[2])),
         0.6, seed=700 + k, rough=0.3)
place("south_edge", edge.mesh("south_edge"))


# --- Vine bridges between some platform tops. -------------------------------------------------
def swinging(s, start, a, b):
    """Hand the faces added since `start` to the rope material, each corner's u set to how far it
    may swing: nothing at the anchored ends, most in the middle (rope_swing.gdshader)."""
    a, b = Vector(a), Vector(b)
    span = b - a
    for fi in range(start, len(s.faces)):
        s.mats[fi] = ROPES
        s.uvs[fi] = [(math.sin(math.pi * max(0.0, min(1.0, (Vector(s.verts[vi]) - a).dot(span) / span.length_squared))), 0)
                     for vi in s.faces[fi]]


def vine_bridge(s, a, b, sag=0.28):
    """Short slats hung on two twisted lianas, with leaves along the hand vines."""
    a, b = Vector(a), Vector(b)
    n = max(5, int((b - a).length / 0.2))
    d = (b - a).normalized()
    side = Vector((-d.y, d.x, 0)).normalized() * 0.26
    turn = Matrix.Rotation(math.atan2(d.y, d.x), 3, "Z")
    for k in range(n):
        t = (k + 0.5) / n
        p = a.lerp(b, t) - Vector((0, 0, sag * math.sin(math.pi * t)))
        box(s, p, (0.1, 0.48, 0.03), PLAIN, tuple(c * rng.uniform(0.85, 1.15) for c in WOOD), turn, 0.008, rng)
    for sd in (-1, 1):
        pts = [a.lerp(b, k / 8) + side * sd + Vector((0, 0, 0.5 - (sag - 0.08) * math.sin(math.pi * k / 8))) for k in range(9)]
        for p, q in zip(pts, pts[1:]):
            tube(s, p, q, 0.018, 0.018, 3, PLAIN, VINE)
        for p in pts[1:-1]:
            disc(s, p + Vector((0, 0, -0.02)), 0.06, 0.035, PLAIN, rng.choice(GREENS), 5)
        for end in (a, b):
            tube(s, end + side * sd, end + side * sd + Vector((0, 0, 0.55)), 0.035, 0.03, 5, PLAIN, ROOT)


bridges = Shape()
for i, j, (du, dv) in ((0, 1, (1, 0)), (4, 5, (1, 0)), (7, 8, (1, 0)), (1, 4, (0, -1)), (3, 6, (0, -1))):
    a = top_point(i, du * (HALF - 0.12), dv * (HALF - 0.12)) + Vector((0, 0, 0.02))
    b = top_point(j, -du * (HALF - 0.12), -dv * (HALF - 0.12)) + Vector((0, 0, 0.02))
    start = len(bridges.faces)
    vine_bridge(bridges, a, b)
    swinging(bridges, start, a, b)
place("vine_bridges", bridges.mesh("vine_bridges"))


# --- Plants: jungle trees, palms, tree ferns, banana clumps and ferns, as painted cards. -----------
def card(s, base, out, size, mat, tint, bend=0.35, width=0.45):
    """One leaf: a card from base outward along `out`, drooping by `bend`, in two segments."""
    out = Vector(out).normalized()
    side = out.cross(Vector((0, 0, 1)))
    if side.length < 0.01:
        side = Vector((1, 0, 0))
    side = side.normalized() * size * width * 0.5
    mid = base + out * size * 0.5
    tip = base + out * size - Vector((0, 0, bend * size))
    mid.z -= bend * size * 0.2
    tone = rng.uniform(0.85, 1.05)
    col = tuple(min(1.0, c * tone) for c in tint)
    s.face([base - side * 0.3, base + side * 0.3, mid + side, mid - side], mat, col, [(0.5 - 0.15, 0), (0.5 + 0.15, 0), (1, 0.5), (0, 0.5)])
    s.face([mid - side, mid + side, tip + side * 0.2, tip - side * 0.2], mat, col, [(0, 0.5), (1, 0.5), (0.6, 1), (0.4, 1)])


def ground_at(x, y):
    i = in_platform(x, y, 0.05)
    if i is not None:
        c, r = pose(i)
        return c.z  # never used for plants on the tops, but keeps vines honest
    return height(x, y)


def jungle_tree(name, x, y, tall, seed, spread=1.0):
    """A tall jungle tree: a pale buttressed trunk, a few limbs and a broad crown of leaf cards."""
    r = random.Random(seed)
    s = Shape()
    base = Vector((x, y, ground_at(x, y) - 0.05))
    top = base + Vector((r.uniform(-0.15, 0.15), r.uniform(-0.15, 0.15), tall * 0.72))
    tube(s, base, top, 0.13, 0.08, 7, BARK, (0.62, 0.56, 0.48))
    for k in range(4):  # buttress roots
        a = k * math.pi / 2 + r.uniform(-0.3, 0.3)
        tube(s, base + Vector((math.cos(a) * 0.38, math.sin(a) * 0.38, -0.05)), base + Vector((0, 0, 0.55)), 0.05, 0.08, 4,
             BARK, (0.58, 0.53, 0.46))
    crown = top + Vector((0, 0, tall * 0.12))
    for k in range(26):
        a = k * 2.39996
        d = math.sqrt((k + 0.5) / 26)
        out = Vector((math.cos(a) * d, math.sin(a) * d, r.uniform(-0.1, 0.5)))
        card(s, crown + Vector((0, 0, r.uniform(-0.25, 0.25))), out, tall * spread * r.uniform(0.28, 0.38), LEAF, r.choice(GREENS),
             bend=0.25, width=0.5)
    for k in range(3):  # hanging vines from the crown
        a = r.uniform(0, 6.28)
        p = crown + Vector((math.cos(a) * tall * 0.25, math.sin(a) * tall * 0.25, -0.1))
        q = Vector((p.x, p.y, base.z + r.uniform(0.6, 1.4)))
        tube(s, p, q, 0.014, 0.012, 3, PLAIN, VINE_DARK)
    return place(name, s.mesh(name))


def palm(name, x, y, tall, seed, lean=None):
    r = random.Random(seed)
    s = Shape()
    p = Vector((x, y, ground_at(x, y) - 0.05))
    lean = lean if lean is not None else r.uniform(0, 6.28)
    lv = Vector((math.cos(lean), math.sin(lean), 0)) * 0.07
    for k in range(6):  # a ringed trunk curving a little
        q = p + Vector((0, 0, tall * 0.85 / 6)) + lv * (k + 1) * 0.5
        tube(s, p, q, 0.075 - 0.006 * k, 0.07 - 0.006 * k, 6, BARK, (0.66 - 0.05 * (k % 2), 0.55, 0.42))
        p = q
    for k in range(9):
        a = 2 * math.pi * k / 9 + r.uniform(-0.15, 0.15)
        card(s, p, (math.cos(a), math.sin(a), r.uniform(0.0, 0.45)), tall * r.uniform(0.42, 0.52), PALM,
             r.choice(GREENS), bend=0.5, width=0.4)
    return place(name, s.mesh(name))


def tree_fern(s, x, y, tall, seed):
    r = random.Random(seed)
    p = Vector((x, y, ground_at(x, y) - 0.05))
    q = p + Vector((r.uniform(-0.1, 0.1), r.uniform(-0.1, 0.1), tall * 0.7))
    tube(s, p, q, 0.07, 0.06, 5, BARK, (0.62, 0.52, 0.42))
    for k in range(8):
        a = 2 * math.pi * k / 8 + r.uniform(-0.2, 0.2)
        card(s, q, (math.cos(a), math.sin(a), 0.5), tall * 0.55, FERN, r.choice(GREENS), bend=0.55, width=0.42)


def clump(s, x, y, size, seed, kind="fern"):
    """Low plants: a rosette of ferns, or a banana clump of giant leaves, with a few red flowers."""
    r = random.Random(seed)
    base = Vector((x, y, ground_at(x, y) - 0.02))
    n = 7 if kind == "fern" else 5
    for k in range(n):
        a = 2 * math.pi * k / n + r.uniform(-0.3, 0.3)
        up = r.uniform(0.3, 0.8) if kind == "fern" else r.uniform(0.9, 1.6)
        card(s, base, (math.cos(a), math.sin(a), up), size * r.uniform(0.8, 1.1), FERN if kind == "fern" else LEAF,
             r.choice(GREENS), bend=0.4 if kind == "fern" else 0.3, width=0.42 if kind == "fern" else 0.55)
    if r.random() < 0.45:
        for k in range(r.randint(1, 3)):
            a = r.uniform(0, 6.28)
            blob(s, base + Vector((math.cos(a) * size * 0.35, math.sin(a) * size * 0.35, size * r.uniform(0.25, 0.5))),
                 0.05, PLAIN, r.choice(FLOWERS), 0.8, seed=seed * 7 + k, rough=0.2)


def free(x, y, pad):
    if abs(x - river_x(y)) < RHALF + pad and y > PY:
        return False
    if math.hypot(x - PX, y - PY) < PR + pad:
        return False
    if math.hypot(x - MX, y - MY) < MBASE + 0.2 + pad:
        return False
    if min(math.hypot(x - ax, y - ay) for ax, ay in SPILL_LINE) < 0.2 + pad:
        return False
    return in_platform(x, y, pad) is None


# Big trees where the lanes cross and at the lanes' ends; their crowns stand well above the tops.
TREES = [(-2.8, 2.8, 3.4), (0.6, 2.8, 3.2), (-2.8, -0.6, 3.3), (0.6, -0.6, 3.6),
         (-2.8, 5.65, 3.0), (0.6, 5.7, 2.9), (-5.75, -0.6, 3.1), (-2.8, -4.7, 3.3), (0.6, -4.75, 3.2)]
for k, (x, y, tall) in enumerate(TREES):
    # at the crossings the crowns stay narrow, so they don't hide the platforms from above
    jungle_tree(f"jungle_tree_{k}", x, y, tall, 800 + k, 0.62 if k < 4 else 1.0)
# Palms by the river and leaning out over the island's edge at the south.
PALMS = [(4.4, 2.8, 2.8, 2.2), (4.3, -0.6, 3.0, 2.6), (-5.8, 2.8, 2.6, 3.4), (-4.6, -5.6, 2.7, 4.5),
         (-1.4, -5.75, 2.5, 4.9), (2.2, -5.7, 2.8, 4.4), (5.85, -1.2, 2.6, 0.2)]
for k, (x, y, tall, lean) in enumerate(PALMS):
    palm(f"palm_{k}", x, y, tall, 900 + k, lean)

# Palms and ferns on the mountain's ledges, each its own object (they fade with it).
for k, z in enumerate([0.8 + 0.62 * j for j in range(15)]):
    a = (0.9 + k * 2.4) % (2 * math.pi)
    if abs(a - math.pi / 2) < 0.6 and z > 1.5:  # keep the fall's face clear
        a += 1.2
    cx, cy = spire_centre(z)
    r = spire_radius(a, z) + 0.05
    s = Shape()
    base = Vector((cx + r * math.cos(a), cy + r * math.sin(a), z))
    # high up the plants stay small and close to the rock: the drone flies past the mountain to and
    # from the lands beside it (tests/test_flight_terrain.gd)
    size = 1.35 - 0.05 * z if z < 2.5 else 0.5
    for j in range(11):
        b = a + (j - 5) * (0.42 if z < 2.5 else 0.25)
        card(s, base, (math.cos(b), math.sin(b), 0.5), size * rng.uniform(0.7, 1.0), (PALM, FERN, LEAF)[j % 3],
             rng.choice(GREENS), bend=0.5, width=0.45)
    for j in range(3):  # vines trailing down from the ledge
        p = base + Vector((math.cos(a + j - 1) * 0.1, math.sin(a + j - 1) * 0.1, 0))
        tube(s, p, p + Vector((0, 0, -rng.uniform(0.6, 1.4))), 0.015, 0.012, 3, PLAIN, VINE_DARK)
    place(f"ledge_plants_{k}", s.mesh(f"ledge_plants_{k}"))

low = Shape()
for _ in range(520):  # ferns and banana clumps along the platform feet, the lanes' edges and the banks
    x, y = rng.uniform(-5.9, 5.9), rng.uniform(-5.0, 5.9)
    if not free(x, y, 0.1):
        continue
    near = in_platform(x, y, 0.55) is not None
    lane_mid = any(abs(x - lx) < 0.18 for lx in LANES_X) or any(abs(y - ly) < 0.18 for ly in LANES_Y)
    if lane_mid or (not near and rng.random() < 0.7):
        continue
    if rng.random() < 0.8:
        clump(low, x, y, rng.uniform(0.35, 0.6), rng.randrange(99999), "fern")
    else:
        clump(low, x, y, rng.uniform(0.6, 0.9), rng.randrange(99999), "banana")
for k in range(60):  # thick along the south lip, leaning out over the drop
    x, y = rng.uniform(-5.9, 3.5), rng.uniform(-6.1, -5.1)
    if not free(x, y, 0.15) or abs(y - SOUTH_LANE) < 0.3:
        continue
    clump(low, x, y, rng.uniform(0.45, 0.85), 3000 + k, rng.choice(("fern", "fern", "banana")))
for k, (x, y) in enumerate(((3.85, -1.3), (5.75, -3.4), (4.05, -2.0), (3.95, -5.6))):  # tree ferns by the pool
    if free(x, y, 0.15):
        tree_fern(low, x, y, rng.uniform(1.2, 1.6), 990 + k)
place("ferns_and_leaves", low.mesh("ferns_and_leaves"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total, "objects", len(scene.collection.objects))

# The island's rock below the south border is the game's own (world.gd: a four-sided cone whose
# face starts 0.21 m past the board and leans in 0.665 m for each metre down). Moss and creepers
# grow down it, ferns jut from it and lianas hang free of it, so the border reads as jungle
# spilling over a cliff.
def face_y(d):
    return -6.21 + 0.665 * d


def moss_reach(x):
    n = 0.5 + 0.5 * math.sin(x * 1.7 + 0.6) * math.cos(x * 0.9)
    return (0.5 + 1.8 * n) * smoothstep(6.05, 5.2, abs(x)) * smoothstep(0.25, 0.7, abs(x - sx))


skin = Shape()
xs = [-6.0 + k * 0.25 for k in range(49)]
ROWS = 6
for x0, x1 in zip(xs, xs[1:]):
    r0, r1 = moss_reach(x0), moss_reach(x1)
    if r0 < 0.05 and r1 < 0.05:
        continue
    for j in range(ROWS):
        corners = []
        for x, r, t in ((x0, r0, j / ROWS), (x1, r1, j / ROWS), (x1, r1, (j + 1) / ROWS), (x0, r0, (j + 1) / ROWS)):
            d = r * t
            corners.append((x, face_y(d) - 0.04, -0.05 - d))
        k = (j + 0.5) / ROWS
        tint = tuple(a * (1 - 0.35 * k) + b * 0.35 * k for a, b in zip(rng.choice(MOSS), (0.05, 0.08, 0.04)))
        skin.face(corners[::-1], PLAIN, tint)  # facing out, away from the land
place("cliff_moss", skin.mesh("cliff_moss"))

hang = Shape()
for k in range(26):  # ferns and big leaves jutting from the rock
    x = rng.uniform(-5.7, 5.7)
    r = moss_reach(x)
    if r < 0.3:
        continue
    d = rng.uniform(0.1, r * 0.9)
    base = Vector((x, face_y(d) - 0.05, -0.05 - d))
    for j in range(5):
        a = -math.pi / 2 + (j - 2) * 0.5 + rng.uniform(-0.15, 0.15)
        card(hang, base, (math.cos(a) * 0.8, math.sin(a), rng.uniform(-0.1, 0.35)), rng.uniform(0.45, 0.8),
             (FERN, LEAF, FERN)[j % 3], rng.choice(GREENS), bend=0.45, width=0.45)
for k in range(30):  # lianas hanging free of the leaning rock
    x = rng.uniform(-5.8, 5.8)
    if abs(x - sx) < 0.4:
        continue
    top = Vector((x, face_y(0) - 0.06, -0.06))
    length = rng.uniform(1.2, 3.2) * (0.4 + 0.6 * smoothstep(6.0, 4.5, abs(x)))
    prev = top
    for j in range(1, 5):
        p = top + Vector((math.sin(j * 1.3 + x) * 0.05, -0.02 * j, -length * j / 4))
        tube(hang, prev, p, 0.014, 0.012, 3, PLAIN, rng.choice((VINE, VINE_DARK)))
        if j > 1:
            disc(hang, p + Vector((0, -0.025, 0.05)), 0.05, 0.03, PLAIN, rng.choice(GREENS), 5)
        prev = p
place("cliff_plants", hang.mesh("cliff_plants"))

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/jungle_falls")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/jungle_falls.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/jungle_falls/jungle_falls.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# Previews: from straight above, the play view's slant from the south, and a painting view from the north.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.8, 0.86, 0.86, 1)
bg.inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1.0, 0.96, 0.88), 0.03
sun.rotation_euler = (math.radians(45), 0, math.radians(150))  # warm, high from the south-east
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
                                      ("painting", (-11, 14, 11), (1.5, -2.5, 4.0), (1600, 912), "PERSP")):
    camera.location, aim.location = loc, target
    cam.type = kind
    cam.ortho_scale, cam.lens = 14, (55 if name == "slant" else 28)
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/jungle_falls_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
