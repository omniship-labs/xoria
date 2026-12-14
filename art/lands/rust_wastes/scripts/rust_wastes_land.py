"""Build the rust wastes land to docs/import-format.md.

    Blender -b -P art/lands/rust_wastes/scripts/rust_wastes_land.py

Needs the textures from rust_wastes_textures.py. Writes models/rust_wastes.blend,
assets/art/rust_wastes/rust_wastes.glb and previews in renders/.

Red dunes run through the board (decision, 14 Dec): low wind-carved ridges along the lanes and
mounds where they cross, with each field a swept square of red sand edged by pale salvaged stone
and rusty plates. The field middles stay flat at height 0, as docs/import-format.md asks, until
fields can stand at their own heights (#185). West is the board's outer edge: tall dunes roll
out into the haze, and the Old Engine lies half-buried in them, mid-repair, with ladders,
a crane, an open panel and a buggy parked by it. North, to the pine wood, a felled-timber yard
and a rusty saw cart; east, to the village green, a scrap fence that turns into a hedge; south,
to the blossom hills, a leaking pipeline, dark wet earth and the first almond trees in flower.
"""
import math, os, random, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, box, disc, linear, material, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/rust_wastes")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(85)

GROUND = material("ground", os.path.join(tex, "ground.png"))
DUNES = material("dunes", os.path.join(tex, "sand.png"))
WALL = material("wall", os.path.join(tex, "wall.png"))
RUST = material("rust", os.path.join(tex, "rust.png"))
PLAIN = material("plain-vcol")
HEDGE = material("fern-vcol")  # the game sways these in the wind

STONE, STONE_DARK = linear((214, 196, 160)), linear((168, 150, 120))
IRON, IRON_DARK = linear((112, 70, 46)), linear((70, 46, 34))
WOOD, WOOD_PALE = linear((128, 92, 60)), linear((176, 140, 98))
SAND, SAND_DARK = linear((198, 100, 58)), linear((150, 68, 40))
GREENS = [linear((70, 112, 54)), linear((92, 132, 62)), linear((58, 98, 50))]
BLOSSOM = [linear((240, 222, 226)), linear((232, 200, 210)), linear((236, 230, 222))]
FLAG = linear((196, 64, 44))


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


def height(x, y):
    """The dunes. Inside the land: ridges along the lanes, mounds where lanes cross, and the field
    corners rising to meet them, all falling to 0 at the borders with the pine wood (north), the
    village green (east) and the blossom hills (south). West of x = -6: the tall outer dunes."""
    d = min(math.hypot(x - cx, y - cy) for cx, cy in CENTRES)
    rise = smoothstep(FLAT, 2.7, d)
    ridge = 0.0
    for line in (-2.0, 2.0):
        ridge = max(ridge, math.exp(-((x - line) / 0.7) ** 2) * (0.5 + 0.18 * math.sin(y * 1.3 + line)),
                    math.exp(-((y - line) / 0.7) ** 2) * (0.5 + 0.18 * math.sin(x * 1.1 - line)))
    mounds = max(math.exp(-((x - cx) ** 2 + (y - cy) ** 2) / 0.9) for cx in (-2, 2) for cy in (-2, 2))
    ripple = 0.12 * math.sin(0.9 * x + 0.5 * y) + 0.08 * math.sin(1.7 * y - 0.6 * x)
    h = rise * (0.55 * ridge + 0.6 * mounds + 0.25 + ripple)
    edge = smoothstep(0.0, 1.3, 6 - y) * smoothstep(0.0, 1.3, 6 + y) * smoothstep(0.0, 1.3, 6 - x)
    h *= edge
    if x < -5.0:  # the outer dunes past the board's west edge
        out = -5.0 - x
        crest = 1.1 + 0.7 * math.sin(y / 2.1 + out / 2.8) + 0.45 * math.sin(out / 1.6 - y / 4.0)
        # falling to 0 at y = +-6, to meet the pine wood's and the blossom hills' edges, and
        # again at the far west end, to meet the world's ground
        h += smoothstep(0, 3.5, out) * crest * smoothstep(0.0, 2.5, 6 - abs(y)) * smoothstep(0, 5, 21 - out)
    return h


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


