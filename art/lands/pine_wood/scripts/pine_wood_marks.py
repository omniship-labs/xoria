"""Build the pine wood's cross and ring to docs/import-format.md.

    Blender -b -P art/lands/pine_wood/scripts/pine_wood_marks.py

Writes art/lands/pine_wood/models/pine_wood_marks.blend, assets/art/pine_wood/pine_wood_marks.glb and
the preview art/lands/pine_wood/renders/pine_wood_marks_3d.png. Cross: barked logs.
Ring: short log rounds. They are textured from the approved log and round pictures; shape alone tells them apart.
"""
import json, math, os, random, re, struct
import bpy
from mathutils import Matrix, Vector

repo = next(p for p in map(str, __import__("pathlib").Path(__file__).resolve().parents) if os.path.exists(os.path.join(p, "project.godot")))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(7)


def linear(hexcode):
    return tuple((((int(hexcode[i:i + 2], 16) / 255) + 0.055) / 1.055) ** 2.4 for i in (0, 2, 4))




def material(name, vertex_colours):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    if vertex_colours:
        a = m.node_tree.nodes.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        m.node_tree.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)
    return m


WOOD, SEAM = material("wood-vcol", True), material("seam", False)
SEAM.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*linear("96784c"), 1)  # twine


def textured(name, picture_name):
    """An atlas cut from an approved picture: bark on the left three quarters, the cut end top right."""
    m = material(name, True)
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    picture = nodes.new("ShaderNodeTexImage")
    picture.image = bpy.data.images.load(os.path.join(repo, "art/lands/pine_wood/textures", picture_name))
    mix = nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs["Factor"].default_value = 1
    link(picture.outputs["Color"], mix.inputs["A"])
    link(next(n for n in nodes if n.type == "VERTEX_COLOR").outputs["Color"], mix.inputs["B"])
    link(mix.outputs["Result"], nodes["Principled BSDF"].inputs["Base Color"])
    return m


LOG, ROUND = textured("log-vcol", "log.png"), textured("round-vcol", "round.png")


