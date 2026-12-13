"""Build the pine wood's cross and ring to docs/import-format.md.

    Blender -b -P art/scripts/pine_wood_marks.py

Writes art/pine_wood/pine_wood_marks.blend, assets/art/pine_wood/pine_wood_marks.glb and
the preview art/pine_wood/marks/preview/pine_wood_marks_3d.png. Cross: barked logs.
Ring: short log rounds. Both are plain pine, with the land's painted bark; shape alone tells them apart.
"""
import json, math, os, random, re, struct
import bpy
from mathutils import Matrix, Vector

repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(7)


def linear(hexcode):
    return tuple((((int(hexcode[i:i + 2], 16) / 255) + 0.055) / 1.055) ** 2.4 for i in (0, 2, 4))


# Pine bark (multiplied onto the painted bark texture) and pale cut wood.
BARK, END, CORE = linear("c98a5c"), linear("d9b684"), linear("a9794a")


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


# The bark texture, multiplied by the vertex colour.
BARKED = material("bark-vcol", True)
nodes, link = BARKED.node_tree.nodes, BARKED.node_tree.links.new
picture = nodes.new("ShaderNodeTexImage")
picture.image = bpy.data.images.load(os.path.join(repo, "art/pine_wood/textures/bark.png"))
mix = nodes.new("ShaderNodeMix")
mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
mix.inputs["Factor"].default_value = 1
link(picture.outputs["Color"], mix.inputs["A"])
link(nodes["Color Attribute" if "Color Attribute" in nodes else "Vertex Color"].outputs["Color"], mix.inputs["B"])
link(mix.outputs["Result"], nodes["Principled BSDF"].inputs["Base Color"])


def add(name, parent, verts, faces, colours, mat, at=(0, 0, 0), bark=None):
    """bark: (number of faces that are bark, their UVs, per face)."""
    """faces index into verts; colours is one colour per face."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    if colours:
        col = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for f, rgb in zip(mesh.polygons, colours):
            for li in f.loop_indices:
                col.data[li].color = (*rgb, 1)
    mesh.materials.append(mat)
    if bark:
        mesh.materials.append(BARKED)
        uv = mesh.uv_layers.new().data
        for f, corners in zip(mesh.polygons, bark):
            f.material_index = 1
            for li, at_uv in zip(f.loop_indices, corners):
                uv[li].uv = at_uv
    o = bpy.data.objects.new(name, mesh)
    o.location, o.parent = at, parent
    scene.collection.objects.link(o)
    return o


def shade(rgb, spread=0.16):
    k = 1 + rng.uniform(-spread, spread)
    return tuple(c * k for c in rgb)


def cylinder(n, sections, radius, bark, end, core, wobble=0.05):
    """A barked cylinder along +X through the given x positions, with two ringed ends."""
    verts, faces, colours = [], [], []
    for x in sections:
        for i in range(n):
            a = 2 * math.pi * (i + 0.5) / n
            r = radius * (1 + rng.uniform(-wobble, wobble))
            verts.append((x, r * math.cos(a), r * math.sin(a)))
    for s in range(len(sections) - 1):
        for i in range(n):
            a, b = s * n + i, s * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
            colours.append(shade(bark, 0.16))
    for s, x, order in ((0, sections[0], -1), (len(sections) - 1, sections[-1], 1)):
        inner = len(verts)
        for i in range(n):
            y, z = verts[s * n + i][1:]
            verts.append((x + order * 0.012, y * 0.55, z * 0.55))
        mid = len(verts)
        verts.append((x + order * 0.015, 0, 0))
        for i in range(n):
            j = (i + 1) % n
            quad = (s * n + i, s * n + j, inner + j, inner + i)
            tri = (inner + i, inner + j, mid)
            faces.extend([quad if order > 0 else quad[::-1], tri if order > 0 else tri[::-1]])
            colours.extend([end, core])
    return verts, faces, colours


def bark_uvs(n, sections):
    out = []
    for s in range(len(sections) - 1):
        v0, v1 = ((x - sections[0]) / 0.9 for x in sections[s:s + 2])
        for i in range(n):
            u0, u1 = 2 * i / n, 2 * (i + 1) / n
            out.append([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    return out


def root(name):
    e = bpy.data.objects.new(name, None)
    scene.collection.objects.link(e)
    return e


# Cross: a short centre log crossing, then four arm logs, centre first. Each pivot is at its base centre.
cross = root("cross")
R = 0.2
bars = []  # (angle, inner end, outer end, lift): one bar rides over the other at the centre
for angle in (45, 135, 225, 315):
    bars.append((math.radians(angle), 0.36, 1.45, 0.0))


def log_piece(name, angle, x0, x1, lift):
    mid, length = (x0 + x1) / 2, x1 - x0
    v, f, c = cylinder(10, [-length / 2, 0, length / 2], R, BARK, END, CORE)
    turn = Matrix.Rotation(angle, 3, "Z")
    v = [tuple(turn @ Vector(p) + Vector((0, 0, R + lift))) for p in v]
    add(name, cross, v, f, c, WOOD, at=(mid * math.cos(angle), mid * math.sin(angle), 0),
        bark=bark_uvs(10, [-length / 2, 0, length / 2]))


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
    v, f, c = cylinder(9, [0, height], 0.22, BARK, END, CORE)
    stand = Matrix.Rotation(-math.pi / 2, 3, "Y")  # +X up
    spin = Matrix.Rotation(rng.uniform(0, 6.28), 3, "Z")
    v = [tuple(spin @ stand @ Vector(p)) for p in v]
    zs = min(p[2] for p in v)
    v = [(p[0], p[1], p[2] - zs) for p in v]
    add(f"piece_{i}", ring, v, f, c, WOOD, at=(RADIUS * math.cos(a), RADIUS * math.sin(a), 0),
        bark=bark_uvs(9, [0, height]))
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

blend = os.path.join(repo, "art/pine_wood/pine_wood_marks.blend")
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
    scene.render.filepath = os.path.join(repo, f"art/pine_wood/marks/preview/pine_wood_marks_{name}.png")
    bpy.ops.render.render(write_still=True)