# --- Field empties: on the ground at each field's centre. ---------------------
for i, (x, y) in enumerate(CENTRES):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location = (x, y, 0)
    scene.collection.objects.link(e)

# --- Ground: the land's 12 m painted picture over the dunes, and the sand dunes past the edge.
place("ground", ground_mesh("ground", -6, 6, -6, 6, 0.2, GROUND, lambda p: ((p.x + 6) / 12, (p.y + 6) / 12)))
place("dunes_west", ground_mesh("dunes_west", -26, -6, -6, 6, 0.5, DUNES, lambda p: (p.x / 6, p.y / 6)))

nav = Shape()
for line in (-6, -2, 2, 6):
    for k in range(24):
        t0, t1 = -6 + k * 0.5, -6 + (k + 1) * 0.5
        lo, hi = max(-6, line - 0.4), min(6, line + 0.4)
        for quad in (((lo, t0), (hi, t0), (hi, t1), (lo, t1)), ((t0, lo), (t1, lo), (t1, hi), (t0, hi))):
            nav.face([(x, y, height(x, y) + 0.02) for x, y in quad], PLAIN, SAND)
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))


# --- Field walls: pale salvaged stone with rusty plates, following the sand. ---
def wall_run(s, a, b, high=0.34, thick=0.22, step=0.62):
    a, b = Vector(a), Vector(b)
    n = max(1, round((b - a).length / step))
    along = (b - a).normalized()
    side = Vector((-along.y, along.x)) * thick / 2
    for k in range(n):
        p, q = a + (b - a) * k / n, a + (b - a) * (k + 1) / n
        mid = (p + q) / 2
        z0 = min(height(*p), height(*q), height(*mid)) - 0.08
        z1 = z0 + 0.08 + high * rng.uniform(0.85, 1.1)
        u0 = (k * step / 1.8) % 1
        u1 = u0 + step / 1.8
        corners = [p - side, q - side, q + side, p + side]
        lo = [Vector((c.x, c.y, z0)) for c in corners]
        hi = [Vector((c.x, c.y, z1)) for c in corners]
        for i in range(4):
            j = (i + 1) % 4
            s.face([lo[i], lo[j], hi[j], hi[i]], WALL, (1, 1, 1), [(u0, 0), (u1, 0), (u1, 0.5), (u0, 0.5)])
        s.face(hi, WALL, (0.95, 0.92, 0.88), [(u0, 0.62), (u1, 0.62), (u1, 0.7), (u0, 0.7)])  # stone, not the sky above it


walls = Shape()
posts = Shape()
EDGE = 1.86
for cx, cy in CENTRES:
    for (ax, ay), (bx, by) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
        wall_run(walls, (cx + ax * EDGE, cy + ay * EDGE), (cx + bx * EDGE, cy + by * EDGE))
    for dx in (-1, 1):
        for dy in (-1, 1):
            x, y = cx + dx * EDGE, cy + dy * EDGE
            box(posts, (x, y, height(x, y) + 0.2), (0.34, 0.34, 0.56), PLAIN, STONE, jitter=0.03, rng=rng)
            box(posts, (x, y, height(x, y) + 0.5), (0.42, 0.42, 0.08), PLAIN, STONE_DARK, jitter=0.02, rng=rng)
place("field_walls", walls.mesh("field_walls"))
place("wall_posts", posts.mesh("wall_posts"))


def cylinder(s, a, b, r, n, mat, colour=(1, 1, 1), uv_len=1.0, caps=True):
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    rim = lambda c: [c + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * r for i in range(n)]
    low, high = rim(a), rim(b)
    L = (b - a).length / uv_len
    for i in range(n):
        j = (i + 1) % n
        v0, v1 = 0.5 + 0.5 * i / n, 0.5 + 0.5 * (i + 1) / n
        s.face([low[i], low[j], high[j], high[i]], mat, colour, [(0, v0), (0, v1), (L, v1), (L, v0)])
    if caps:
        s.face(low[::-1], mat, tuple(c * 0.7 for c in colour), [(0.6, 0.2)] * n)
        s.face(high, mat, tuple(c * 0.7 for c in colour), [(0.6, 0.2)] * n)