def add(name, parent, verts, faces, colours, mat, at=(0, 0, 0), uvs=None):
    """faces index into verts; colours is one colour per face; uvs one list of corners per face."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    if colours:
        col = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for f, rgb in zip(mesh.polygons, colours):
            for li in f.loop_indices:
                col.data[li].color = (*rgb, 1)
    if uvs:
        layer = mesh.uv_layers.new().data
        for f, corners in zip(mesh.polygons, uvs):
            for li, at_uv in zip(f.loop_indices, corners):
                layer[li].uv = at_uv
    mesh.materials.append(mat)
    o = bpy.data.objects.new(name, mesh)
    o.location, o.parent = at, parent
    scene.collection.objects.link(o)
    return o


def shade(rgb, spread):
    k = 1 + rng.uniform(-spread, spread)
    return tuple(c * k for c in rgb)


def end_uv(c, s):
    """A point on the painted cut end; c and s run from -1 to 1."""
    return (0.875 + 0.122 * c, 0.75 + 0.244 * s)


def log_shape(n, sections, radius, v_from=0.0, v_to=1.0, wobble=0.05):
    """A log along +X through the given x positions, with both cut ends."""
    verts, faces, uvs = [], [], []
    for x in sections:
        for i in range(n):
            a = 2 * math.pi * (i + 0.5) / n
            r = radius * (1 + rng.uniform(-wobble, wobble))
            verts.append((x, r * math.cos(a), r * math.sin(a)))
    span = sections[-1] - sections[0]
    spin = rng.uniform(0, 6.28)  # turn each cut end, so the cracks do not all line up
    for k in range(len(sections) - 1):
        va, vb = (v_from + (v_to - v_from) * (x - sections[0]) / span for x in sections[k:k + 2])
        for i in range(n):
            a, b = k * n + i, k * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
            u0, u1 = 0.75 * i / n, 0.75 * (i + 1) / n
            uvs.append([(u0, va), (u1, va), (u1, vb), (u0, vb)])
    for k, x, order in ((0, sections[0], -1), (len(sections) - 1, sections[-1], 1)):
        mid = len(verts)
        verts.append((x + order * 0.012, 0, 0))
        for i in range(n):
            j = (i + 1) % n
            a0, a1 = 2 * math.pi * (i + 0.5) / n, 2 * math.pi * (i + 1.5) / n
            tri = [(k * n + i, end_uv(math.cos(a0 + spin), math.sin(a0 + spin))),
                   (k * n + j, end_uv(math.cos(a1 + spin), math.sin(a1 + spin))),
                   (mid, end_uv(0, 0))]
            if order < 0:
                tri.reverse()
            faces.append(tuple(v for v, _ in tri))
            uvs.append([u for _, u in tri])
    return verts, faces, uvs


def round_shape(height, radius, turn, n=12):
    """A stump round standing on +Z: ridged bark, a flared foot and the ringed cut top."""
    verts, faces, uvs = [], [], []
    ridge = [1 + (0.05 if i % 2 else -0.04) + rng.uniform(-0.02, 0.02) for i in range(n)]
    for z, flare, lean in ((0.0, 1.16, 1.0), (height * 0.3, 1.0, 1.0), (height, 0.97, 0.4)):
        for i in range(n):
            a = turn + 2 * math.pi * i / n
            r = radius * flare * (1 + (ridge[i] - 1) * lean)
            verts.append((r * math.cos(a), r * math.sin(a), z))
    for band, (v0, v1) in enumerate(((0.0, 0.3), (0.3, 1.0))):
        for i in range(n):
            a, b = band * n + i, band * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
            u0, u1 = 0.75 * i / n, 0.75 * (i + 1) / n
            uvs.append([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    mid = len(verts)
    verts.append((0, 0, height + 0.008))
    spin = rng.uniform(0, 6.28)
    for i in range(n):
        a0, a1 = spin + 2 * math.pi * i / n, spin + 2 * math.pi * (i + 1) / n
        faces.append((2 * n + i, 2 * n + (i + 1) % n, mid))
        uvs.append([end_uv(math.cos(a0), math.sin(a0)), end_uv(math.cos(a1), math.sin(a1)), end_uv(0, 0)])
    return verts, faces, uvs


def stub(shape, base, direction, radius, length, n=6):
    """A sawn-off branch: a short tapered peg with a cut end."""
    verts, faces, uvs = shape
    z = Vector(direction).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    first = len(verts)
    for d, r in ((0.0, radius * 1.3), (length, radius)):
        for i in range(n):
            a = 2 * math.pi * i / n
            verts.append(tuple(Vector(base) + z * d + (x * math.cos(a) + y * math.sin(a)) * r))
    for i in range(n):
        j = (i + 1) % n
        faces.append((first + i, first + j, first + n + j, first + n + i))
        uvs.append([(0.1 + 0.03 * i, 0.1), (0.13 + 0.03 * i, 0.1), (0.13 + 0.03 * i, 0.25), (0.1 + 0.03 * i, 0.25)])
    faces.append(tuple(first + n + i for i in range(n)))
    uvs.append([end_uv(math.cos(2 * math.pi * i / n), math.sin(2 * math.pi * i / n)) for i in range(n)])


def root(name):
    e = bpy.data.objects.new(name, None)
    scene.collection.objects.link(e)
    return e


# Cross: a short centre log crossing, then four arm logs, centre first. Each pivot is at its base centre.
cross = root("cross")
R = 0.2
bars = []  # (angle, inner end, outer end, lift): one bar rides over the other at the centre
for angle in (45, 135, 225, 315):
    bars.append((math.radians(angle), 0.3 if angle in (45, 225) else 0.19, 1.45, 0.0))  # flush, so it reads as two whole logs


def log_piece(name, angle, x0, x1, lift):
    mid, length = (x0 + x1) / 2, x1 - x0
    shape = log_shape(10, [-length / 2, 0, length / 2], R, 0.0, min(1.0, length / 1.1))
    if length > 0.8:  # the arms keep their sawn branches, as in the picture
        for along, up, side_ in ((-0.22, 70, 1), (0.2, 35, -1)):
            d = Vector((0.25 * side_, side_ * math.cos(math.radians(up)), math.sin(math.radians(up))))
            stub(shape, (along * length, d.y * R * 0.8, d.z * R * 0.8), d, 0.055, 0.17)
    v, f, uv = shape
    turn = Matrix.Rotation(angle, 3, "Z")
    v = [tuple(turn @ Vector(p) + Vector((0, 0, R + lift))) for p in v]
    add(name, cross, v, f, [shade((1, 1, 1), 0.06) for _ in f], LOG,
        at=(mid * math.cos(angle), mid * math.sin(angle), 0), uvs=uv)


log_piece("piece_0", math.radians(45), -0.3, 0.3, 0.03)
for i, (angle, x0, x1, lift) in enumerate(bars):
    log_piece(f"piece_{i + 1}", angle, x0, x1, lift)


def strip(parent, outline_pairs, z, at=(0, 0, 0)):
    """A flat strip, facing up, from (left, right) point pairs."""
    verts, faces = [], []
    for left, right in outline_pairs:
        verts += [(left[0], left[1], z), (right[0], right[1], z)]
    for k in range(len(outline_pairs) - 1):
        a = 2 * k
        faces.append((a, a + 1, a + 3, a + 2))
    return verts, faces


verts, faces = [], []
for angle in (math.radians(45), math.radians(135)):
    d, s = Vector((math.cos(angle), math.sin(angle))), Vector((-math.sin(angle), math.cos(angle))) * 0.06
    v, f = strip(cross, [(d * t + s, d * t - s) for t in (-1.38, 1.38)], 0.13 + (0.002 if angle > 1 else 0))
    faces += [tuple(i + len(verts) for i in face) for face in f]
    verts += v
add("seam", cross, verts, faces, None, SEAM)

# Ring: sixteen log rounds standing in a closed circle.
ring = root("ring")
N, RADIUS = 16, 1.25
for i in range(N):
    a = math.pi / 2 - 2 * math.pi * i / N
    height = rng.uniform(0.3, 0.38)
    v, f, uv = round_shape(height, 0.215, rng.uniform(0, 6.28))
    add(f"piece_{i}", ring, v, f, [shade((1, 1, 1), 0.06) for _ in f], ROUND,
        at=(RADIUS * math.cos(a), RADIUS * math.sin(a), 0), uvs=uv)
pairs = []
for i in range(49):
    d = Vector((math.cos(2 * math.pi * i / 48), math.sin(2 * math.pi * i / 48)))
    pairs.append((d * (RADIUS - 0.06), d * (RADIUS + 0.06)))
v, f = strip(ring, pairs, 0.2)
add("seam", ring, v, f, None, SEAM)

counts = {}
for r in (cross, ring):
    for o in r.children:
        o.data.calc_loop_triangles()
        counts[f"{r.name}/{o.name.split('.')[0]}"] = len(o.data.loop_triangles)
print("TRIS", counts)

blend = os.path.join(repo, "art/lands/pine_wood/models/pine_wood_marks.blend")
glb = os.path.join(repo, "assets/art/pine_wood/pine_wood_marks.glb")
os.makedirs(os.path.dirname(glb), exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_cameras=False, export_lights=False)

# The format wants piece_0.. and seam under both marks, but Blender and Godot's glTF importer each
# keep names unique across the whole file. Tag every child with its mark here; assets/art/
# marks_post_import.gd takes the tag off again (and orders the pieces) when Godot imports.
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
    f.write(struct.pack("<4sIII4s", b"glTF", 2, 20 + len(text) + len(rest), len(text), b"JSON") + text + rest[0:])

# Preview, from straight above and at a slant, with the two marks side by side.
cross.location.x, ring.location.x = -1.8, 1.8
for o in scene.collection.objects:
    if o.name.startswith("seam"):
        o.hide_render = False
ground = add("ground", None, [(-4, -2.4, 0), (4, -2.4, 0), (4, 2.4, 0), (-4, 2.4, 0)], [(0, 1, 2, 3)],
             [linear("6f7f45")], WOOD)
cam = bpy.data.cameras.new("cam")
cam.type, cam.ortho_scale = "ORTHO", 7.4
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1400, 800
world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.65, 0.75, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color = 3.0, (1.0, 0.92, 0.78)
sun.rotation_euler = (math.radians(40), 0, math.radians(35))
scene.collection.objects.link(sun)
for name, tilt in (("top", 0), ("slant", 45)):
    camera.rotation_euler = (math.radians(tilt), 0, 0)
    camera.location = (0, -10 * math.sin(math.radians(tilt)), 10 * math.cos(math.radians(tilt)))
    scene.render.filepath = os.path.join(repo, f"art/lands/pine_wood/renders/pine_wood_marks_{name}.png")
    bpy.ops.render.render(write_still=True)
