"""Build the pirate cove cross and ring to docs/import-format.md.

    Blender -b -P art/lands/pirate_cove/scripts/pirate_cove_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick
from: sun-bleached planks with pale rope, and dark tarred timber with dark rope. Natural colours
only (approved pictures pc-piece-cross_s103 and pc-piece-ring_s103, 15 Dec). Cross: two long
weathered ship planks laid over each other as an X and lashed where they cross with tarred rope.
Ring: a thick tarred rope coiled flat in two turns, its middle open, in arcs that rise one by one.
Both sit on a raft's deck, so they ride the raft.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, linear, material  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/pirate_cove")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 86, "_b": 128, "_c": 129}[V])

WOOD = material(f"wood{V}", os.path.join(art, f"textures/wood{V}.png"))
ROPE = material(f"cord{V}", os.path.join(art, f"textures/rope{V}.png"))
SEAM = material("seam", os.path.join(art, "textures/wood_c.png"))  # damp dark deck: the game keeps a seam's own material
WHITE = (1, 1, 1)


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def F(s, pts, mat, col, uvs, want):
    """A face turned so its front faces `want` (the culled side stays hidden)."""
    pts = [Vector(p) for p in pts]
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if n.dot(want) < 0:
        pts, uvs = pts[::-1], uvs[::-1]
    s.face(pts, mat, col, uvs)


def plank(s, length, width, thick, z0, angle, segs=8, bow=0.0):
    """A worn plank along `angle` through the origin, its underside at z0, its ends rounded off.
    `bow` lifts the middle (a plank resting across another sags at its ends)."""
    d = Vector((math.cos(angle), math.sin(angle), 0))
    n = Vector((-d.y, d.x, 0))
    rows = []
    for k in range(segs + 1):
        t = k / segs
        u = (t - 0.5) * length
        end = 1 - 0.18 * (abs(t - 0.5) * 2) ** 6  # rounded, worn ends
        w = width / 2 * end * (1 + rng.uniform(-0.04, 0.04))
        lift = bow * (1 - (2 * t - 1) ** 2)
        c = d * u
        z_lo = z0 + lift
        z_hi = z0 + lift + thick * (1 - 0.25 * (abs(t - 0.5) * 2) ** 4)
        rows.append([c - n * w + Vector((0, 0, z_lo)), c - n * w * 0.96 + Vector((0, 0, z_hi)),
                     c + n * w * 0.96 + Vector((0, 0, z_hi)), c + n * w + Vector((0, 0, z_lo)), t])
    L = length / 2.4
    for a, b in zip(rows, rows[1:]):
        ta, tb = a[4], b[4]
        F(s, [a[1], b[1], b[2], a[2]], WOOD, WHITE, [(ta * L, 0.05), (tb * L, 0.05), (tb * L, 0.95), (ta * L, 0.95)], Vector((0, 0, 1)))
        F(s, [a[0], b[0], b[1], a[1]], WOOD, (0.75, 0.75, 0.75), [(ta * L, 0), (tb * L, 0), (tb * L, 0.08), (ta * L, 0.08)], -n)
        F(s, [a[2], b[2], b[3], a[3]], WOOD, (0.75, 0.75, 0.75), [(ta * L, 0.92), (tb * L, 0.92), (tb * L, 1), (ta * L, 1)], n)
    for row, out in ((rows[0], -d), (rows[-1], d)):
        F(s, row[:4], WOOD, (0.6, 0.6, 0.6), [(0, 0), (0, 0.08), (0.05, 0.08), (0.05, 0)], out)


def rope_tube(s, path, r, n=7, mat=None, closed=False, u_scale=1.0):
    """Rope along a path of points, round in section, its lay running along u."""
    mat = mat or ROPE
    pts = [Vector(p) for p in path]
    m = len(pts)
    loops = []
    for k, p in enumerate(pts):
        a = pts[(k + 1) % m] - pts[k - 1] if closed else pts[min(k + 1, m - 1)] - pts[max(k - 1, 0)]
        z = a.normalized()
        x = Vector((0, 0, 1)).cross(z)
        x = x.normalized() if x.length > 1e-6 else z.orthogonal().normalized()
        y = z.cross(x)
        loops.append([p + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * r for i in range(n)])
    length = 0.0
    us = [0.0]
    for p, q in zip(pts, pts[1:]):
        length += (q - p).length
        us.append(length / (8 * r) * u_scale)
    for k in range(m - 1 + (1 if closed else 0)):
        a, b = loops[k], loops[(k + 1) % m]
        ua, ub = us[k], us[k + 1] if k + 1 < len(us) else us[-1] + (pts[0] - pts[-1]).length / (8 * r)
        for i in range(n):
            j = (i + 1) % n
            c = (a[i] + b[j]) / 2
            F(s, [a[i], a[j], b[j], b[i]], mat, WHITE, [(ua, i / n), (ua, (i + 1) / n), (ub, (i + 1) / n), (ub, i / n)],
              c - (pts[k] + pts[(k + 1) % m]) / 2)
    return loops


# Cross: two planks as an X, the lower one first, then the upper one laid over it, then the lashing.
cross = node("cross", None)
PL, PW, PT = 2.3, 0.4, 0.13
A1, A2 = math.radians(45 + rng.uniform(-3, 3)), math.radians(135 + rng.uniform(-3, 3))
s = Shape()
plank(s, PL, PW, PT, 0.0, A1)
node("piece_0", cross, s.mesh("cross0"))
s = Shape()
plank(s, PL, PW, PT, 0.0, A2, bow=PT)  # rests on the lower plank in the middle
node("piece_1", cross, s.mesh("cross1"))
s = Shape()  # the lashing: turns of rope round both planks, diagonal like a square lashing
for k in range(3):
    a = A1 if k % 2 == 0 else A2
    d = Vector((math.cos(a), math.sin(a), 0))
    nrm = Vector((-d.y, d.x, 0))
    off = d * (k // 2 - 0.5) * 0.09
    w = PW * 0.62
    loop = [off + nrm * w * math.cos(t) + Vector((0, 0, PT + 0.02 + (PT + 0.04) * math.sin(t)))
            for t in (2 * math.pi * i / 6 for i in range(6))]
    rope_tube(s, loop, 0.05, 4, closed=True)
node("piece_2", cross, s.mesh("cross_lash"))
seam = Shape()  # the deck darkened and damp under the planks
for a in (A1, A2):
    d = Vector((math.cos(a), math.sin(a), 0))
    n_ = Vector((-d.y, d.x, 0)) * (PW / 2 + 0.06)
    e = d * (PL / 2 + 0.02)
    seam.face([-e - n_ + Vector((0, 0, 0.004)), e - n_ + Vector((0, 0, 0.004)), e + n_ + Vector((0, 0, 0.004)),
               -e + n_ + Vector((0, 0, 0.004))], SEAM, (0.6, 0.6, 0.6), [(0, 0), (1, 0), (1, 0.2), (0, 0.2)])
node("seam", cross, seam.mesh("seam"))

# Ring: the rope coiled flat in two turns, cut into arcs that rise one by one.
ring = node("ring", None)
COUNT = 6
RR = 0.11            # the rope's radius: as thick as an arm, at the land's scale
R_IN, R_OUT = 0.8, 1.0
for k in range(COUNT):
    a0 = 2 * math.pi * k / COUNT + math.pi / 2
    span = 2 * math.pi / COUNT
    s = Shape()
    for turn, rad in enumerate((R_IN, R_OUT)):
        steps = 4
        path = []
        for i in range(steps + 1):
            a = a0 + span * i / steps
            # the coil spirals out a little, so its two turns read as one rope
            rr = rad + (R_OUT - R_IN) * 0.5 * (a - a0) / (2 * math.pi) + rng.uniform(-0.01, 0.01)
            path.append((math.cos(a) * rr, math.sin(a) * rr, RR + (0.015 if turn else 0.0)))
        rope_tube(s, path, RR, 7)
    mesh = s.mesh(f"ring{k}")
    mid = a0 + span / 2
    at = Vector((math.cos(mid), math.sin(mid), 0)) * (R_IN + R_OUT) / 2
    for v in mesh.vertices:  # pivot at the centre of the arc's base
        v.co -= at
    node(f"piece_{k}", ring, mesh, at)
seam = Shape()  # a damp ring on the deck under the coil
n = 24
for i in range(n):
    b0, b1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
    p = lambda b, r: Vector((math.cos(b) * r, math.sin(b) * r, 0.004))
    seam.face([p(b0, R_IN - 0.18), p(b1, R_IN - 0.18), p(b1, R_OUT + 0.18), p(b0, R_OUT + 0.18)], SEAM, (0.6, 0.6, 0.6),
              [(i / n, 0), ((i + 1) / n, 0), ((i + 1) / n, 0.2), (i / n, 0.2)])
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(art, "renders"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/pirate_cove"), exist_ok=True)
blend = os.path.join(art, f"models/pirate_cove_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/pirate_cove/pirate_cove_marks{V}.glb")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_cameras=False, export_lights=False)

# Names are unique across a file, so tag every child with its mark; marks_post_import.gd untags them.
data = open(glb, "rb").read()
size = struct.unpack_from("<I", data, 12)[0]
doc = json.loads(data[20:20 + size])
for mark in (n for n in doc["nodes"] if n["name"] in ("cross", "ring")):
    for i in mark["children"]:
        item = doc["nodes"][i]
        item["name"] = re.sub(r"\.\d{3}$", "", item["name"]) + "__" + mark["name"]
text = json.dumps(doc, separators=(",", ":")).encode()
text += b" " * (-len(text) % 4)
rest = data[20 + size:]
with open(glb, "wb") as f:
    f.write(struct.pack("<4sIII4s", b"glTF", 2, 20 + len(text) + len(rest), len(text), b"JSON") + text + rest)

# A preview of this look: both marks side by side on a deck, from the play view's slant.
if os.environ.get("PREVIEW"):
    cross.location.x -= 1.8
    ring.location.x += 1.8
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.3, 0.6, 0.62, 1)
    scene.world = w
    deck = Shape()
    DECK = material("deck", os.path.join(art, "textures/wood.png"))
    for k in range(12):
        x0 = -3.8 + k * 0.64
        deck.face([(x0, -2, -0.01), (x0 + 0.6, -2, -0.01), (x0 + 0.6, 2, -0.01), (x0, 2, -0.01)], DECK, WHITE,
                  [(0, 0), (0, 0.25), (1.6, 0.25), (1.6, 0)])
    node("deck", None, deck.mesh("deck"))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.4
    sun.rotation_euler = (math.radians(45), 0, math.radians(-140))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 8.0
    cam.rotation_euler = (math.radians(30), 0, 0)
    cam.location = (0, -12 * math.sin(math.radians(30)), 12 * math.cos(math.radians(30)))
    scene.collection.objects.link(cam); scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = 1200, 700
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/pirate_cove_marks{V}.jpg")
    bpy.ops.render.render(write_still=True)
