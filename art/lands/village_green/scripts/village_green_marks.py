"""Build the village green cross and ring to docs/import-format.md.

    Blender -b -P art/lands/village_green/scripts/village_green_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks (paler old straw, greener reeds), with the
same node names, for the game to pick from. Natural colours only. Both lie flat on the ground,
as in the approved pictures vg-piece-cross and vg-piece-ring (decision, 15 Dec).
Cross: two long fat bundles of hay and reeds tied with twine, one laid over the other.
Ring: one thick reed bundle bent into a circle and tied, like a wreath with an open middle,
in arcs that rise one by one.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, disc, linear, material  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/village_green")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 27, "_b": 131, "_c": 132}[V])

HAY = material(f"hay{V}", os.path.join(art, f"textures/hay{V}.png"))
TWINE = material("twine-vcol")
SEAM = material("seam", os.path.join(art, f"textures/hay{V}.png"))  # loose straw round the mark
STRAW = [linear((196, 160, 84)), linear((214, 178, 98)), linear((180, 146, 76))]
TWINE_C = linear((120, 92, 58))
WHITE = (1, 1, 1)


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def smooth(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def along(path, t):
    """The point a share t of the way along a path of points."""
    lens = [(q - p).length for p, q in zip(path, path[1:])]
    goal, acc = t * sum(lens), 0.0
    for (p, q), L in zip(zip(path, path[1:]), lens):
        if acc + L >= goal - 1e-9:
            return p + (q - p) * ((goal - acc) / L if L else 0)
        acc += L
    return path[-1]


def bundle(s, path, radius, n=8, flare=1.4, bands=(0.22, 0.5, 0.78), seed=1, caps=True, steps=8):
    """A bundle of straw along a path of points: round, a little lumpy, flaring at open ends into
    a brushy fan, with twine bands. u runs along the bundle (fine stalks), v round it."""
    r = random.Random(seed)
    L = sum((b - a).length for a, b in zip(path, path[1:]))
    ts = sorted(set([i / steps for i in range(steps + 1)] + [min(1, max(0, bt + d)) for bt in bands for d in (-0.03, 0.03)]))
    rings = []
    for k, t in enumerate(ts):
        p = along(path, t)
        a, b = along(path, max(0.0, t - 0.02)), along(path, min(1.0, t + 0.02))
        z = (b - a).normalized()
        x = Vector((0, 0, 1)).cross(z).normalized() if abs(z.z) < 0.99 else Vector((1, 0, 0))
        y = z.cross(x)
        end = min(t, 1 - t)
        rr = radius * (1 + (flare - 1) * max(0.0, 1 - end / 0.1)) if caps else radius
        tied = any(abs(t - bt) < 0.031 for bt in bands)
        wob = 0.0 if (not caps and t in (0.0, 1.0)) else r.uniform(-0.05, 0.05)
        rr *= 0.88 if tied else 1 + wob
        rings.append(([p + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * rr for i in range(n)], t, tied))
    for (ra, ta, tia), (rb, tb, tib) in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            v0, v1 = 2 * i / n, 2 * (i + 1) / n
            if tia and tib:
                s.face([ra[i], ra[j], rb[j], rb[i]], TWINE, TWINE_C)
            else:
                s.face([ra[i], ra[j], rb[j], rb[i]], HAY, WHITE, [(ta * L / 0.7, v0), (ta * L / 0.7, v1), (tb * L / 0.7, v1), (tb * L / 0.7, v0)])
    for pts, t, _ in ((rings[0], rings[-1]) if caps else ()):  # the cut ends: a darker fan of stalk ends
        c = sum(pts, Vector()) / len(pts)
        inner = rings[1][0] if t == 0 else rings[-2][0]
        out = c - sum(inner, Vector()) / n
        tip = c + out.normalized() * radius * 0.25
        for i in range(n):
            face = [pts[i], pts[(i + 1) % n], tip]
            nrm = (face[1] - face[0]).cross(face[2] - face[0])
            if nrm.dot(out) < 0:
                face = face[::-1]
            s.face(face, HAY, (0.78, 0.74, 0.66), [(0.05, 0.2), (0.06, 0.25), (0.08, 0.22)])


def lie(points, z):
    return [Vector((p[0], p[1], z)) for p in points]


# Cross: two bundles across each other, the second laid over the first and sagging onto the ground.
cross = node("cross", None)
R = 0.24
for k, deg in enumerate((45 + rng.uniform(-4, 4), 135 + rng.uniform(-4, 4))):
    d = Vector((math.cos(math.radians(deg)), math.sin(math.radians(deg)), 0))
    pts = []
    for i in range(9):
        t = -1 + 2 * i / 8
        hump = (R * 1.7) * math.exp(-(t / 0.28) ** 2) if k == 1 else 0.0  # riding over the first
        pts.append(d * t * 1.42 + Vector((0, 0, R * 0.92 + hump)))
    s = Shape()
    bundle(s, pts, R, n=7, bands=(0.24, 0.76), seed=40 + k, steps=5)
    mesh = smooth(s.mesh(f"cross{k}"))
    node(f"piece_{k}", cross, mesh)
seam = Shape()  # a thin mat of straw under each bundle: shows in the gaps, never past the bundles
for deg in (45, 135):
    d = Vector((math.cos(math.radians(deg)), math.sin(math.radians(deg)), 0))
    w = Vector((-d.y, d.x, 0)) * R * 0.6
    for i in range(6):
        t0, t1 = -1 + 2 * i / 6, -1 + 2 * (i + 1) / 6
        p0, p1 = d * t0 * 1.3 + Vector((0, 0, 0.03)), d * t1 * 1.3 + Vector((0, 0, 0.03))
        seam.face([p0 - w, p1 - w, p1 + w, p0 + w], SEAM, rng.choice(STRAW), [(t0, 0), (t1, 0), (t1, 0.4), (t0, 0.4)])
node("seam", cross, seam.mesh("seam"))

# Ring: a thick bundle bent into a circle, lying flat, cut into arcs that rise one by one.
ring = node("ring", None)
COUNT, RC, RT = 8, 1.18, 0.25
for k in range(COUNT):
    a0 = 2 * math.pi * k / COUNT + math.pi / 2
    span = 2 * math.pi / COUNT
    # each arc runs a little past its neighbours' ends, so no gap opens between them
    pts = [Vector((math.cos(a0 - 0.03 + (span + 0.06) * i / 6) * RC, math.sin(a0 - 0.03 + (span + 0.06) * i / 6) * RC, RT * 0.9)) for i in range(7)]
    s = Shape()
    bundle(s, pts, RT, n=8, flare=1.0, bands=(0.5,), seed=60 + k, caps=False, steps=4)
    mesh = smooth(s.mesh(f"ring{k}"))
    mid = a0 + span / 2
    at = Vector((math.cos(mid) * RC, math.sin(mid) * RC, 0))
    for v in mesh.vertices:  # pivot at the centre of the arc's base
        v.co -= at
    node(f"piece_{k}", ring, mesh, at)
seam = Shape()  # a thin ring of straw under the arcs
SEGS = 24
for i in range(SEGS):
    a0, a1 = 2 * math.pi * i / SEGS, 2 * math.pi * (i + 1) / SEGS
    pts = [Vector((math.cos(a) * r_, math.sin(a) * r_, 0.03)) for a, r_ in ((a0, RC - RT * 0.6), (a0, RC + RT * 0.6), (a1, RC + RT * 0.6), (a1, RC - RT * 0.6))]
    seam.face(pts, SEAM, rng.choice(STRAW), [(i / 4, 0), (i / 4, 0.4), ((i + 1) / 4, 0.4), ((i + 1) / 4, 0)])
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(art, "renders"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/village_green"), exist_ok=True)
blend = os.path.join(art, f"models/village_green_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/village_green/village_green_marks{V}.glb")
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

# A preview of this look: both marks side by side from the play view's slant.
if os.environ.get("PREVIEW"):
    cross.location.x -= 1.8
    ring.location.x += 1.8
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.9, 0.78, 0.55, 1)
    scene.world = w
    ground = Shape()
    ground.face([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], material("grass-vcol"), linear((110, 136, 64)))
    node("ground", None, ground.mesh("ground"))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(55), 0, math.radians(-60))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.rotation_euler = (math.radians(55), 0, 0)
    cam.location = (0, -7.5, 5.6)
    scene.render.resolution_x, scene.render.resolution_y = 1200, 700
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/village_green_marks{V}.jpg")
    bpy.ops.render.render(write_still=True)
