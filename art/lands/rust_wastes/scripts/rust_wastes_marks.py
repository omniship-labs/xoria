"""Build the rust wastes cross and ring to docs/import-format.md.

    Blender -b -P art/lands/rust_wastes/scripts/rust_wastes_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick
from; each uses its own rust pictures (textures/rust, gear and their _b, _c). Natural colours only.
Both marks lie down on the sand (decision, 14 Dec). Cross: one welded X-shaped pipe junction, like
the approved picture rw-piece-cross_s101, lying flat: four arms with riveted, open ends. Ring: one big rusted
gear wheel lying flat, its middle open, in arcs that rise one by one.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bmesh, bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, disc, linear, material  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/rust_wastes")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 85, "_b": 125, "_c": 126}[V])

RUST = material(f"rust{V}", os.path.join(art, f"textures/rust{V}.png"))
GEAR = material(f"gear{V}", os.path.join(art, f"textures/gear{V}.png"))
SEAM = material("seam", os.path.join(art, "textures/sand.png"))  # one sand colour: the game keeps a seam's own material
SAND = [linear((184, 88, 50)), linear((168, 76, 44)), linear((198, 104, 62))]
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
    if n.length < 1e-9 and len(pts) > 3:
        n = (pts[2] - pts[0]).cross(pts[3] - pts[0])
    if n.dot(want) < 0:
        pts, uvs = pts[::-1], uvs[::-1]
    s.face(pts, mat, col, uvs)


def smooth(mesh):
    """Round pipes: weld the corners, then smooth the faces along the pipe and keep the
    flange faces and caps flat."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    for f in bm.faces:
        f.smooth = len(f.verts) == 4 and abs(f.normal.dot((f.verts[0].co - f.verts[2].co).normalized())) < 0.2
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def pipe(s, a, b, r, n=9, open_a=True):
    """A rusted pipe from a to b: the body, a riveted flange flaring at each end, and the dark
    inside of each open mouth. Texture: body on the top half (u along, v round), the flange
    bottom left, the inside bottom right."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    spin = rng.uniform(0, 2 * math.pi)
    rim = lambda c, rr: [c + (x * math.cos(t) + y * math.sin(t)) * rr
                         for t in (spin + 2 * math.pi * i / n for i in range(n))]
    L = (b - a).length
    axis = lambda p: a + z * (p - a).dot(z)
    fl, inner_depth, ri, rf = 0.2, 0.45, r * 0.86, r * 1.2
    a1, b1 = a + z * fl, b - z * fl
    body_a, body_b = rim(a1, r), rim(b1, r)
    for i in range(n):
        j = (i + 1) % n
        v0, v1 = 0.5 + 0.5 * i / n, 0.5 + 0.5 * (i + 1) / n
        u0, u1 = fl / L, 1 - fl / L
        c = (body_a[i] + body_b[j]) / 2
        F(s, [body_a[i], body_a[j], body_b[j], body_b[i]], RUST, WHITE, [(u0, v0), (u0, v1), (u1, v1), (u1, v0)], c - axis(c))
    for end, inward in ((a, z), (b, -z))[0 if open_a else 1:]:
        back, mouth = rim(end + inward * fl, r), rim(end, rf)
        lip, deep = rim(end, ri), rim(end + inward * inner_depth, ri)
        for i in range(n):
            j = (i + 1) % n
            u0, u1 = 0.5 * i / n, 0.5 * (i + 1) / n
            # flange: a short flare from the body out to the riveted rim, then its face
            c = (back[i] + mouth[j]) / 2
            F(s, [back[i], back[j], mouth[j], mouth[i]], RUST, WHITE, [(u0, 0.0), (u1, 0.0), (u1, 0.5), (u0, 0.5)], c - axis(c))
            F(s, [mouth[i], mouth[j], lip[j], lip[i]], RUST, (0.8, 0.8, 0.8), [(u0, 0.4), (u1, 0.4), (u1, 0.5), (u0, 0.5)], -inward)
            # inside: dark, seen looking into the mouth
            c = (lip[i] + deep[j]) / 2
            F(s, [lip[j], lip[i], deep[i], deep[j]], RUST, (0.55, 0.5, 0.48), [(0.5 + u0, 0.5), (0.5 + u1, 0.5), (0.5 + u1, 0.0), (0.5 + u0, 0.0)], axis(c) - c)
        F(s, deep, RUST, (0.2, 0.18, 0.17), [(0.9, 0.2)] * n, -inward)


# Cross: one welded X-shaped pipe junction lying flat on the sand. Each arm is a piece that runs
# from the weld in the middle out to its open, riveted end; a welded collar hides the joint.
cross = node("cross", None)
R = 0.26
ARMS = [a + rng.uniform(-3, 3) for a in (40, 140, 220, 320)]
L = 1.36
for k, deg in enumerate(ARMS):
    d = Vector((math.cos(math.radians(deg)), math.sin(math.radians(deg)), 0))
    mid = d * L / 2
    s = Shape()
    pipe(s, d * 0.0 + Vector((0, 0, R)) - mid, d * L + Vector((0, 0, R)) - mid, R, open_a=False)
    node(f"piece_{k}", cross, smooth(s.mesh(f"cross{k}")), (mid.x, mid.y, 0))
s = Shape()  # the weld collar: a low, wide drum round the middle
n = 18
lo = [Vector((math.cos(2 * math.pi * i / n) * R * 1.25, math.sin(2 * math.pi * i / n) * R * 1.12, 0.04)) for i in range(n)]
hi = [Vector((p.x * 0.85, p.y * 0.85, R * 2.1)) for p in lo]
for i in range(n):
    j = (i + 1) % n
    F(s, [lo[i], lo[j], hi[j], hi[i]], RUST, (0.85, 0.8, 0.76), [(0.2, 0.55 + 0.4 * i / n), (0.2, 0.55 + 0.4 * (i + 1) / n), (0.5, 0.55 + 0.4 * (i + 1) / n), (0.5, 0.55 + 0.4 * i / n)], (lo[i] + lo[j]) / 2)
top = Vector((0, 0, R * 2.3))
for i in range(n):
    F(s, [hi[i], hi[(i + 1) % n], top], RUST, (0.9, 0.85, 0.8), [(0.3, 0.75), (0.31, 0.75), (0.3, 0.76)], Vector((0, 0, 1)))
node(f"piece_{len(ARMS)}", cross, smooth(s.mesh("cross_weld")))
seam = Shape()  # red sand drifted against the pipes
for i in range(14):
    a = math.radians(rng.choice(ARMS)) + rng.uniform(-0.06, 0.06)
    dd = rng.uniform(0.25, 1.3)
    rr = rng.uniform(0.14, 0.22)
    disc(seam, (math.cos(a) * dd, math.sin(a) * dd, 0.006), rr, rr * 0.7, SEAM, rng.choice(SAND), 7, 0.25, rng.randrange(999))
node("seam", cross, seam.mesh("seam"))

# Ring: one gear wheel lying flat, cut into arcs that rise one by one, each with its teeth.
ring = node("ring", None)
COUNT = 8
TEETH = {"": 3, "_b": 4, "_c": 3}[V]
RO, RT, RI, H = 1.28, 1.5, 0.82, 0.24
EXTENT = 1.5


def top_uv(p):
    """The gear's top, mapped by angle and radius onto the rust annulus of the gear picture
    (its centre near (0.51, 0.5), the plate between 0.22 and 0.44 of the picture's width)."""
    r = (Vector((p.x, p.y)).length - RI) / (RT - RI)
    rr = 0.22 + 0.22 * min(1.0, max(0.0, r))
    a = math.atan2(p.y, p.x)
    return (0.51 + rr * math.cos(a), 0.2 + 0.8 * (0.5 + rr * math.sin(a)))


for k in range(COUNT):
    a0 = 2 * math.pi * k / COUNT + math.pi / 2
    span = 2 * math.pi / COUNT
    segs = 2 * TEETH
    s = Shape()
    pol = lambda a, r, z: Vector((math.cos(a) * r, math.sin(a) * r, z))
    up = Vector((0, 0, H))
    for i in range(segs):
        b0, b1 = a0 + span * i / segs, a0 + span * (i + 1) / segs
        inner0, inner1, root0, root1 = pol(b0, RI, H), pol(b1, RI, H), pol(b0, RO, H), pol(b1, RO, H)
        q = [inner0, root0, root1, inner1]
        F(s, q, GEAR, WHITE, [top_uv(p) for p in q], Vector((0, 0, 1)))
        # inner wall
        lo0, lo1 = pol(b0, RI, 0), pol(b1, RI, 0)
        u0, u1 = i / segs, (i + 1) / segs
        F(s, [lo1, lo0, inner0, inner1], GEAR, (0.8, 0.8, 0.8), [(u1, 0), (u0, 0), (u0, 0.2), (u1, 0.2)], -(lo0 + lo1))
        if i % 2 == 0:  # a tooth, a little narrower at its tip
            w = (b1 - b0) * 0.12
            t0, t1 = pol(b0 + w, RT, H), pol(b1 - w, RT, H)
            q = [root0, t0, t1, root1]
            F(s, q, GEAR, WHITE, [top_uv(p) for p in q], Vector((0, 0, 1)))
            centre = (root0 + root1 + t0 + t1) / 4
            for p, q in ((root1, t1), (t1, t0), (t0, root0)):  # its two sides and its tip
                m_ = (p + q) / 2
                F(s, [p - up, q - up, q, p], GEAR, (0.9, 0.9, 0.9), [(u0, 0), (u1, 0), (u1, 0.2), (u0, 0.2)], (m_ - centre) * Vector((1, 1, 0)))
        else:  # the gap between teeth: the root wall
            F(s, [root0 - up, root1 - up, root1, root0], GEAR, (0.85, 0.85, 0.85), [(u0, 0), (u1, 0), (u1, 0.2), (u0, 0.2)], (root0 + root1) * Vector((1, 1, 0)))
    for b in (a0, a0 + span):  # the cut ends
        q = [pol(b, RI, 0), pol(b, RO, 0), pol(b, RO, H), pol(b, RI, H)]
        mid = pol(a0 + span / 2, (RI + RO) / 2, H / 2)
        F(s, q, GEAR, (0.7, 0.7, 0.7), [(0, 0), (0.1, 0), (0.1, 0.2), (0, 0.2)], (q[0] + q[2]) / 2 - mid)
    mesh = s.mesh(f"ring{k}")
    mid_a = a0 + span / 2
    at = pol(mid_a, (RI + RO) / 2, 0)
    for v in mesh.vertices:  # pivot at the centre of the arc's base
        v.co -= at
    node(f"piece_{k}", ring, mesh, at)
seam = Shape()  # sand drifted against the gear's rim and into its middle
for i in range(COUNT * 2):
    a = 2 * math.pi * (i + 0.5) / (COUNT * 2)
    for rad in (RI - 0.05, RT + 0.02):
        rr = rng.uniform(0.12, 0.18)
        disc(seam, (rad * math.cos(a), rad * math.sin(a), 0.006), rr, rr * 0.8, SEAM, rng.choice(SAND), 7, 0.25, rng.randrange(999))
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(art, "renders"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/rust_wastes"), exist_ok=True)
blend = os.path.join(art, f"models/rust_wastes_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/rust_wastes/rust_wastes_marks{V}.glb")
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
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.62, 0.28, 0.14, 1)
    scene.world = w
    ground = Shape()
    ground.face([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], material("sand-vcol"), linear((196, 98, 56)))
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
    scene.render.filepath = os.path.join(art, f"renders/rust_wastes_marks{V}.jpg")
    bpy.ops.render.render(write_still=True)
