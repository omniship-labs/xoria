"""Build the jungle falls cross and ring to docs/import-format.md.

    Blender -b -P art/lands/jungle_falls/scripts/jungle_falls_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick
from; each uses its own stone picture (textures/mark_stone, mark_stone_b, mark_stone_c, made by
jungle_falls_textures.py). Natural colours only (decision, 15 Dec: the vine-bound columns and the
carved stone ring). Cross: one old carved column lying on the ground and a second one, broken in two,
fallen across it, both bound with lianas. Ring: a thick carved stone ring in worn blocks, moss and a
fern on top. Shape alone tells them apart.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, disc, linear  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/jungle_falls")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 17, "_b": 31, "_c": 47}[V])


def material(name, picture=None):
    """The picture tinted by the vertex colours (a name ending -vcol tells the game to use them),
    or vertex colours alone."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    a = n.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    colour = a.outputs["Color"]
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(picture)
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = 1
        link(t.outputs["Color"], mix.inputs["A"])
        link(colour, mix.inputs["B"])
        colour = mix.outputs["Result"]
    link(colour, bsdf.inputs["Base Color"])
    return m


STONE = material(f"mark-stone{V}-vcol", os.path.join(art, f"textures/mark_stone{V}.png"))
PLANT = material("mark-plant-vcol")
SEAM = material("seam")
MOSS = [linear((96, 128, 58)), linear((122, 146, 70)), linear((78, 108, 52))]
VINES = [linear((74, 116, 50)), linear((92, 132, 58)), linear((62, 100, 46))]
LEAVES = [linear((96, 150, 70)), linear((80, 136, 62)), linear((112, 160, 78))]
MOSSY = {"": 0.25, "_b": 0.45, "_c": 0.15}[V]  # how much of the stone is green with moss


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def stone_tint(p, up):
    """Pale where the light falls, mossy in patches on top, darker underneath."""
    light = 0.72 + 0.28 * max(0.0, up)
    if up > 0.3 and (math.sin(p.x * 5.1 + p.y * 3.7) * 0.5 + 0.5) < MOSSY:
        g = rng.choice(MOSS)
        return tuple(c * 2.4 * light for c in g)
    return (light, light * 0.98, light * 0.93)


