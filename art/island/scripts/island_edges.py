"""Build the island under the board (issue #197; decision, 16 Dec: concept C, edge-lands_s103).

    Blender -b -P art/island/scripts/island_edges.py

Reads every land's .glb from assets/art, so run it after a land changes its outer ground. Writes
models/island.blend, assets/art/island/island.glb and previews in renders/.

Each land carries its own edge down the island's side, and they all join below into one great
tapering rock that ends in a point under the cloud sea (sea_level -22 in sky_clouds.gdshader):

- pine wood: grey granite under a band of dark earth, pine roots hanging out of it;
- snowy ridge: blue ice under a snow cornice, icicles hanging from it;
- cliff falls: dark slate in jutting layers;
- rust wastes: red sandstone in bands of rust, ochre and cream;
- pirate cove: pale sea-worn limestone under the sea's edge (the sea pours over it, in the cove's
  own art);
- blossom hills: mossy dry stone with pink blossom trailing down;
- jungle falls and standing stones: they have their own cliffs (moss and lianas, standing-stone
  columns), so only the shared rock runs under them.

The island's outline is not the board's square: most lands' ground reaches past the board (the
snowy ridge's north rim, the wastes' desert, the blossom hills). So the script finds the outline
by casting rays down onto the lands from the centre outwards, and every edge band starts just under
its land's ground there. The island's origin is the board's centre at height 0, axes as in
docs/import-format.md (Blender +Y is north).
"""
import math, os, random, sys
from pathlib import Path
import bpy
from mathutils import Vector

here = Path(__file__).resolve()
art = str(here.parents[1])
repo = str(here.parents[3])
sys.path.insert(0, str(here.parents[2] / "lands/snowy_ridge/scripts"))
from kit import Shape, linear, material, tube  # noqa: E402

LANDS = ["pine_wood", "snowy_ridge", "cliff_falls", "rust_wastes", "village_green", "pirate_cove",
         "blossom_hills", "jungle_falls", "standing_stones"]
HALF = 18.0
# How far the outline may reach from the centre (the cove's sea pours off at 30 m east).
REACH_X, REACH_Y = 31.0, 27.0
RAYS = 720
TIP = -28.0  # the point of the rock, lost in the cloud sea

# Each land's edge: depth of its band (m), base colours from the top down, and its details.
STYLE = {
    "pine_wood": dict(tex="pine", depth=5.0, bands=[(62, 48, 36), (112, 110, 104), (96, 95, 92), (120, 117, 110)], lip=(78, 104, 52),
                      extra="roots"),
    "snowy_ridge": dict(tex="snow", depth=4.2, bands=[(236, 242, 248), (176, 214, 236), (142, 190, 222), (120, 168, 206)],
                        lip=(240, 244, 250), extra="icicles"),
    "cliff_falls": dict(tex="slate", depth=7.0, bands=[(84, 90, 100), (64, 70, 82), (92, 98, 108), (70, 76, 88)], lip=(96, 128, 70),
                        extra="ledges"),
    "rust_wastes": dict(tex="sandstone", depth=6.0, bands=[(214, 150, 96), (184, 96, 60), (230, 186, 130), (160, 74, 48), (200, 120, 72)],
                        lip=(222, 168, 110), extra="strata"),
    "pirate_cove": dict(tex="limestone", depth=5.0, bands=[(226, 214, 186), (198, 192, 176), (170, 170, 162), (120, 128, 128)],
                        lip=(232, 214, 168), extra="wet"),
    "blossom_hills": dict(tex="blossom", depth=4.5, bands=[(86, 120, 64), (128, 124, 112), (110, 108, 100), (132, 128, 118)],
                          lip=(104, 150, 76), extra="blossom"),
    "village_green": dict(tex="underside", depth=4.5, bands=[(96, 80, 60), (128, 122, 110)], lip=(110, 156, 72), extra=None),
}
OWN_EDGE = {"jungle_falls", "standing_stones"}
CORE = [(150, 128, 106), (124, 104, 88), (138, 120, 104), (110, 94, 82), (128, 112, 98)]

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
scene = bpy.context.scene


