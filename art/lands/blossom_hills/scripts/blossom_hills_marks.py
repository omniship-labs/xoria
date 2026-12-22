"""Build the blossom hills cross and ring to docs/import-format.md.

    Blender -b -P art/lands/blossom_hills/scripts/blossom_hills_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names. Natural colours only.
Ring: a woven wreath of sakura branches in blossom lying flat (picture bh-piece-ring), in arcs that
rise one by one, the picture mapped from straight above. Cross: two thick almond boughs in white
blossom laid one across the other, tied with twine where they meet (after picture bh-piece-cross),
modelled in bark with painted flowers; each half-bough is a piece, the twine rises last.
ENGINE=CYCLES draws the preview on a machine without a display.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bpy
from mathutils import Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, disc, linear, tube  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/blossom_hills")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 87, "_b": 137, "_c": 138}[V])


def material(name, picture=None, cutout=False, vcol=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not cutout
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    if picture is None:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        link(a.outputs["Color"], bsdf.inputs["Base Color"])
        return m
    t = n.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(tex, picture))
    colour = t.outputs["Color"]
    if vcol:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = 1
        link(colour, mix.inputs["A"])
        link(a.outputs["Color"], mix.inputs["B"])
        colour = mix.outputs["Result"]
    if cutout:
        clip = n.new("ShaderNodeMath")
        clip.operation = "GREATER_THAN"
        clip.inputs[1].default_value = 0.5
        link(t.outputs["Alpha"], clip.inputs[0])
        link(clip.outputs[0], bsdf.inputs["Alpha"])
    link(colour, bsdf.inputs["Base Color"])
    return m


WREATH = material(f"wreath{V}-vcol", f"wreath{V}.png")
BLOSSOM = material("blossom-vcol", "blossom.png", cutout=True)
BLANK = material("plain-vcol")  # vertex colours alone
SEAM = material("seam", "petals.png", vcol=False)  # the game keeps a seam's own material
SAKURA = [linear((246, 198, 212)), linear((240, 186, 204))]
BLUSH = [linear((250, 206, 218)), linear((246, 190, 206))]
PETALS = [linear((244, 196, 210)), linear((250, 220, 228))]
WHITE = (1, 1, 1)


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def F(s, pts, mat, col, uvs, want):
    pts = [Vector(p) for p in pts]
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if n.dot(want) < 0:
        pts, uvs = pts[::-1], uvs[::-1]
    s.face(pts, mat, col, uvs)


def cards(s, centre, radius, tint, count, seed):
    """A few crossed blossom cards, for height above the painted branches."""
    r = random.Random(seed)
    for k in range(count):
        a = r.uniform(0, math.pi)
        side = Vector((math.cos(a), math.sin(a), 0)) * radius
        up = Vector((0, 0, radius * 1.1))
        c = Vector(centre)
        tone = r.uniform(0.9, 1.0)
        col = tuple(x * tone for x in r.choice(tint))
        s.face([c - side, c + side, c + side + up, c - side + up], BLOSSOM, col, [(0, 0), (1, 0), (1, 1), (0, 1)])


# Ring: a flat wreath cut into arcs; the top of each arc shows the wreath picture from above.
ring = node("ring", None)
COUNT = 8
RM, RT, H = 1.2, 0.22, 0.2  # mid radius, half its width, height
K = 0.36 / RM                # world metres to picture: the wreath's middle sits 0.36 of the picture from its centre
for k in range(COUNT):
    a0 = 2 * math.pi * k / COUNT + math.pi / 2
    span = 2 * math.pi / COUNT
    s = Shape()
    segs = 6
    prof = [(-1.0, 0.0), (-0.8, 0.6), (-0.3, 1.0), (0.3, 1.0), (0.8, 0.6), (1.0, 0.0)]  # across the wreath: (out, up)
    for i in range(segs):
        b0, b1 = a0 + span * i / segs, a0 + span * (i + 1) / segs
        for (o0, u0), (o1, u1) in zip(prof, prof[1:]):
            pts = []
            for b, o, u in ((b0, o0, u0), (b1, o0, u0), (b1, o1, u1), (b0, o1, u1)):
                r_ = RM + o * RT
                pts.append(Vector((math.cos(b) * r_, math.sin(b) * r_, H * u)))
            uvs = [(0.5 + p.x * K, 0.5 + p.y * K) for p in pts]
            out = Vector((math.cos((b0 + b1) / 2), math.sin((b0 + b1) / 2), 0))
            F(s, pts, WREATH, WHITE, uvs, out * (o0 + o1) + Vector((0, 0, 1.2)))
    for b in (a0, a0 + span):  # the cut ends, hidden by the next arc
        pts = [Vector((math.cos(b) * (RM + o * RT), math.sin(b) * (RM + o * RT), H * u)) for o, u in prof]
        s.face(pts, WREATH, (0.6, 0.5, 0.45), [(0.5 + p.x * K, 0.5 + p.y * K) for p in pts])
    mid_a = a0 + span / 2
    for j in range(2):
        b = a0 + span * (0.3 + 0.4 * j)
        cards(s, (math.cos(b) * RM, math.sin(b) * RM, H * 0.6), 0.17, SAKURA, 2, rng.randrange(999))
    mesh = s.mesh(f"ring{k}")
    at = Vector((math.cos(mid_a) * RM, math.sin(mid_a) * RM, 0))
    for v in mesh.vertices:  # pivot at the centre of the arc's base
        v.co -= at
    node(f"piece_{k}", ring, mesh, at)
seam = Shape()  # petals fallen round the wreath
for i in range(COUNT * 3):
    a = 2 * math.pi * (i + 0.5) / (COUNT * 3)
    for rad in (RM - RT - 0.05, RM + RT + 0.04):
        rr = rng.uniform(0.07, 0.12)
        disc(seam, (rad * math.cos(a), rad * math.sin(a), 0.006), rr, rr * 0.8, SEAM, WHITE, 7, 0.25, rng.randrange(999))
node("seam", ring, seam.mesh("seam"))

# Cross: two thick almond boughs crossed as an X, as heavy on the field as the wreath (decision, 22 Dec).
# Each half is a piece rising from the middle outward; the second bough bends over the first, and the
# twine rises last. Bark shows along all four arms, with pink-white flowers in small bunches, so the X
# reads on the pale gravel from the low play view; the near ends are pale cuts, as in the picture.
cross = node("cross", None)
L, R = 1.42, 0.21
BARK = material("bark-vcol", "bark.png")
FLOWER = material("almond-vcol", "almond.png", cutout=True)
CUT = linear((224, 204, 180))
ANGLES = [a + rng.uniform(-3, 3) for a in (54, 126, 234, 306)]
OVER = 0.09  # how far the second bough rises to pass over the first


def bough(k, t):
    """The middle line and radius of half-bough k, t from the crossing (0) to its end (1)."""
    d = Vector((math.cos(math.radians(ANGLES[k])), math.sin(math.radians(ANGLES[k])), 0))
    side = Vector((-d.y, d.x, 0))
    bend = 0.05 * math.sin(math.pi * t) * (1 if k in (0, 3) else -1)
    r_ = R * (1 - 0.22 * t) if k < 2 else R * (1 + 0.06 * t)  # thinner towards the blossom, thicker at the cut
    rise = OVER * max(0.0, 1 - (t * L / 0.75) ** 2) if k % 2 else 0.0
    return d * L * t + side * bend + Vector((0, 0, r_ * 0.5 + rise)), side, r_


def flower(s, at, size, up, tint, r):
    """One open almond flower, a painted card looking along up."""
    up = Vector(up).normalized()
    x = up.orthogonal().normalized()
    y = up.cross(x)
    turn = r.uniform(0, 2 * math.pi)
    x, y = x * math.cos(turn) + y * math.sin(turn), y * math.cos(turn) - x * math.sin(turn)
    x, y = x * size / 2, y * size / 2
    u = r.choice((0.0, 0.5))
    s.face([at - x - y, at + x - y, at + x + y, at - x + y], FLOWER, tint, [(u, 0), (u + 0.5, 0), (u + 0.5, 1), (u, 1)])


for k in range(4):
    mid = bough(k, 0.5)[0] * 1.0
    mid.z = 0
    d = Vector((math.cos(math.radians(ANGLES[k])), math.sin(math.radians(ANGLES[k])), 0))
    s = Shape()
    n, steps = 7, 6
    A0, A1 = math.radians(-35), math.radians(215)  # round the bough; the rest is under the ground
    rows = []
    for t in range(steps + 1):
        c, side, r_ = bough(k, t / steps)
        rows.append([c + side * math.cos(A0 + (A1 - A0) * i / n) * r_ * r2 + Vector((0, 0, math.sin(A0 + (A1 - A0) * i / n) * r_ * r2))
                     for i in range(n + 1) for r2 in (1 + 0.06 * math.sin(i * 2.4 + t * 1.7 + k),)])
    for t in range(steps):
        for i in range(n):
            up = math.sin(A0 + (A1 - A0) * (i + 0.5) / n)
            tone = 0.62 + 0.5 * max(0.0, up)
            pts = [rows[t][i], rows[t + 1][i], rows[t + 1][i + 1], rows[t][i + 1]]
            uvs = [(ii / n * 0.9, (tt / steps + k) * 0.55) for tt, ii in ((t, i), (t + 1, i), (t + 1, i + 1), (t, i + 1))]
            F(s, pts, BARK, (tone, tone, tone), uvs, sum(pts, Vector()) / 4 - (bough(k, (t + 0.5) / steps)[0]))
    end, side, r_ = bough(k, 1)
    if k >= 2:  # the cut end: a pale face with a darker heart
        for i in range(n):
            tri = [end + d * 0.02, rows[-1][i], rows[-1][i + 1]]
            F(s, tri, BLANK, CUT, [(0, 0)] * 3, d)
        F(s, [end + d * 0.02, rows[-1][n], rows[-1][0]], BLANK, CUT, [(0, 0)] * 3, d)
    else:
        for i in range(n):
            F(s, [end + d * 0.12, rows[-1][i], rows[-1][i + 1]], BARK, (0.8, 0.8, 0.8), [(0.4, 0.5), (0.4, 0.6), (0.5, 0.6)], d + Vector((0, 0, 0.3)))
    r = random.Random(rng.randrange(9999))
    stubs = ((0.62, 1),) if k < 2 else ((0.5, 1), (0.76, -1))
    for t, lr in stubs:  # short side twigs
        c, side, r_ = bough(k, t)
        a = c + side * lr * r_ * 0.7 + Vector((0, 0, r_ * 0.4))
        b = a + side * lr * 0.16 + d * (0.1 if k < 2 else -0.1) + Vector((0, 0, 0.09))
        tube(s, a, b, 0.05, 0.035, 5, BARK, (0.85, 0.8, 0.8))
        if k >= 2:
            flower(s, b + Vector((0, 0, 0.05)), 0.3, (0, -0.3, 1), r.choice(BLUSH), r)
    bunches = ((0.52, 1), (0.74, -1), (0.97, 1)) if k < 2 else ((0.72, -1),)
    for t, lr in bunches:  # flowers in bunches of three, to either side of the bark
        for j in range(3):
            c, side, r_ = bough(k, min(1.0, t + r.uniform(-0.07, 0.07)))
            out = lr * (0.25 + 0.4 * j)
            at = c + side * out * (r_ + 0.04) + Vector((0, 0, r_ * (1.05 - 0.4 * abs(out)) + 0.03 * j))
            flower(s, at, r.uniform(0.3, 0.38), side * out * 0.6 + Vector((0, -0.45, 1)), r.choice(BLUSH), r)
    mesh = s.mesh(f"cross{k}")
    for v in mesh.vertices:
        v.co -= mid
    node(f"piece_{k}", cross, mesh, mid)
s = Shape()  # the twine: turns laid across the crossing, and a knot on top
TWINE = linear((206, 180, 128))
top = R * 1.5 + OVER
for j, y in enumerate((-0.09, 0.0, 0.09)):
    pts = [Vector((0.36 * math.cos(a), y * (1 + 0.6 * abs(math.cos(a))), 0.02 + (top + 0.02) * math.sin(a) ** 0.6))
           for a in (math.pi * i / 6 for i in range(7))]
    for p, q in zip(pts, pts[1:]):
        tube(s, p, q, 0.036, 0.036, 4, BLANK, tuple(c * (1, 0.88, 0.95)[j] for c in TWINE))
for sx in (1, -1):
    tube(s, (0, -0.15 * sx, top + 0.05), (0.13 * sx, 0.17 * sx, top + 0.04), 0.04, 0.03, 4, BLANK, TWINE)
node(f"piece_{len(ANGLES)}", cross, s.mesh("cross_knot"))
seam = Shape()  # petals fallen along the branches
for i in range(16):
    a = math.radians(rng.choice(ANGLES)) + rng.uniform(-0.08, 0.08)
    dd = rng.uniform(0.2, 1.45)
    rr = rng.uniform(0.07, 0.12)
    dd = max(dd, 0.5)
    disc(seam, (math.cos(a) * dd, math.sin(a) * dd, 0.006), rr, rr * 0.75, SEAM, WHITE, 7, 0.25, rng.randrange(999))
node("seam", cross, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

for d in (os.path.join(art, "models"), os.path.join(art, "renders"), os.path.join(repo, "assets/art/blossom_hills")):
    os.makedirs(d, exist_ok=True)
blend = os.path.join(art, f"models/blossom_hills_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/blossom_hills/blossom_hills_marks{V}.glb")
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

# A preview of this look: both marks side by side on gravel, from the play view's slant.
cross.location.x -= 1.8
ring.location.x += 1.8
g = bpy.data.meshes.new("g")
g.from_pydata([(-4, -2.5, 0), (4, -2.5, 0), (4, 2.5, 0), (-4, 2.5, 0)], [], [(0, 1, 2, 3)])
g.uv_layers.new()
for li, uv in zip(range(4), ((0, 0), (1.6, 0), (1.6, 1), (0, 1))):
    g.uv_layers[0].data[li].uv = uv
gm = material("gravel", "gravel.png", vcol=False)
g.materials.append(gm)
scene.collection.objects.link(bpy.data.objects.new("g", g))
scene.render.engine = os.environ.get("ENGINE", "BLENDER_EEVEE")
scene.cycles.samples = 24
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.8, 0.84, 0.9, 1)
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.angle = 3.2, 0.05
sun.rotation_euler = (math.radians(45), 0, math.radians(70))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.lens = 50
cam.location = (0, -9.5, 7.5)
cam.rotation_euler = (math.radians(52), 0, 0)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 1200, 700
scene.render.image_settings.file_format = "JPEG"
scene.render.filepath = os.path.join(art, f"renders/blossom_hills_marks{V}.jpg")
bpy.ops.render.render(write_still=True)
