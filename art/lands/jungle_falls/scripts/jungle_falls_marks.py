"""Build the jungle falls cross and ring to docs/import-format.md.

    Blender -b -P art/lands/jungle_falls/scripts/jungle_falls_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick
from. Natural colours only, all from the jungle itself (decision, 23 Dec: the marks go with the new
land). Cross: two pale kapok limbs with the tree's stubby thorns, one lying on the moss and one fallen
across it, lashed together with green lianas. Ring: a thick coil of two pale lianas twisted round each
other. Broad leaves sprout from both; one look is mossier, one wears red bromeliads. Shape alone tells
them apart.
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


BARK = material(f"mark-bark{V}-vcol", os.path.join(art, "textures/bark.png"))
PLANT = material("mark-plant-vcol")
SEAM = material("seam")
MOSS = [linear((96, 128, 58)), linear((122, 146, 70)), linear((78, 108, 52))]
VINES = [linear((104, 156, 66)), linear((122, 170, 74)), linear((88, 140, 60))]
LEAVES = [linear((150, 206, 88)), linear((124, 188, 80)), linear((172, 216, 100))]
RED, ORANGE = linear((214, 48, 38)), linear((240, 132, 52))
HEART = linear((236, 206, 160))  # the wood inside, at a limb's ends
MOSSY = {"": 0.15, "_b": 0.42, "_c": 0.08}[V]  # how much of the wood is green with moss
PALE = {"": linear((255, 246, 228)), "_b": linear((240, 228, 204)), "_c": linear((255, 238, 212))}[V]


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def wood_tint(p, up):
    """Pale where the light falls, mossy in patches on top, darker underneath."""
    light = 0.62 + 0.38 * max(0.0, up)
    if up > 0.2 and math.sin(p.x * 4.1 + p.y * 3.3 + 1) * 0.5 + 0.5 < MOSSY:
        return tuple(min(1.0, c * 4.5) * light for c in rng.choice(MOSS))
    return tuple(c * light for c in PALE)


def tube(s, points, radii, n=6, along=0.6):
    """Bark through the points, the picture wrapped round it. Returns its rings."""
    points = [Vector(p) for p in points]
    rings, side = [], None
    for k, p in enumerate(points):
        d = (points[min(k + 1, len(points) - 1)] - points[max(k - 1, 0)]).normalized()
        side = (side - d * side.dot(d)).normalized() if side else Vector((0, 0, 1)).cross(d).normalized()
        over = d.cross(side)
        rings.append([p + (side * math.cos(2 * math.pi * i / n) + over * math.sin(2 * math.pi * i / n)) * radii[k] for i in range(n)])
    run = 0.0
    for k in range(len(points) - 1):
        step = (points[k + 1] - points[k]).length * along
        for i in range(n):
            j = (i + 1) % n
            mid = (rings[k][i] + rings[k + 1][j]) / 2
            up = (mid - (points[k] + points[k + 1]) / 2).normalized().z
            s.face([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], BARK, wood_tint(mid, up),
                   [(i / n, run), ((i + 1) / n, run), ((i + 1) / n, run + step), (i / n, run + step)])
        run += step
    return rings


def end(s, ring, outward):
    """A limb's cut end, showing the pale wood."""
    order = ring if (ring[1] - ring[0]).cross(ring[2] - ring[1]).dot(outward) > 0 else ring[::-1]
    s.face(order, PLANT, HEART)


