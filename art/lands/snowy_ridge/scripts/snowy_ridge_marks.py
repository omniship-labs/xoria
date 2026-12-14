"""Build the snowy ridge's cross and ring to docs/import-format.md.

    Blender -b -P art/lands/snowy_ridge/scripts/snowy_ridge_marks.py

VARIANT=_b or VARIANT=_c builds the other two looks, with the same node names, for the game to pick from.
Cross: two bars of clear ice lying crosswise, cracks spreading under them. Ring: a round hole broken
through the pane, dark water inside, snow-capped cut blocks round it. Shape alone tells them apart.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parent))
from kit import Shape, blob, box, linear, material  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/snowy_ridge")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
V = os.environ.get("VARIANT", "")
rng = random.Random({"": 11, "_b": 23, "_c": 37}[V])

ICEMAT, SEAM = material("ice-vcol"), material("seam")
ICE = (linear((128, 196, 232)), linear((150, 208, 236)), linear((112, 180, 224)))[("", "_b", "_c").index(V)]
ICE_PALE, SNOW, SNOW_SHADE = linear((206, 234, 248)), linear((248, 250, 253)), linear((214, 226, 244))
WATER, WATER_DEEP = linear((36, 82, 118)), linear((18, 48, 80))
CRACK = linear((246, 251, 255))


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def crack(s, start, angle, length, width, z):
    p = Vector((start[0], start[1], z))
    steps = max(2, int(length / 0.18))
    for i in range(steps):
        angle += rng.uniform(-0.5, 0.5)
        q = p + Vector((math.cos(angle), math.sin(angle), 0)) * (length / steps)
        side = Vector((-math.sin(angle), math.cos(angle), 0))
        w0, w1 = width * (1 - i / steps), width * (1 - (i + 1) / steps)
        s.face([p - side * w0, q - side * w1, q + side * w1, p + side * w0], SEAM, CRACK)
        p = q


# Cross: the lower bar rises first, then the upper is laid across it.
cross = node("cross", None)


def bar(name, angle, z, tilt):
    s = Shape()
    length, w, h = 2.85, 0.34, 0.26
    turn = Matrix.Rotation(angle, 3, "Z") @ Matrix.Rotation(tilt, 3, "Y")
    box(s, (0, 0, h / 2), (length, w, h), ICEMAT, ICE, jitter=0.018, rng=rng)
    for _ in range(5):  # trapped cracks and chips on the top face
        x = rng.uniform(-length / 2 + 0.2, length / 2 - 0.2)
        y = rng.uniform(-w / 3, w / 3)
        dx, dy = rng.uniform(0.1, 0.35), rng.uniform(-0.09, 0.09)
        s.face([(x, y, h + 0.02), (x + dx, y + dy, h + 0.02), (x + dx * 0.6, y + dy + 0.025, h + 0.02)], ICEMAT, ICE_PALE)
    for x in (-length / 2 + 0.16, length / 2 - 0.3):  # snow lying on the ends
        blob(s, (x + rng.uniform(-0.06, 0.1), rng.uniform(-0.05, 0.05), h - 0.03), 0.11, ICEMAT, SNOW, 0.45,
             seed=rng.randrange(999), rough=0.2)
    s.verts = [tuple(turn @ Vector(v)) for v in s.verts]
    base = min(v[2] for v in s.verts)
    s.verts = [(v[0], v[1], v[2] - base) for v in s.verts]
    node(name, cross, s.mesh(name), (0, 0, z))


bar("piece_0", math.radians(45), 0.02, 0.0)
bar("piece_1", math.radians(135), 0.21, math.radians(5))
seam = Shape()
for i in range(9):
    a = 2 * math.pi * i / 9 + rng.uniform(-0.25, 0.25)
    crack(seam, (0.15 * math.cos(a), 0.15 * math.sin(a)), a, rng.uniform(0.8, 1.3), 0.035, 0.015)
node("seam", cross, seam.mesh("seam"))

# Ring: the hole in the ice (the seam), and the cut blocks standing round it.
ring = node("ring", None)
hole = Shape()
N = 24
rim = [1.02 * (1 + rng.uniform(-0.09, 0.06)) for _ in range(N)]


def at(i, k, z):
    a = 2 * math.pi * (i % N) / N
    return Vector((math.cos(a) * rim[i % N] * k, math.sin(a) * rim[i % N] * k, z))


for i in range(N):
    hole.face([Vector((0, 0, 0.012)), at(i, 0.66, 0.012), at(i + 1, 0.66, 0.012)], SEAM, WATER_DEEP)
    hole.face([at(i, 0.66, 0.012), at(i, 0.92, 0.012), at(i + 1, 0.92, 0.012), at(i + 1, 0.66, 0.012)], SEAM, WATER)
    hole.face([at(i, 0.92, 0.014), at(i, 1.04, 0.05), at(i + 1, 1.04, 0.05), at(i + 1, 0.92, 0.014)], SEAM, ICE_PALE)
for i in range(8):
    a = 2 * math.pi * i / 8 + rng.uniform(-0.3, 0.3)
    crack(hole, (1.05 * math.cos(a), 1.05 * math.sin(a)), a, rng.uniform(0.35, 0.55), 0.03, 0.016)
node("seam", ring, hole.mesh("seam"))
BLOCKS = 11
for i in range(BLOCKS):
    a = math.pi / 2 - 2 * math.pi * i / BLOCKS + rng.uniform(-0.05, 0.05)
    s = Shape()
    turn = Matrix.Rotation(a + math.pi / 2 + rng.uniform(-0.15, 0.15), 3, "Z")
    h = rng.uniform(0.2, 0.3)
    box(s, (0, 0, h / 2), (0.44, 0.3, h), ICEMAT, ICE, turn, 0.04, rng)
    blob(s, (0, 0, h - 0.05), 0.17, ICEMAT, SNOW, 0.55, seed=rng.randrange(999), rough=0.25)
    node(f"piece_{i}", ring, s.mesh(f"piece{i}"), (1.22 * math.cos(a), 1.22 * math.sin(a), 0))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

blend = os.path.join(art, f"models/snowy_ridge_marks{V}.blend")
glb = os.path.join(repo, f"assets/art/snowy_ridge/snowy_ridge_marks{V}.glb")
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