def column(s, a, b, r, drum, drum_len, n=6, broken_end=False):
    """A carved column from a to b: a shaft and a wider drum at each end (or a jagged break at b).
    UVs wrap the stone picture round it."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    if x.z < 0:
        x = -x
    y = z.cross(x)
    length = (b - a).length

    def ring(t, rad, jag=0.0):
        c = a + z * t
        return [c + (x * math.cos(2 * math.pi * i / n) + y * math.sin(2 * math.pi * i / n)) * rad
                + z * (jag * rng.uniform(-1, 1)) for i in range(n)]

    def band(r0, r1, t0, t1):
        for i in range(n):
            j = (i + 1) % n
            up = (x * math.cos(2 * math.pi * (i + 0.5) / n) + y * math.sin(2 * math.pi * (i + 0.5) / n)).z
            mid = (r0[i] + r1[j]) / 2
            s.face([r0[i], r0[j], r1[j], r1[i]], STONE, stone_tint(mid, up),
                   [(i / n, t0 / 2), ((i + 1) / n, t0 / 2), ((i + 1) / n, t1 / 2), (i / n, t1 / 2)])

    def cap(pts, outward):
        c = sum(pts, Vector()) / len(pts)
        order = pts if (pts[1] - pts[0]).cross(pts[2] - pts[1]).dot(outward) > 0 else pts[::-1]
        s.face(order, STONE, (0.82, 0.8, 0.75),
               [(0.5 + 0.5 * math.cos(2 * math.pi * i / n), 0.5 + 0.5 * math.sin(2 * math.pi * i / n)) for i in range(n)])
        return c

    d0 = ring(0.0, drum)
    d1 = ring(drum_len, drum)
    s0 = ring(drum_len, r)
    cap(d0, -z)
    band(d0, d1, 0.0, drum_len)
    band(d1, s0, drum_len, drum_len)  # the step from drum to shaft
    if broken_end:
        e = ring(length, r, jag=0.06)
        band(s0, e, drum_len, length)
        cap(e, z)
    else:
        s1 = ring(length - drum_len, r)
        e0 = ring(length - drum_len, drum)
        e1 = ring(length, drum)
        band(s0, s1, drum_len, length - drum_len)
        band(s1, e0, length - drum_len, length - drum_len)
        band(e0, e1, length - drum_len, length)
        cap(e1, z)


def wrap(s, a, b, at, r, turns=1.0, n=6):
    """A liana wound once round a column (axis a to b) at share `at` of its length."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    c = a.lerp(b, at)
    colour = rng.choice(VINES)
    pts = [c + (x * math.cos(2 * math.pi * turns * k / n) + y * math.sin(2 * math.pi * turns * k / n)) * (r + 0.035)
           + z * (0.12 * k / n) for k in range(n + 1)]
    pts = [p for p in pts if p.z > 0.01] or pts
    for p, q in zip(pts, pts[1:]):
        d = (q - p).normalized()
        side = d.cross(Vector((0, 0, 1)))
        side = (side if side.length > 0.01 else Vector((1, 0, 0))).normalized() * 0.03
        up = d.cross(side).normalized() * 0.03
        for u, v in ((side, up), (up, -side), (-side, -up)):  # a three-sided strand, open underneath
            s.face([p + u, q + u, q + v, p + v], PLANT, colour)
    leaf_at = pts[len(pts) // 2]
    leaf(s, leaf_at, rng.uniform(0, 2 * math.pi))


def leaf(s, base, angle, size=0.22):
    """One flat leaf, two triangles each side of the midrib, lifted a little at the tip."""
    d = Vector((math.cos(angle), math.sin(angle), 0.25)).normalized()
    side = Vector((-d.y, d.x, 0)).normalized() * size * 0.32
    mid, tip = base + d * size * 0.5, base + d * size
    colour = rng.choice(LEAVES)
    s.face([base, mid - side, tip], PLANT, colour)
    s.face([base, tip, mid + side], PLANT, colour)


# Cross: the first column lies on the ground along one diagonal, its drums resting on the turf. The
# second, broken at its middle, has fallen across it: each half rests its break on the first column
# and its drum on the ground, so the X reads from above with both bars about as long.
cross = node("cross", None)
R, DRUM, DL = 0.22, 0.3, 0.24
HALF = {"": 1.28, "_b": 1.22, "_c": 1.3}[V]
a0 = math.radians(45 + rng.uniform(-4, 4))
d0 = Vector((math.cos(a0), math.sin(a0), 0))
s = Shape()
p, q = -d0 * HALF + Vector((0, 0, DRUM)), d0 * HALF + Vector((0, 0, DRUM))
column(s, p, q, R, DRUM, DL)
for at in (0.3, 0.68):
    wrap(s, p, q, at + rng.uniform(-0.04, 0.04), R)
node("piece_0", cross, s.mesh("cross0"))
a1 = math.radians(135 + rng.uniform(-4, 4))
d1 = Vector((math.cos(a1), math.sin(a1), 0))
top = DRUM + R + R * 0.9  # where a broken half rests on the first column
for i, sign in enumerate((1, -1)):
    s = Shape()
    outer = d1 * sign * HALF + Vector((0, 0, DRUM))
    inner = d1 * sign * rng.uniform(0.04, 0.1) + Vector((0, 0, top))
    column(s, outer, inner, R, DRUM, DL, broken_end=True)
    wrap(s, outer, inner, rng.uniform(0.45, 0.6), R)
    node(f"piece_{i + 1}", cross, s.mesh(f"cross{i + 1}"))
seam = Shape()  # moss and earth where the stone meets the ground
for i in range(16):
    ang = rng.choice((a0, a0 + math.pi, a1, a1 + math.pi)) + rng.uniform(-0.06, 0.06)
    dist = rng.uniform(0.2, HALF)
    r = rng.uniform(0.08, 0.14)
    disc(seam, (math.cos(ang) * dist, math.sin(ang) * dist, 0.006), r, r * 0.7, SEAM, rng.choice(MOSS), 7, 0.25, rng.randrange(999))
node("seam", cross, seam.mesh("seam"))

# Ring: a thick carved ring of worn stone blocks with narrow joints, its top bevelled, moss and a
# small fern on one or two blocks.
ring = node("ring", None)
COUNT = {"": 6, "_b": 7, "_c": 5}[V]
RO, RI, H = 1.3, 0.82, 0.36
for i in range(COUNT):
    s = Shape()
    gap = 0.035
    a_lo = 2 * math.pi * i / COUNT + gap / RO + math.pi / 2
    a_hi = 2 * math.pi * (i + 1) / COUNT - gap / RO + math.pi / 2
    h = H * rng.uniform(0.88, 1.06)
    sink = rng.uniform(-0.03, 0.02)
    # the block's cross-section, from the inner foot round over the top to the outer foot
    prof = [(RI, 0.0), (RI, h - 0.07), (RI + 0.07, h), (RO - 0.08, h), (RO, h - 0.08), (RO, 0.0)]
    steps = 4
    rings = []
    for k in range(steps + 1):
        ang = a_lo + (a_hi - a_lo) * k / steps
        wear = rng.uniform(-0.025, 0.02)
        rings.append([Vector((math.cos(ang) * (r + (wear if 0 < j < 5 else 0)),
                              math.sin(ang) * (r + (wear if 0 < j < 5 else 0)),
                              z + sink + (wear if j in (2, 3) else 0))) for j, (r, z) in enumerate(prof)])
    for k in range(steps):
        for j in range(len(prof) - 1):
            pa, pb, pc, pd = rings[k][j], rings[k + 1][j], rings[k + 1][j + 1], rings[k][j + 1]
            up = (pc - pa).cross(pb - pa).normalized().z * -1
            s.face([pa, pd, pc, pb], STONE, stone_tint((pa + pc) / 2, up),
                   [(k / steps, j / 5), (k / steps, (j + 1) / 5), ((k + 1) / steps, (j + 1) / 5), ((k + 1) / steps, j / 5)])
    for end, flip in ((rings[0], True), (rings[-1], False)):  # the block's ends, in the joints
        pts = end[::-1] if flip else end
        s.face(pts, STONE, (0.62, 0.6, 0.56), [(r / RO, z / H) for r, z in prof])
    if rng.random() < {"": 0.34, "_b": 0.6, "_c": 0.2}[V] or i == 0:  # a tuft of fern on top
        mid = (a_lo + a_hi) / 2 + rng.uniform(-0.15, 0.15)
        base = Vector((math.cos(mid) * (RI + RO) / 2, math.sin(mid) * (RI + RO) / 2, h + sink - 0.01))
        for k in range(4):
            leaf(s, base, mid + math.pi / 2 * k + rng.uniform(-0.4, 0.4), rng.uniform(0.2, 0.3))
    node(f"piece_{i}", ring, s.mesh(f"ring{i}"))
seam = Shape()
for i in range(COUNT * 2):  # moss in the joints and along the foot
    ang = 2 * math.pi * i / (COUNT * 2) + math.pi / 2
    r = rng.uniform(0.1, 0.16)
    disc(seam, (1.06 * math.cos(ang), 1.06 * math.sin(ang), 0.006), r, r * 0.8, SEAM, rng.choice(MOSS), 7, 0.25,
         rng.randrange(999))
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/jungle_falls"), exist_ok=True)
blend = os.path.join(art, f"models/jungle_falls_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/jungle_falls/jungle_falls_marks{V}.glb")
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
    for o in cross.children:
        o.location.x -= 1.8
    for o in ring.children:
        o.location.x += 1.8
    scene.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("w"); w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.5, 0.36, 1)
    scene.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(40), 0, math.radians(30))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.rotation_euler = (math.radians(55), 0, 0)
    cam.location = (0, -7.5, 5.6)
    if os.environ.get("PREVIEW") == "top":
        cam.rotation_euler, cam.location = (0, 0, 0), (0, 0, 9)
    scene.render.resolution_x, scene.render.resolution_y = 1200, 700
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/jungle_falls_marks{V}{'_top' if os.environ['PREVIEW'] == 'top' else ''}.jpg")
    bpy.ops.render.render(write_still=True)