def limb(s, a, b, r0, r1, thorns=5):
    """A kapok limb from a (its thick end) to b, a little crooked, with stubby thorns."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = Vector((-d.y, d.x, 0)).normalized()
    bends = [0, rng.uniform(-0.07, 0.07), rng.uniform(-0.07, 0.07), rng.uniform(-0.05, 0.05), 0]
    pts = [a.lerp(b, k / 4) + side * bends[k] for k in range(5)]
    rings = tube(s, pts, [r0 + (r1 - r0) * k / 4 + (0.03 if k == 0 else 0) for k in range(5)], 7)
    end(s, rings[0], -d)
    end(s, rings[-1], d)
    for k in range(thorns):
        t = (k + 0.7) / (thorns + 0.4)
        ang = rng.uniform(0.15, 0.85) * math.pi
        out = (side * math.cos(ang) + Vector((0, 0, 1)) * math.sin(ang)).normalized()
        c = a.lerp(b, t) + side * bends[min(4, round(t * 4))] + out * (r0 + (r1 - r0) * t) * 0.85
        x = d * 0.055
        y = out.cross(x)
        base = [c + x, c + y, c - x, c - y]
        for i in range(4):
            s.face([base[i], base[(i + 1) % 4], c + out * 0.12], PLANT, tuple(v * (0.6 + 0.14 * i) for v in HEART))
    return pts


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


def flower(s, base, size=0.24):
    """A red bromeliad: a star of stiff leaves, orange at its heart."""
    base = Vector(base)
    for i in range(7):
        a = 2 * math.pi * i / 7
        d = Vector((math.cos(a), math.sin(a), 0.75))
        w = Vector((-math.sin(a), math.cos(a), 0)) * size * 0.2
        s.face([base - w * 0.5, base + w * 0.5, base + d * size], PLANT, RED if i % 2 else ORANGE)
        s.face([base + w * 0.5, base - w * 0.5, base + d * size], PLANT, RED)


def leaf(s, base, angle, size=0.22):
    """One flat leaf, two triangles each side of the midrib, lifted a little at the tip."""
    d = Vector((math.cos(angle), math.sin(angle), 0.25)).normalized()
    side = Vector((-d.y, d.x, 0)).normalized() * size * 0.32
    mid, tip = base + d * size * 0.5, base + d * size
    colour = rng.choice(LEAVES)
    s.face([base, mid - side, tip], PLANT, colour)
    s.face([base, tip, mid + side], PLANT, colour)


# Cross: the first limb lies along one diagonal. The second has fallen across it in two halves, so the
# mark can drop in piece by piece: each half rests on the first at the middle and on the moss at its end.
cross = node("cross", None)
R = 0.23
HALF = {"": 1.3, "_b": 1.26, "_c": 1.32}[V]
a0 = math.radians(45 + rng.uniform(-4, 4))
d0 = Vector((math.cos(a0), math.sin(a0), 0))
s = Shape()
p, q = -d0 * HALF + Vector((0, 0, R)), d0 * HALF + Vector((0, 0, R))
limb(s, p, q, R + 0.03, R - 0.03)
leaf(s, q - d0 * 0.3 + Vector((0, 0, R * 0.8)), a0 + 0.9, 0.36)
leaf(s, q - d0 * 0.3 + Vector((0, 0, R * 0.8)), a0 - 0.6, 0.3)
node("piece_0", cross, s.mesh("cross0"))
a1 = math.radians(135 + rng.uniform(-4, 4))
d1 = Vector((math.cos(a1), math.sin(a1), 0))
for i, sign in enumerate((1, -1)):
    s = Shape()
    outer = d1 * sign * HALF + Vector((0, 0, R - 0.02))
    inner = d1 * sign * -0.02 + Vector((0, 0, R * 2.55))
    limb(s, outer, inner, R + (0.02 if i else -0.02), R, 3)
    wrap(s, outer, inner, 0.8 - 0.1 * i, R + 0.01, n=7)
    base = outer.lerp(inner, 0.35) + Vector((0, 0, R * 0.8))
    if V == "_c" and i:
        flower(s, base, 0.3)
    else:
        leaf(s, base, a1 + (0.8 if i else 2.4), 0.38)
        leaf(s, base, a1 + (2.3 if i else 0.7), 0.3)
    node(f"piece_{i + 1}", cross, s.mesh(f"cross{i + 1}"))
seam = Shape()  # moss pressed up where the wood lies on it
for i in range(16):
    ang = rng.choice((a0, a0 + math.pi, a1, a1 + math.pi)) + rng.uniform(-0.06, 0.06)
    dist = rng.uniform(0.2, HALF)
    r = rng.uniform(0.08, 0.14)
    disc(seam, (math.cos(ang) * dist, math.sin(ang) * dist, 0.006), r, r * 0.7, SEAM, rng.choice(MOSS), 7, 0.25, rng.randrange(999))
node("seam", cross, seam.mesh("seam"))

# Ring: two pale lianas twisted round each other into a closed coil, in lengths that drop in one by one.
ring = node("ring", None)
COUNT = 6
MID, OFF, THICK = 1.05, 0.125, {"": 0.155, "_b": 0.165, "_c": 0.15}[V]
TWISTS = {"": 6, "_b": 5, "_c": 7}[V]


def strand(which, a):
    turn = TWISTS * a + which * math.pi
    r = MID + math.cos(turn) * OFF
    return Vector((math.cos(a) * r, math.sin(a) * r, THICK + OFF * 0.75 + math.sin(turn) * OFF * 0.75))


for i in range(COUNT):
    s = Shape()
    lo, hi = 2 * math.pi * i / COUNT, 2 * math.pi * (i + 1) / COUNT
    for which in (0, 1):
        steps = 5
        # a hair past each end, so the joints never show daylight
        pts = [strand(which, lo - 0.012 + (hi - lo + 0.024) * k / steps) for k in range(steps + 1)]
        tube(s, pts, [THICK] * (steps + 1), 6, 0.5)
    mid = (lo + hi) / 2 + rng.uniform(-0.2, 0.2)
    base = Vector((math.cos(mid) * MID, math.sin(mid) * MID, THICK * 2 + OFF))
    if V == "_c" and i % 2 == 0:
        flower(s, base, 0.27)
    elif i % 2 == 0 or V == "_b":
        for k in range(3):
            leaf(s, base, mid + (k - 1) * 1.1 + rng.uniform(-0.3, 0.3), rng.uniform(0.26, 0.36))
    node(f"piece_{i}", ring, s.mesh(f"ring{i}"))
seam = Shape()
for i in range(COUNT * 2):  # moss along the foot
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