# --- The lands, only to find where their ground ends. ------------------------------------------
lands = []
for i, key in enumerate(LANDS):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(repo, f"assets/art/{key}/{key}.glb"))
    root = Vector(((i % 3 - 1) * 12.0, -(i // 3 - 1) * 12.0, 0))
    for o in set(bpy.data.objects) - before:
        if o.parent is None:
            o.location += root
        lands.append(o)
bpy.context.view_layer.update()
depsgraph = bpy.context.evaluated_depsgraph_get()


# The lands' ground, sea and water: the rays look through trees, peaks, cliffs and houses to these.
GROUND = {"ground", "beyond_ground", "beyond_east", "north_snow", "drifts", "dunes_west", "hills_south", "hills_west",
          "ocean", "sandbar", "surf", "surf_sandbar", "water", "east_edge", "south_edge", "cliff_lip", "banks", "paths"}


def ground(x, y):
    """Height of the lands' ground at (x, y), or None where there is none."""
    origin = Vector((x, y, 60))
    for _ in range(24):
        hit, at, _n, _i, ob, _m = scene.ray_cast(depsgraph, origin, Vector((0, 0, -1)))
        if not hit or at.z < -1.5:
            return None
        if ob.name.split(".")[0] in GROUND:
            return at.z, ob
        origin = at - Vector((0, 0, 0.01))
    return None


def land_of(x, y):
    col = min(2, max(0, int((x + HALF) // 12)))
    row = min(2, max(0, int((HALF - y) // 12)))
    return LANDS[row * 3 + col]


outline = []  # (point, top height, land) for each ray
for k in range(RAYS):
    a = 2 * math.pi * k / RAYS
    d = Vector((math.cos(a), math.sin(a), 0))
    limit = min(REACH_X / max(abs(d.x), 1e-6), REACH_Y / max(abs(d.y), 1e-6))
    # From just inside the board's edge outwards: inside a land the ground may have gaps (the cliff
    # falls' stacks stand in holes in theirs).
    edge = (HALF - 0.5) / max(abs(d.x), abs(d.y))
    r, last, miss = edge, None, 0.0
    while r < limit:
        g = ground(d.x * r, d.y * r)
        if g:
            last, miss = (r, g[0]), 0.0
        else:
            miss += 0.1
            if miss > 0.6:
                break
        r += 0.1
    r, top = last if last else (edge + 0.5, 0.0)
    p = d * r
    outline.append((p, min(top, 5.0), land_of(p.x, p.y)))

# Smooth the outline a little, so one stray prop doesn't make a spike.
pts = [o[0] for o in outline]
smooth = []
for k in range(RAYS):
    rs = [pts[(k + j) % RAYS].length for j in range(-3, 4)]
    rs.sort()
    r = rs[3]  # median
    smooth.append(pts[k].normalized() * r)
tops = []
for k in range(RAYS):
    near = [outline[(k + j) % RAYS][1] for j in range(-1, 2)]
    tops.append(min(near))
for o in lands:
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)  # the lands' meshes and pictures


# --- Noise. --------------------------------------------------------------------------------------
rng = random.Random(197)
_grad = {}


def _g(i):
    if i not in _grad:
        _grad[i] = random.Random(i * 7919 + 13).uniform(-1, 1)
    return _grad[i]


def noise(t, scale, seed=0):
    """Smooth 1D value noise in -1..1."""
    u = t / scale + seed * 101.7
    i = math.floor(u)
    f = u - i
    f = f * f * (3 - 2 * f)
    return _g(i) * (1 - f) + _g(i + 1) * f


def tint(rgb, k):
    return tuple(min(1.0, c * k) for c in linear(rgb))


# One painted strip of cliff per land (island_textures.py), seen straight on from its rim at the top
# to the foot of its edge; it spans ASPECT times its height along the edge and repeats round it.
TEX = {n: material(f"edge_{n}", os.path.join(art, f"textures/edge_{n}.png"))
       for n in ("pine", "snow", "slate", "sandstone", "limestone", "blossom", "underside")}
ASPECT = 1024 / 384
CORE_TALL = 6.0  # metres of the shared rock one picture covers
rock_mat = TEX["underside"]
s = Shape()

# Distance along the outline, for noise that follows the edge.
along = [0.0]
for k in range(1, RAYS + 1):
    along.append(along[-1] + (smooth[k % RAYS] - smooth[k - 1]).length)


# --- The shared rock: rings from just under the edges down to the point. ------------------------
STEP = 4  # every 4th ray: the rock is coarse and faceted
cols = list(range(0, RAYS, STEP))
rings = [(-0.6, 0.0), (-3.0, 0.15), (-6.5, 0.45), (-10.0, 0.9), (-13.5, 1.8), (-17.0, 3.4), (-20.5, 5.6),
         (-24.0, 8.2), (TIP + 1.2, 10.5)]
# The point is not the centre: it leans a little south-west, like a hanging crag.
tip = Vector((-2.5, -3.0, TIP))
round_r = sum(p.length for p in smooth) / RAYS * 0.72
grid = []
for ri, (z, pull) in enumerate(rings):
    row = []
    share = ri / (len(rings) - 1)
    for c in cols:
        p = smooth[c]
        d = p.normalized()
        # The upper rings keep the edge's outline; lower down they round off and shrink.
        r = p.length * (1 - share * 0.35) + (round_r * (1 - share) - p.length * (1 - share)) * share * 0.6
        r = max(0.6, r * (1 - share ** 1.4 * 0.92) - pull * 0.35)
        r += noise(along[c], 3.0, ri) * (0.5 + share * 1.6) - 0.35
        centre = tip.xy * share ** 2
        q = Vector((centre.x + d.x * r, centre.y + d.y * r, z + noise(along[c], 5.0, ri + 40) * (0.4 + share * 1.8)))
        row.append(q)
    grid.append(row)
n = len(cols)
for ri in range(len(grid) - 1):
    for ci in range(n):
        a, b = grid[ri][ci], grid[ri][(ci + 1) % n]
        c, d = grid[ri + 1][(ci + 1) % n], grid[ri + 1][ci]
        ua = along[cols[ci]] / (CORE_TALL * ASPECT)
        ub = along[cols[ci] + STEP] / (CORE_TALL * ASPECT)
        uv = lambda u, q: (u, 1 + q.z / CORE_TALL)
        s.face([a, d, c, b], rock_mat, (1, 1, 1), [uv(ua, a), uv(ua, d), uv(ub, c), uv(ub, b)])
last = grid[-1]
for ci in range(n):
    u0, u1 = along[cols[ci]] / (CORE_TALL * ASPECT), along[cols[ci] + STEP] / (CORE_TALL * ASPECT)
    s.face([last[ci], tip, last[(ci + 1) % n]], rock_mat, (1, 1, 1),
           [(u0, 1 + last[ci].z / CORE_TALL), ((u0 + u1) / 2, 1 + TIP / CORE_TALL), (u1, 1 + last[ci].z / CORE_TALL)])
# A lid just under the edges, so nothing shows through from above where an edge band is missing.
lid = Vector((0, 0, -0.62))
for ci in range(n):
    s.face([grid[0][(ci + 1) % n], lid, grid[0][ci]], rock_mat, (1, 1, 1), [(0.5, 0.5)] * 3)

# A few hanging spires round the point.
for k in range(9):
    a = rng.uniform(0, 2 * math.pi)
    r = rng.uniform(4.0, 11.0)
    top_z = rng.uniform(-16.0, -11.0)
    base = Vector((math.cos(a) * r, math.sin(a) * r, top_z))
    length = rng.uniform(4.0, 9.0)
    tube(s, base, base + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), -length)), rng.uniform(1.0, 2.0), 0.05, 5,
         rock_mat, tint(CORE[k % len(CORE)], 0.85))


# --- Each land's edge band: courses of rock blocks hanging under its rim. ----------------------
details = Shape()
detail_mat = material("edge_details-vcol")
SUN = Vector((-0.4, -0.7, 0.6)).normalized()


def shade(colour, normal, k=1.0):
    return tint(colour, (1.12 + 0.25 * max(0.0, normal.dot(SUN))) * k)


def course_box(k0, k1, z_top, z_bot, out_top, out_bot, colour, inset=0.4, z_top1=None, mat=None, rim=0.0, tall=5.0):
    """One block of one course: from just inside the outline out to its own face, between rays k0
    and k1. The face leans from out_top at its top to out_bot at its foot."""
    p0, p1 = smooth[k0 % RAYS], smooth[k1 % RAYS]
    d0, d1 = p0.normalized(), p1.normalized()
    def at(p, d, out, z):
        return Vector((p.x + d.x * out, p.y + d.y * out, z))
    z_top1 = z_top if z_top1 is None else z_top1
    ft0, ft1 = at(p0, d0, out_top, z_top), at(p1, d1, out_top, z_top1)
    fb0, fb1 = at(p0, d0, out_bot, z_bot), at(p1, d1, out_bot, z_bot)
    bt0, bt1 = at(p0, d0, -inset, z_top), at(p1, d1, -inset, z_top1)
    bb0, bb1 = at(p0, d0, -inset, z_bot), at(p1, d1, -inset, z_bot)
    # The land's strip: u along the edge, v from its rim (1) down `tall` metres (0).
    wide = tall * ASPECT
    u0, u1 = along[k0] / wide, along[k1] / wide
    v = lambda q: max(0.01, min(0.95, 0.95 - (rim - q.z) / tall))
    side = 0.3 / wide
    s.face([ft0, fb0, fb1, ft1], mat, (1, 1, 1), [(u0, v(ft0)), (u0, v(fb0)), (u1, v(fb1)), (u1, v(ft1))])
    s.face([bb0, bb1, fb1, fb0], mat, (1, 1, 1), [(u0, v(fb0)), (u1, v(fb0)), (u1, v(fb1) + 0.03), (u0, v(fb0) + 0.03)])
    s.face([bt0, ft0, ft1, bt1], mat, (1, 1, 1), [(u0, 0.95), (u0, 0.93), (u1, 0.93), (u1, 0.95)])
    s.face([bt0, bb0, fb0, ft0], mat, (1, 1, 1), [(u0 - side, v(bt0)), (u0 - side, v(bb0)), (u0, v(fb0)), (u0, v(ft0))])
    s.face([bt1, ft1, fb1, bb1], mat, (1, 1, 1), [(u1 + side, v(bt1)), (u1, v(ft1)), (u1, v(fb1)), (u1 + side, v(bb1))])
    return fb0.lerp(fb1, 0.5), d0.lerp(d1, 0.5).normalized()


def strata(st, z, t):
    """A land's colour at depth z: level bands that run along the edge, so layers line up."""
    bands = st["bands"]
    i = int((-z) / 0.9 + 0.6 * noise(t, 6.0, 21) + 0.5)
    return bands[min(len(bands) - 1, i) if st["extra"] != "strata" else i % len(bands)]


k = 0
while k < RAYS:
    key = outline[k][2]
    if key in OWN_EDGE:
        k += 1
        continue
    st = STYLE[key]
    width = 4 if key != "snowy_ridge" else 6
    k1 = min(k + width, RAYS)
    t = along[k]
    top = min(tops[k % RAYS], tops[k1 % RAYS])
    depth = st["depth"] * (0.7 + 0.45 * (noise(t, 3.0, 11) * 0.5 + 0.5)) * rng.uniform(0.85, 1.15)
    reach = 0.25 + 0.2 * noise(t, 2.5, 7) + rng.uniform(0.0, 0.2)  # the rim's overhang here
    if key == "pirate_cove":  # tucked in under the sea's edge, so its falls hang clear
        reach = -0.35 + rng.uniform(-0.1, 0.1)
    z = top - 0.03
    course = 0
    while z > top - depth:
        thin = key == "cliff_falls"
        h = rng.uniform(0.35, 0.7) if thin else rng.uniform(0.6, 1.5)
        if key == "pine_wood" and course == 0:
            h = rng.uniform(0.6, 0.9)
        z_bot = max(z - h, top - depth)
        share = (top - z) / depth
        out_top = reach * (1 - share * 1.1) + (0.3 if thin and course % 2 else 0.0) + rng.uniform(-0.12, 0.12)
        out_bot = out_top - rng.uniform(0.05, 0.3)
        colour = st["lip"] if course == 0 and key in ("blossom_hills",) else strata(st, (z + z_bot) / 2 - top, t)
        if course == 0:  # the top course follows the land's ground along the rim
            foot, out = course_box(k, k1, tops[k % RAYS] - 0.03, z_bot, out_top, out_bot, colour,
                                   z_top1=tops[k1 % RAYS] - 0.03, mat=TEX[st["tex"]], rim=top, tall=st["depth"])
        else:
            foot, out = course_box(k, k1, z, z_bot, out_top, out_bot, colour, mat=TEX[st["tex"]], rim=top,
                                   tall=st["depth"])
        extra = st["extra"]
        if extra == "icicles" and rng.random() < 0.6:
            for j in range(rng.randint(1, 3)):
                f = foot + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0)) - out * 0.05
                tube(details, f, f + Vector((0, 0, -rng.uniform(0.4, 1.4))), rng.uniform(0.08, 0.18), 0.0, 5, detail_mat,
                     tint((214, 236, 248), 1.0))
        z = z_bot
        course += 1
    # Details hanging over the rim.
    p = smooth[k % RAYS]
    out = p.normalized()
    rim = Vector((p.x + out.x * reach, p.y + out.y * reach, top - 0.1))
    extra = st["extra"]
    if extra == "roots" and rng.random() < 0.5:
        bend = rim + out * 0.25 + Vector((0, 0, -0.5))
        tube(details, rim, bend, 0.09, 0.06, 4, detail_mat, tint((74, 54, 40), 1.0))
        tube(details, bend, bend + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), -rng.uniform(1.0, 3.0))), 0.06,
             0.01, 4, detail_mat, tint((74, 54, 40), 1.0))
    elif extra == "blossom" and rng.random() < 0.6:
        tip_pt = rim + out * 0.15 + Vector((0, 0, -rng.uniform(0.8, 2.6)))
        tube(details, rim, tip_pt, 0.14, 0.05, 4, detail_mat, tint((92, 132, 66), 1.0))
        for j in range(4):
            f = rim.lerp(tip_pt, rng.uniform(0.2, 1.0)) + out * 0.1
            tube(details, f, f + Vector((0, 0, -0.2)), 0.15, 0.06, 5, detail_mat,
                 tint(rng.choice([(240, 170, 196), (250, 206, 220), (226, 140, 176)]), 1.0))
    elif extra == "wet" and rng.random() < 0.5:
        f = rim + out * 0.05 + Vector((0, 0, -rng.uniform(0.2, 1.0)))
        tube(details, f, f + Vector((0, 0, -rng.uniform(0.3, 1.0))), 0.12, 0.03, 4, detail_mat, tint((52, 84, 66), 1.0))
    elif extra == "ledges" and rng.random() < 0.35:  # moss tufts on the slate
        f = rim + Vector((0, 0, -rng.uniform(0.5, 3.0)))
        tube(details, f, f + out * 0.2 + Vector((0, 0, 0.25)), 0.22, 0.08, 5, detail_mat, tint((104, 132, 72), 1.0))
    k = k1

