"""Build the standing stones cross and ring to docs/import-format.md.

    Blender -b -P art/lands/standing_stones/scripts/standing_stones_marks.py

One look, stone (decision, 22 Dec; a second look in heather was dropped). Natural colours only, no
glow; shape alone tells cross from ring. As in ss-piece-cross-stone_s103 and ss-piece-ring-stone_s103:
the cross is two long straight flat-topped stones, one lying across the other, carved in old runes
IXEN and XORIA (see standing_stones_runes.py); the ring is a tiny stone circle of eight short stones
standing on edge.
"""
import json, math, os, random, re, struct, sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

here = Path(__file__).resolve()
sys.path.insert(0, str(here.parents[2] / "snowy_ridge/scripts"))
from kit import Shape, blob, disc, linear  # noqa: E402

repo = str(next(p for p in here.parents if (p / "project.godot").exists()))
art = os.path.join(repo, "art/lands/standing_stones")
tex = os.path.join(art, "textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(89)


def material(name, picture=None, cutout=False, culling=True):
    """The picture tinted by the vertex colours (a name ending -vcol tells the game to use them),
    or vertex colours alone."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = culling
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    a = n.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    colour = a.outputs["Color"]
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(tex, picture))
        mix = n.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs["Factor"].default_value = 1
        link(t.outputs["Color"], mix.inputs["A"])
        link(colour, mix.inputs["B"])
        colour = mix.outputs["Result"]
        if cutout:
            clip = n.new("ShaderNodeMath")
            clip.operation = "GREATER_THAN"
            clip.inputs[1].default_value = 0.5
            link(t.outputs["Alpha"], clip.inputs[0])
            link(clip.outputs[0], bsdf.inputs["Alpha"])
    link(colour, bsdf.inputs["Base Color"])
    return m


STONE = material("mark-stone-vcol", "stone.png", culling=False)
RUNE = material("mark-runes-vcol", "mark_runes.png", cutout=True)  # carved signs, dark, never lit
SEAM = material("seam")
TURF = [linear((96, 120, 62)), linear((112, 132, 70)), linear((84, 106, 56))]


def node(name, parent, mesh=None, at=(0, 0, 0)):
    o = bpy.data.objects.new(name, mesh)
    o.parent, o.location = parent, at
    scene.collection.objects.link(o)
    return o


def slab_stone(s, a, b, wide, deep, n=8, runes=True, taper_k=0.18, rough=(0.9, 1.08), row=0):
    """A long rough stone lying from a to b: an 8-sided tapered prism with rounded ends, the stone
    picture wrapped round it, and a line of carved runes along its flat top (the same signs as on the
    land's standing stones, cut dark into the stone, not lit)."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = Vector((0, 0, 1)).cross(z)
    x = x.normalized() if x.length > 0.01 else Vector((1, 0, 0))  # a standing stone: wide along x
    y = z.cross(x)  # up for a lying stone
    length = (b - a).length
    rings_t = [0.0, 0.06, 0.25, 0.5, 0.75, 0.94, 1.0]
    rings = []
    for t in rings_t:
        end = 0.55 if t in (0.0, 1.0) else 1.0
        taper = (1 - taper_k * t) * end
        c = a + z * length * t
        rings.append([c + (x * math.cos(2 * math.pi * (i + 0.5) / n) * wide * 0.5
                           + y * math.sin(2 * math.pi * (i + 0.5) / n) * deep * 0.5) * taper * rng.uniform(*rough)
                      for i in range(n)])
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            up = math.sin(2 * math.pi * (i + 1) / n)
            shade = (0.64 + 0.2 * max(0.0, up)) * rng.uniform(0.92, 1.04)
            s.face([rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j]], STONE, (shade, shade, shade * 0.97),
                   [(i / n, rings_t[k] * length / 1.2), (i / n, rings_t[k + 1] * length / 1.2),
                    ((i + 1) / n, rings_t[k + 1] * length / 1.2), ((i + 1) / n, rings_t[k] * length / 1.2)])
    for ring_, outward in ((rings[0], -z), (rings[-1], z)):
        c = sum(ring_, Vector()) / n
        for i in range(n):
            tri = [c, ring_[i], ring_[(i + 1) % n]]
            if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(outward) < 0:
                tri = tri[::-1]
            s.face(tri, STONE, (0.6, 0.6, 0.58), [(0.5, 0.5), (0, 0), (1, 0)])
    if runes:  # the carved line of signs, following the top face as the stone tapers
        top_h = deep * 0.5 * math.sin(math.radians(67.5)) * rough[1] + 0.004
        half_w = wide * 0.5 * math.cos(math.radians(67.5)) * 1.1
        steps = 8
        for k in range(steps):
            t0, t1 = 0.1 + 0.8 * k / steps, 0.1 + 0.8 * (k + 1) / steps
            q = []
            for t, side in ((t0, -1), (t1, -1), (t1, 1), (t0, 1)):
                taper = 1 - taper_k * t
                q.append(a + z * length * t + y * top_h * taper + x * side * half_w * taper)
            v0, v1 = (0.5, 1.0) if row == 0 else (0.0, 0.5)  # its row of mark_runes.png: IXEN, then XORIA
            uv = [(k / steps, v0), ((k + 1) / steps, v0), ((k + 1) / steps, v1), (k / steps, v1)]  # signs upright across the top
            if (q[1] - q[0]).cross(q[3] - q[0]).dot(y) < 0:
                q, uv = q[::-1], uv[::-1]
            s.face(q, RUNE, linear((54, 40, 46)), uv)

def ground_seam(s, pts, colours):
    for (x, y) in pts:
        r = rng.uniform(0.08, 0.14)
        disc(s, (x, y, 0.006), r, r * 0.7, SEAM, rng.choice(colours), 7, 0.25, rng.randrange(999))


cross = node("cross", None)
ring = node("ring", None)
HALF = 1.3
a0, a1 = math.radians(45 + rng.uniform(-4, 4)), math.radians(135 + rng.uniform(-4, 4))
d0, d1 = Vector((math.cos(a0), math.sin(a0), 0)), Vector((math.cos(a1), math.sin(a1), 0))
# Cross: as in its painted piece (ss-piece-cross-stone_s103), two long straight stones with flat
# tops, runes cut along each. The first lies on the ground along one diagonal; the second lies
# straight across it, its ends held up on small stones wedged under them.
DEEP, WIDE = 0.28, 0.46
lift = DEEP * 0.5 * 0.94
s = Shape()
slab_stone(s, -d0 * HALF + Vector((0, 0, lift)), d0 * HALF + Vector((0, 0, lift)), WIDE, DEEP,
           taper_k=0.05, rough=(0.97, 1.03))
node("piece_0", cross, s.mesh("cross0"))
s = Shape()
over = 2 * lift + DEEP * 0.5 * 0.9
slab_stone(s, d1 * HALF + Vector((0, 0, over)), -d1 * HALF + Vector((0, 0, over)), WIDE * 0.95, DEEP,
           taper_k=0.05, rough=(0.97, 1.03), row=1)
for sign in (1, -1):  # the wedged stones under its ends
    c = d1 * sign * (HALF - 0.3)
    blob(s, (c.x, c.y, lift * 1.05), 0.17, STONE, (0.62, 0.62, 0.6), 0.85, seed=300 + sign, rough=0.25)
node("piece_1", cross, s.mesh("cross1"))
seam = Shape()
ground_seam(seam, [tuple(d * rng.uniform(0.3, HALF)) [:2] for d in (d0, -d0, d1, -d1) for _ in range(4)], TURF)
node("seam", cross, seam.mesh("seam"))
# Ring: eight short stones standing in a circle, each a little different, the middle open.
COUNT, R = 8, 1.05
for i in range(COUNT):
    ang = 2 * math.pi * i / COUNT + math.pi / 2 + rng.uniform(-0.06, 0.06)
    c = Vector((math.cos(ang) * R, math.sin(ang) * R, 0))
    tall = rng.uniform(0.42, 0.6)
    s = Shape()
    slab_stone(s, c - Vector((0, 0, 0.06)), c + Vector((0, 0, tall)), 0.36, 0.24, runes=False)
    # turn it so its broad face looks to the middle, with a slight lean
    turn = Matrix.Rotation(rng.uniform(-0.12, 0.12), 3, "X") @ Matrix.Rotation(ang + math.pi / 2, 3, "Z")
    s.verts = [tuple(c + turn @ (Vector(v) - c)) for v in s.verts]
    node(f"piece_{i}", ring, s.mesh(f"ring{i}"))
seam = Shape()
ground_seam(seam, [(math.cos(2 * math.pi * k / 16) * R, math.sin(2 * math.pi * k / 16) * R) for k in range(16)], TURF)
node("seam", ring, seam.mesh("seam"))

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

os.makedirs(os.path.join(art, "models"), exist_ok=True)
os.makedirs(os.path.join(repo, "assets/art/standing_stones"), exist_ok=True)
blend = os.path.join(art, "models/standing_stones_marks.blend")
glb = os.path.join(repo, "assets/art/standing_stones/standing_stones_marks.glb")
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
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.72, 0.71, 0.68, 1)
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
    scene.render.filepath = os.path.join(art, "renders/standing_stones_marks.jpg")
    bpy.ops.render.render(write_still=True)