# --- Where the lanes cross: big crossed pipes standing up, like the cross mark, and half-buried gears.
def crossed_pipes(name, x, y, tall, seed):
    """Two rusted pipes stood on end, leaning across each other in an X."""
    r = random.Random(seed)
    s = Shape()
    yaw = r.uniform(0, math.pi)
    along = Vector((math.cos(yaw), math.sin(yaw), 0))
    across = Vector((-along.y, along.x, 0)) * 0.06  # the two pipes pass each other, not through
    z = height(x, y) - 0.2
    rad = 0.075
    for sign in (-1, 1):
        foot = Vector((x, y, z)) + along * sign * tall * 0.38 + across * sign
        head = Vector((x, y, z)) - along * sign * tall * 0.3 + across * sign + Vector((0, 0, tall))
        cylinder(s, foot, head, rad, 9, RUST, uv_len=1.5)
        cylinder(s, head - (head - foot).normalized() * 0.1, head, rad * 1.35, 9, RUST, (0.75, 0.7, 0.66), uv_len=0.3)
    return place(name, s.mesh(name), (0, 0, 0))


def gear(s, x, y, rad, tilt, seed):
    """A big rusted gear half-sunk on edge in the sand."""
    r = random.Random(seed)
    turn = Matrix.Rotation(r.uniform(0, math.pi), 3, "Z") @ Matrix.Rotation(math.radians(tilt), 3, "X")
    base = Vector((x, y, height(x, y) - rad * 0.35))
    teeth, th = 14, 0.14
    pts = []
    for k in range(teeth * 2):
        a = 2 * math.pi * k / (teeth * 2)
        rr = rad if k % 2 == 0 else rad * 0.84
        pts.append(Vector((math.cos(a) * rr, 0, math.sin(a) * rr)))
    hole = [Vector((math.cos(2 * math.pi * k / 10) * rad * 0.35, 0, math.sin(2 * math.pi * k / 10) * rad * 0.35)) for k in range(10)]
    for side in (-th, th):
        off = Vector((0, side, 0))
        for k in range(len(pts)):
            a, b = pts[k], pts[(k + 1) % len(pts)]
            h0, h1 = hole[(k * 10) // len(pts)], hole[((k + 1) * 10 // len(pts)) % 10]
            quad = [a + off, b + off, h1 + off, h0 + off]
            quad = quad if side > 0 else quad[::-1]
            s.face([base + turn @ p for p in quad], PLAIN, IRON if k % 3 else IRON_DARK)
    for k in range(len(pts)):
        a, b = pts[k], pts[(k + 1) % len(pts)]
        s.face([base + turn @ p for p in (a + Vector((0, -th, 0)), b + Vector((0, -th, 0)), b + Vector((0, th, 0)), a + Vector((0, th, 0)))],
               PLAIN, IRON_DARK)


for k, (x, y, tall) in enumerate(((-2, 2, 0.75), (2, 2, 0.6), (2, -2, 0.85))):
    crossed_pipes(f"pipes_{k}", x, y, tall, 40 + k)
scrap = Shape()
gear(scrap, -2.05, -2.0, 0.62, 12, 51)
gear(scrap, -6.0, -2.0, 0.55, 18, 53)
gear(scrap, 6.0 - 0.25, 2.0, 0.45, -8, 54)
place("gears", scrap.mesh("gears"))


# --- The Old Engine, past the west edge: a huge boiler half-sunk in the dunes, mid-repair. ---
def wheel(s, centre, axis, r, w, spokes, colour):
    centre, axis = Vector(centre), Vector(axis).normalized()
    x = axis.orthogonal().normalized()
    y = axis.cross(x)
    n = 16
    for side in (-w / 2, w / 2):  # the rim as a flat ring of quads
        o = centre + axis * side
        for i in range(n):
            a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
            p = lambda a, rr: o + (x * math.cos(a) + y * math.sin(a)) * rr
            quad = [p(a0, r), p(a1, r), p(a1, r * 0.82), p(a0, r * 0.82)]
            s.face(quad if side > 0 else quad[::-1], PLAIN, colour)
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p = lambda a, sd: centre + axis * sd + (x * math.cos(a) + y * math.sin(a)) * r
        s.face([p(a0, -w / 2), p(a1, -w / 2), p(a1, w / 2), p(a0, w / 2)], PLAIN, tuple(c * 0.85 for c in colour))
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        tube(s, centre, centre + (x * math.cos(a) + y * math.sin(a)) * r * 0.84, 0.07 * r, 0.05 * r, 5, PLAIN, colour)
    tube(s, centre - axis * w * 0.7, centre + axis * w * 0.7, 0.16 * r, 0.16 * r, 8, PLAIN, IRON_DARK)


EX, EY = -8.4, 1.6
K = 0.3  # the engine at the scale of the land: shorter than the pine wood's trees (2.2-3.3 m)
EZ = height(EX, EY)
engine = Shape()
yaw = math.radians(-18)
dirn = Vector((math.cos(yaw), math.sin(yaw), 0.08))
front, back = Vector((EX, EY, EZ + 0.9 * K)) + dirn * 2.5 * K, Vector((EX, EY, EZ + 0.9 * K)) - dirn * 2.5 * K
cylinder(engine, back, front, 1.45 * K, 16, RUST, uv_len=2.5)
for t in (0.18, 0.5, 0.82):  # riveted bands round the boiler
    c = back + (front - back) * t
    cylinder(engine, c - dirn * 0.12 * K, c + dirn * 0.12 * K, 1.53 * K, 16, RUST, (0.75, 0.7, 0.68), uv_len=0.5)
cylinder(engine, front, front + dirn * 0.4 * K, 1.1 * K, 14, RUST, (0.8, 0.8, 0.8))  # the smokebox door
side = Vector((-dirn.y, dirn.x, 0)).normalized()
for t, rr in ((0.25, 1.55), (0.72, 1.4)):
    c = back + (front - back) * t + side * 1.6 * K - Vector((0, 0, 0.4 * K))
    wheel(engine, c, side, rr * 0.85 * K, 0.3 * K, 8, IRON)
place("old_engine", engine.mesh("old_engine"))

chimney = Shape()
foot = back + (front - back) * 0.7 + Vector((0, 0, 1.6 * K))
top = foot + Vector((0.25, 0.15, 3.6)) * K
cylinder(chimney, foot, top, 0.36 * K, 10, RUST, (0.62, 0.55, 0.5), uv_len=2)
cylinder(chimney, top, top + Vector((0.02, 0.01, 0.35)) * K, 0.5 * K, 10, RUST, (0.6, 0.55, 0.5))
place("engine_chimney", chimney.mesh("engine_chimney"))
print("CHIMNEY_TOP_GODOT", (round(top.x, 2), round(top.z + 0.4 * K, 2), round(-top.y, 2)))

crane = Shape()  # on the boiler's back, lifting a wheel off for mending
mast = back + (front - back) * 0.35 + Vector((0, 0, 1.7 * K))
tip = mast + Vector((0, 0, 3.0 * K))
jib = tip + (side * 2.6 + Vector((0, 0, -0.4))) * K
for a, b in ((mast, tip), (tip, jib)):
    tube(crane, a, b, 0.09 * K, 0.07 * K, 6, PLAIN, IRON_DARK)
hook = jib - Vector((0, 0, 1.7 * K))
tube(crane, jib, hook, 0.015, 0.015, 4, PLAIN, WOOD_PALE)
wheel(crane, hook - Vector((0, 0, 0.9 * K)), side, 0.9 * K, 0.22 * K, 6, IRON)
place("engine_crane", crane.mesh("engine_crane"))

repair = Shape()  # ladders against the boiler, an open panel, toolboxes and scrap
for t in (0.45, 0.85):
    base = back + (front - back) * t - side * 2.1 * K
    base.z = height(base.x, base.y)
    top_ = back + (front - back) * t - side * 1.0 * K + Vector((0, 0, 1.3 * K))
    for off in (-0.22, 0.22):
        tube(repair, base + dirn * off * K, top_ + dirn * off * K, 0.04, 0.04, 4, PLAIN, WOOD)
    for k in range(1, 5):
        p = base + (top_ - base) * k / 5
        tube(repair, p - dirn * 0.22 * K, p + dirn * 0.22 * K, 0.03, 0.03, 4, PLAIN, WOOD_PALE)
panel = back + (front - back) * 0.6 - side * 1.56 * K
box(repair, panel - Vector((0, 0, 0.3 * K)), (1.1 * K, 0.06, 0.9 * K), PLAIN, IRON, turn=Matrix.Rotation(yaw + 0.5, 3, "Z"))
for k in range(5):
    p = Vector((EX + rng.uniform(-1.0, 1.0), EY - 0.9 + rng.uniform(-0.3, 0.25), 0))
    p.z = height(p.x, p.y) + 0.12
    box(repair, p, (rng.uniform(0.14, 0.22), rng.uniform(0.1, 0.16), 0.12), PLAIN, rng.choice((FLAG, IRON, WOOD)),
        turn=Matrix.Rotation(rng.uniform(0, 3), 3, "Z"))
place("engine_repairs", repair.mesh("engine_repairs"))

# A patched-up buggy with a tall flag, parked on the dunes south of the engine.
buggy = Shape()
bx, by = -7.6, -3.0
bz = height(bx, by)
turn = Matrix.Rotation(math.radians(35), 3, "Z")
BK = 0.5  # the buggy at the scale of the land
at = lambda v: Vector((bx, by, bz)) + turn @ (Vector(v) * BK)
box(buggy, at((0, 0, 0.65)), (1.6 * BK, 0.9 * BK, 0.35 * BK), PLAIN, IRON, turn=turn)
box(buggy, at((-0.3, 0, 0.95)), (0.5 * BK, 0.6 * BK, 0.3 * BK), PLAIN, WOOD, turn=turn)
for wx in (-0.6, 0.6):
    for wy in (-0.55, 0.55):
        wheel(buggy, at((wx, wy, 0.38)), turn @ Vector((0, 1, 0)), 0.38 * BK, 0.2 * BK, 5, IRON_DARK)
pole_top = at((-0.7, -0.3, 3.0))
tube(buggy, at((-0.7, -0.3, 0.8)), pole_top, 0.03, 0.025, 4, PLAIN, WOOD_PALE)
for face in ([pole_top, pole_top + Vector((0.7, 0.15, -0.15)) * BK, pole_top + Vector((0, 0, -0.45)) * BK],):
    buggy.face(face, PLAIN, FLAG)
    buggy.face(face[::-1], PLAIN, FLAG)
place("buggy", buggy.mesh("buggy"))

# --- North: the felled-timber yard where the pine wood meets the wastes. --------
yard = Shape()
for k in range(7):  # stumps
    x, y = rng.uniform(-5.6, 5.6), rng.uniform(5.3, 6.9)
    if abs(x) < 1.0:
        continue
    tube(yard, (x, y, -0.05), (x, y, rng.uniform(0.2, 0.38)), 0.24, 0.22, 7, PLAIN, WOOD)
for row in range(3):  # a stack of logs
    for k in range(4 - row):
        y = 6.35 + (k - (3 - row) / 2) * 0.36
        z = 0.18 + row * 0.31
        tube(yard, (-3.9, y, z), (-2.3, y, z), 0.17, 0.17, 7, PLAIN, WOOD if (k + row) % 2 else WOOD_PALE)
# the old rusty saw cart
cx_, cy_ = 2.9, 6.3
box(yard, (cx_, cy_, 0.55), (1.5, 0.8, 0.12), PLAIN, WOOD)
for sx in (-0.45, 0.45):
    wheel(yard, (cx_ + sx, cy_ - 0.48, 0.36), (0, 1, 0), 0.34, 0.1, 6, IRON_DARK)
wheel(yard, (cx_, cy_ + 0.05, 1.1), (0, 1, 0), 0.5, 0.03, 0, IRON)  # the big round saw blade
place("timber_yard", yard.mesh("timber_yard"))

# --- East: the scrap fence that slowly turns into a green hedge. --------------
fence = Shape()
hedge = Shape()
n = 22
for k in range(n):
    y = 5.6 - 11.2 * k / (n - 1)
    t = k / (n - 1)  # north: all scrap; south: all hedge
    x = 5.85
    if rng.random() > t:
        box(fence, (x, y, 0.38), (0.08, 0.5, 0.8 + rng.uniform(-0.15, 0.15)), PLAIN, rng.choice((IRON, IRON_DARK, STONE_DARK)),
            turn=Matrix.Rotation(rng.uniform(-0.12, 0.12), 3, "Y"), jitter=0.02, rng=rng)
    if rng.random() < t + 0.1:
        blob(hedge, (x + rng.uniform(-0.1, 0.1), y, 0.0), rng.uniform(0.32, 0.45), HEDGE, rng.choice(GREENS), 1.1, seed=300 + k, rough=0.3)
for k in range(6):
    tube(fence, (5.85, 5.6 - 2.2 * k, 0), (5.85, 5.6 - 2.2 * k, 1.0), 0.05, 0.05, 5, PLAIN, WOOD)
blob(fence, (5.85, 0.2, 0.82), 0.07, PLAIN, linear((236, 130, 160)), 0.8, seed=9)  # a flower tied to the last scrap
place("scrap_fence", fence.mesh("scrap_fence"))
place("hedge", hedge.mesh("hedge"))

# --- South: the leaking pipeline, dark wet earth, and the first almond trees. ----
pipeline = Shape()
y = -5.72
for k in range(6):
    x0, x1 = -5.8 + k * 1.95, -5.8 + (k + 1) * 1.95
    cylinder(pipeline, (x0, y, 0.42), (min(5.8, x1), y, 0.42), 0.17, 8, RUST, uv_len=1.5, caps=False)
    box(pipeline, (x0, y, 0.2), (0.12, 0.3, 0.42), PLAIN, WOOD)
    box(pipeline, (x0, y, 0.42), (0.1, 0.42, 0.42), PLAIN, IRON_DARK)
for x in (-2.7, 1.2, 4.1):  # leaks: dark wet sand under the drips
    disc(pipeline, (x, y - 0.1, 0.02), 0.6, 0.35, PLAIN, linear((92, 50, 34)), 12, 0.2, seed=int(x * 10) + 100)
place("pipeline", pipeline.mesh("pipeline"))


def almond(name, x, y, tall, seed):
    r = random.Random(seed)
    s = Shape()
    trunk = [Vector((x, y, 0)), Vector((x + r.uniform(-0.2, 0.2), y, tall * 0.45)), Vector((x + r.uniform(-0.3, 0.3), y + 0.1, tall * 0.75))]
    for a, b in zip(trunk, trunk[1:]):
        tube(s, a, b, 0.1, 0.07, 6, PLAIN, linear((90, 64, 50)))
    for k in range(11):
        c = trunk[-1] + Vector((r.uniform(-0.6, 0.6), r.uniform(-0.45, 0.45), r.uniform(-0.15, 0.45)))
        blob(s, c, r.uniform(0.14, 0.22), HEDGE, r.choice(BLOSSOM), 0.8, seed=seed * 10 + k, rough=0.3)
    return place(name, s.mesh(name))


for k, (x, y, tall) in enumerate(((-4.6, -6.7, 2.1), (-0.6, -6.9, 1.7), (3.6, -6.6, 2.3))):
    almond(f"almond_{k}", x, y, tall, 90 + k)

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH" and not o.name.endswith("-navmesh"):
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS land", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/rust_wastes")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/rust_wastes.blend"), compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/rust_wastes/rust_wastes.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# Previews: the play view's slant, the view from straight above, and a low painting view.
nav_object.hide_render = True
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.86, 0.56, 0.36, 1)
bg.inputs["Strength"].default_value = 0.8
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.4, (1.0, 0.88, 0.72), 0.02
sun.rotation_euler = (math.radians(58), 0, math.radians(-72))  # low warm sun from the west
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, dist in (("top", 0, (1100, 1100), 0, 30), ("slant", 30, (1200, 1200), 1.6, 36),
                                     ("painting", 70, (1600, 912), 2.0, 24)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    camera.location = (0, (1.6 if name == "slant" else 0) - dist * math.sin(t), look + dist * math.cos(t))
    cam.type = "ORTHO" if name == "top" else "PERSP"
    cam.ortho_scale, cam.lens = 15.5, 62 if name == "slant" else 36
    if name == "top":
        camera.location = (0, 0, 30)
    if name == "painting":
        camera.location.x -= 2.5
        camera.rotation_euler = (t, 0, math.radians(-10))
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/rust_wastes_3d_{name}.jpg")
    bpy.ops.render.render(write_still=True)
