"""Build the cliff falls cross and ring to docs/import-format.md.

    Blender -b -P art/lands/cliff_falls/scripts/cliff_falls_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick
from; each uses its own slate picture (textures/slate, slate_b, slate_c). Natural slate colours only.
Cross: two long split slabs, the second laid across the first. Ring: flat slates stacked two
and three high into a low drystone circle, moss and ferns in the joints. Shape alone tells them apart.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, disc, linear, material  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/cliff_falls")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 13, "_b": 29, "_c": 41}[V])

STONE = material(f"slate{V}", os.path.join(art, f"textures/slate{V}.png"))
SEAM = material("seam")
MOSS = [linear((96, 128, 58)), linear((122, 146, 70)), linear((78, 108, 52))]


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def slate(s, length, width, thick, turn, ragged=0.03, n=6):
    """One split slab, its base at z 0: slate face on top and bottom, the layered edge on the
    sides. The long edges are ragged, as split slate is."""
    # n: points along each long edge
    left, right = [], []
    for k in range(n + 1):
        x = -length / 2 + length * k / n
        end = k in (0, n)
        left.append(Vector((x, -width / 2 + (0 if end else rng.uniform(-ragged, ragged)), 0)))
        right.append(Vector((x, width / 2 + (0 if end else rng.uniform(-ragged, ragged)), 0)))
    up = Vector((0, 0, thick))
    t = lambda p: turn @ p
    for k in range(n):
        u0, u1 = k / n, (k + 1) / n
        a, b, c, d = left[k], left[k + 1], right[k + 1], right[k]
        s.face([t(a + up), t(b + up), t(c + up), t(d + up)], STONE, (1, 1, 1), [(u0, 0.27), (u1, 0.27), (u1, 0.98), (u0, 0.98)])
        s.face([t(d), t(c), t(b), t(a)], STONE, (0.6, 0.6, 0.6), [(u0, 0.98), (u1, 0.98), (u1, 0.27), (u0, 0.27)])
        for p, q in ((a, b), (c, d)):  # the long split edges
            s.face([t(p), t(q), t(q + up), t(p + up)], STONE, (1, 1, 1), [(u0, 0.01), (u1, 0.01), (u1, 0.24), (u0, 0.24)])
    for p, q in ((right[0], left[0]), (left[n], right[n])):  # the ends
        s.face([t(p), t(q), t(q + up), t(p + up)], STONE, (1, 1, 1), [(0, 0.01), (0.12, 0.01), (0.12, 0.24), (0, 0.24)])


# Cross: the lower slab rises first, then the upper is laid across it.
cross = node("cross", None)
for i, (angle, z, tilt) in enumerate(((45, 0.0, 0.0), (135, 0.13, 3.5))):
    s = Shape()
    a = math.radians(angle + rng.uniform(-3, 3))
    turn = Matrix.Rotation(a, 3, "Z") @ Matrix.Rotation(math.radians(tilt), 3, "Y")
    slate(s, rng.uniform(2.75, 2.9), rng.uniform(0.5, 0.58), 0.12, turn)
    node(f"piece_{i}", cross, s.mesh(f"cross{i}"), (0, 0, z))
seam = Shape()  # moss and a little earth where the slabs meet the turf
for i in range(14):
    a = math.radians(rng.choice((45, 135, 225, 315))) + rng.uniform(-0.05, 0.05)
    d = rng.uniform(0.2, 1.3)
    r = rng.uniform(0.08, 0.14)
    disc(seam, (math.cos(a) * d, math.sin(a) * d, 0.006), r, r * 0.7, SEAM, rng.choice(MOSS), 7, 0.25, rng.randrange(999))
node("seam", cross, seam.mesh("seam"))

# Ring: a low drystone circle. Each piece is a little stack of flat slates, the
# biggest laid on top as a capstone overhanging a touch, each turned a little.
ring = node("ring", None)
COUNT = {"": 12, "_b": 13, "_c": 11}[V]
for i in range(COUNT):
    a = math.pi / 2 - 2 * math.pi * i / COUNT + rng.uniform(-0.04, 0.04)
    s = Shape()
    z = 0.0
    layers = 4 if rng.random() < 0.55 else 3
    for k in range(layers):
        cap = k == layers - 1
        start = len(s.verts)
        w = 2 * math.pi * 1.18 / COUNT * (rng.uniform(1.05, 1.15) if cap else rng.uniform(0.85, 1.0))
        d = rng.uniform(0.5, 0.58) if cap else rng.uniform(0.4, 0.5)
        t = rng.uniform(0.08, 0.11)
        turn = Matrix.Rotation(a + math.pi / 2 + math.radians(rng.uniform(-10, 10)), 3, "Z") @ \
            Matrix.Rotation(math.radians(rng.uniform(-4, 4)), 3, "X")
        slate(s, w, d, t, turn, ragged=0.025, n=3)
        jx, jy = rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04)
        s.verts[start:] = [(x + jx, y + jy, zz + z) for x, y, zz in s.verts[start:]]
        z += t * 0.95
    node(f"piece_{i}", ring, s.mesh(f"ring{i}"), (1.18 * math.cos(a), 1.18 * math.sin(a), 0))
seam = Shape()
for i in range(COUNT * 2):  # moss in the joints and along the foot
    a = 2 * math.pi * (i + 0.5) / (COUNT * 2)
    r = rng.uniform(0.1, 0.15)
    disc(seam, (1.18 * math.cos(a), 1.18 * math.sin(a), 0.006), r, r * 0.8, SEAM, rng.choice(MOSS), 7, 0.25, rng.randrange(999))
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/cliff_falls"), exist_ok=True)
blend = os.path.join(art, f"models/cliff_falls_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/cliff_falls/cliff_falls_marks{V}.glb")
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
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.56, 0.32, 1)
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
    scene.render.resolution_x, scene.render.resolution_y = 1200, 700
    scene.render.image_settings.file_format = "JPEG"
    scene.render.filepath = os.path.join(art, f"renders/cliff_falls_marks{V}.jpg")
    bpy.ops.render.render(write_still=True)