# Snow cornice over the ridge and moss over the blossom hills' rim: lumps along the lip.
for k in range(0, RAYS, 3):
    key = outline[k][2]
    if key not in ("snowy_ridge", "blossom_hills", "pine_wood"):
        continue
    out = smooth[k].normalized()
    p = smooth[k] + out * 0.3
    colour = {"snowy_ridge": (244, 248, 252), "blossom_hills": (98, 142, 70), "pine_wood": (72, 102, 50)}[key]
    tube(details, Vector((p.x, p.y, tops[k] - 0.05)), Vector((p.x + out.x * 0.15, p.y + out.y * 0.15, tops[k] - 0.5)),
         0.35, 0.15, 5, detail_mat, tint(colour, rng.uniform(0.92, 1.04)))


def place(name, shape):
    me = shape.mesh(name)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


place("island", s)
place("edge_details", details)

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
print("TRIS island", total)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/island")):
    os.makedirs(d, exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "models/island.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(repo, "assets/art/island/island.glb"), export_format="GLB",
                          export_yup=True, export_apply=True, export_animations=False, export_cameras=False,
                          export_lights=False, export_extras=True)

# A preview from the front, a little above, as the title view sees the island.
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.75, 0.84, 0.92, 1)
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(200))
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
cam.lens = 28
aim = bpy.data.objects.new("aim", None)
scene.collection.objects.link(aim)
track = camera.constraints.new("TRACK_TO")
track.target, track.track_axis, track.up_axis = aim, "TRACK_NEGATIVE_Z", "UP_Y"
scene.render.resolution_x, scene.render.resolution_y = 1344, 768
for name, loc in (("front", (8, -70, 8)), ("corner", (-55, -55, 14))):
    camera.location, aim.location = loc, (0, 0, -9)
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/island_{name}.jpg")
    bpy.ops.render.render(write_still=True)
