"""Build the pine wood land to docs/import-format.md.

    Blender -b -P art/scripts/pine_wood_land.py

Needs art/pine_wood/textures/ (pine_wood_textures.py). Writes art/pine_wood/pine_wood.blend,
assets/art/pine_wood/pine_wood.glb and previews in art/pine_wood/concept/preview/.
"""
import math, os, random
import bmesh, bpy
from mathutils import Matrix, Vector

repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
tex = os.path.join(repo, "art/pine_wood/textures")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(21)


def linear(rgb):
    return tuple(((c / 255 + 0.055) / 1.055) ** 2.4 for c in rgb)


# Colours sampled from the approved pine picture (piece-pine, seed 101).
BARK, BARK_HIGH = (0.075, 0.048, 0.036), (0.62, 0.23, 0.085)


def material(name, picture=None, vcol=True, cutout=False, culling=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = culling
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    colour = None
    if vcol:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        colour = a.outputs["Color"]
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(tex, picture))
        if colour:
            mix = n.new("ShaderNodeMix")
            mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
            mix.inputs["Factor"].default_value = 1
            link(t.outputs["Color"], mix.inputs["A"])
            link(colour, mix.inputs["B"])
            colour = mix.outputs["Result"]
        else:
            colour = t.outputs["Color"]
        if cutout:
            clip = n.new("ShaderNodeMath")
            clip.operation = "GREATER_THAN"
            clip.inputs[1].default_value = 0.5
            link(t.outputs["Alpha"], clip.inputs[0])
            link(clip.outputs[0], bsdf.inputs["Alpha"])
    link(colour, bsdf.inputs["Base Color"])
    return m


GROUND = material("ground", "ground.png", vcol=False)
TRUNK = material("bark-vcol", "bark.png")
NEEDLES = material("needles-vcol", "needles.png", cutout=True, culling=False)  # seen from both sides
PLAIN = material("plain-vcol")


class Shape:
    """Faces with a material, a colour and a UV per corner, gathered into one mesh."""

    def __init__(self):
        self.verts, self.faces, self.mats, self.cols, self.uvs, self.normals = [], [], [], [], [], []

    def face(self, points, mat, colours, uvs=None, normals=None):
        first = len(self.verts)
        self.verts += [tuple(p) for p in points]
        self.faces.append(tuple(range(first, first + len(points))))
        self.mats.append(mat)
        if not isinstance(colours, list):
            colours = [colours] * len(points)
        self.cols.append(colours)
        self.uvs.append(uvs or [(0, 0)] * len(points))
        self.normals.append(normals)

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        used = list(dict.fromkeys(self.mats))
        for m in used:
            me.materials.append(m)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new().data
        for f, m, cols, uvs in zip(me.polygons, self.mats, self.cols, self.uvs):
            f.material_index = used.index(m)
            for k, li in enumerate(f.loop_indices):
                col.data[li].color = (*cols[k], 1)
                uv[li].uv = uvs[k]
        if any(self.normals):
            me.update()
            auto = [v.normal.copy() for v in me.vertices]
            for f, given in zip(self.faces, self.normals):
                if given:
                    for i, nrm in zip(f, given):
                        auto[i] = nrm
            me.normals_split_custom_set_from_vertices(auto)
        return me


def tube(s, a, b, ra, rb, n, mat, ca, cb, v0=0.0):
    """A tapered tube from a to b."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    ring = lambda c, r: [c + (x * math.cos(t) + y * math.sin(t)) * r
                         for t in (2 * math.pi * i / n for i in range(n))]
    low, high = ring(a, ra), ring(b, rb)
    v1 = v0 + (b - a).length / 2.6
    for i in range(n):
        j = (i + 1) % n
        s.face([low[i], low[j], high[j], high[i]], mat, [ca, ca, cb, cb],
               [(2 * i / n, v0), (2 * (i + 1) / n, v0), (2 * (i + 1) / n, v1), (2 * i / n, v1)])


def pine(seed, clump_count=7, per=44):
    """A Scots pine about 10 m tall: tall trunk, orange high up, flat clumps of painted needle sprigs."""
    r = random.Random(seed)
    s = Shape()
    lean = Vector((r.uniform(-0.25, 0.25), r.uniform(-0.25, 0.25), 0))
    levels = [(0.0, 0.62, BARK), (0.6, 0.36, BARK), (3.2, 0.30, BARK), (5.0, 0.26, BARK_HIGH), (9.4, 0.07, BARK_HIGH)]
    at = lambda z: lean * (z / 9.4) ** 2 + Vector((0, 0, z))
    for (z0, r0, c0), (z1, r1, c1) in zip(levels, levels[1:]):
        tube(s, at(z0), at(z1), r0, r1, 7, TRUNK, c0, c1, z0 / 2.6)
    for i in range(clump_count):
        f = i / (clump_count - 1)
        z = 4.8 + 4.8 * f + r.uniform(-0.25, 0.25)
        a = i * 2.39996 + r.uniform(-0.4, 0.4)
        reach = (1.8 - 1.5 * f) * r.uniform(0.85, 1.1)
        size = (1.75 - 0.45 * f) * r.uniform(0.92, 1.08)
        centre = at(z) + Vector((math.cos(a) * reach, math.sin(a) * reach, 0))
        tube(s, at(z - 1.0), centre + Vector((0, 0, -0.1)), 0.14, 0.04, 3, TRUNK, BARK_HIGH, BARK_HIGH)
        for k in range(per):
            a2 = k * 2.39996 + r.uniform(-0.3, 0.3)
            d = math.sqrt((k + 0.5) / per)
            out = Vector((math.cos(a2), math.sin(a2), 0))
            side = Vector((-out.y, out.x, 0))
            top = 0.5 * size * (1 - d * d)
            h = r.uniform(-0.12, 1.0) * top
            mid = centre + out * size * d * 0.9 + Vector((0, 0, h))
            card = size * r.uniform(0.66, 0.9)
            down = (out + Vector((0, 0, r.uniform(-0.55, 0.05)))).normalized()
            half = (side + Vector((0, 0, r.uniform(-0.25, 0.25)))) * card * 0.5
            base = mid - down * card * 0.5
            pts = [base + half, base - half, base - half + down * card, base + half + down * card]
            tone = max(0.45, min(1.0, 0.6 + 0.45 * max(0, h / (0.5 * size)) + r.uniform(-0.08, 0.1)))
            tint = (tone, tone, tone * 0.82)
            normals = [((p - centre) * 0.8 + Vector((0, 0, size * 0.7))).normalized() for p in pts]
            s.face(pts, NEEDLES, tint, [(1, 1), (0, 1), (0, 0), (1, 0)], normals)
    return s.mesh(f"pine{seed}")


land = None  # no parent: the .glb scene root is the land, with field_N as its own children


def place(name, mesh, at=(0, 0, 0), turn=0.0, scale=(1, 1, 1), parent=land):
    o = bpy.data.objects.new(name, mesh)
    o.location, o.rotation_euler, o.scale, o.parent = at, (0, 0, turn), scale, parent
    scene.collection.objects.link(o)
    return o


centres = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
for i, (x, y) in enumerate(centres):
    e = bpy.data.objects.new(f"field_{i}", None)
    e.location, e.parent = (x, y, 0), land
    scene.collection.objects.link(e)


def clear_of_fields(x, y):
    return min(math.hypot(x - a, y - b) for a, b in centres)


# Ground: flat in every field and along the edges, low mossy humps where lanes cross.
g = Shape()
N = 48


def height(x, y):
    hump = max(0, min(1, (clear_of_fields(x, y) - 1.9) / 0.8))
    edge = max(0, min(1, (6 - max(abs(x), abs(y))) / 0.6))
    return 0.14 * hump * edge * (0.6 + 0.4 * math.sin(x * 2.1) * math.cos(y * 1.7))


for i in range(N):
    for j in range(N):
        pts, uvs = [], []
        for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
            x, y = -6 + 12 * (i + di) / N, -6 + 12 * (j + dj) / N
            pts.append((x, y, height(x, y)))
            uvs.append(((x + 6) / 12, (y + 6) / 12))
        g.face(pts, GROUND, (1, 1, 1), uvs)
ground_mesh = g.mesh("ground")
bm = bmesh.new()
bm.from_mesh(ground_mesh)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bm.to_mesh(ground_mesh)
bm.free()
place("ground", ground_mesh)

# Villagers' paths: a flat mesh over the lanes.
nav = Shape()
edges = [-6, -5.6, -2.4, -1.6, 1.6, 2.4, 5.6, 6]
lane = [True, False, True, False, True, False, True]
for i in range(7):
    for j in range(7):
        if lane[i] or lane[j]:
            x0, x1, y0, y1 = edges[i], edges[i + 1], edges[j], edges[j + 1]
            nav.face([(x0, y0, 0.01), (x1, y0, 0.01), (x1, y1, 0.01), (x0, y1, 0.01)], PLAIN, (0.2, 0.15, 0.1))
nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))

# Pines where lanes cross and round the edge, small enough that their crowns stay off the marks.
kinds = [pine(3), pine(8, 6), pine(12, 8, 38)]
spots = [(2, 2), (-2, -2), (2, -2),
         (-5.3, 2), (5.3, 2), (-5.3, -2), (5.3, -2), (-2, 5.3), (2, 5.3), (-2, -5.3), (2, -5.3),
         (-5.4, 5.4), (5.4, 5.4), (-5.4, -5.4), (5.4, -5.4)]
for i, (x, y) in enumerate(spots):
    k = rng.uniform(0.24, 0.29)
    place(f"tree_{i}", kinds[i % 3], (x, y, height(x, y) - 0.02), rng.uniform(0, 6.28), (k, k, k * rng.uniform(0.95, 1.15)))
# The Old Pine, at the north-west corner of the centre field: far taller than the rest.
place("old_pine", pine(30, 9, 46), (-2.05, 2.05, 0.05), 0.7, (0.36, 0.36, 0.66))


def blob(name, radius, colour, squash=0.7, seed=1):
    r = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)
    s = Shape()
    for v in bm.verts:
        v.co *= r.uniform(0.75, 1.2)
        v.co.z = max(0, v.co.z * squash + radius * 0.3)
    for f in bm.faces:
        k = r.uniform(0.85, 1.15)
        s.face([v.co.copy() for v in f.verts], PLAIN, tuple(c * k for c in colour))
    bm.free()
    return s.mesh(name)


def box(s, centre, size, colour, turn=None):
    c, h = Vector(centre), Vector(size) / 2
    corners = [Vector((x * h.x, y * h.y, z * h.z)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    if turn:
        corners = [turn @ p for p in corners]
    corners = [p + c for p in corners]
    for quad in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        s.face([corners[i] for i in quad], PLAIN, colour)


def fern(seed):
    r = random.Random(seed)
    s = Shape()
    for i in range(7):
        a = i * 2 * math.pi / 7 + r.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * 0.07
        mid, tip = out * 0.22 + Vector((0, 0, 0.17)), out * r.uniform(0.38, 0.5) + Vector((0, 0, 0.08))
        g1 = tuple(c * r.uniform(0.85, 1.2) for c in linear((92, 134, 52)))
        for tri in ((Vector(), mid + side, mid - side), (mid + side, tip, mid - side)):
            s.face(list(tri), PLAIN, g1)
            s.face(list(tri)[::-1], PLAIN, g1)  # both sides, culling stays on
    return s.mesh("fern")


ferns = [fern(1), fern(2)]
rocks = [blob("rock", 0.2, linear((128, 132, 124)), 0.6, 5), blob("mossy", 0.24, linear((104, 120, 72)), 0.55, 9)]
n = 0
while n < 70:  # scatter along the lane edges and crossings, never on a mark
    x, y = rng.uniform(-5.7, 5.7), rng.uniform(-5.7, 5.7)
    if clear_of_fields(x, y) < 1.75:
        continue
    k = rng.uniform(0.55, 1.0)
    mesh = ferns[n % 2] if n % 5 else rocks[(n // 5) % 2]
    place(f"scatter_{n}", mesh, (x, y, height(x, y)), rng.uniform(0, 6.28), (k, k, k))
    n += 1

# The painters' camp in the Old Pine's shade: two easels, canvases on a line, a kettle fire.
camp = Shape()
WOOD, CANVAS = linear((126, 88, 52)), linear((232, 224, 204))
paints = [linear((92, 134, 62)), linear((214, 150, 62)), linear((86, 140, 176))]
for ex, ey, turn, paint in ((-2.75, 1.72, 0.5, paints[0]), (-1.5, 2.3, -0.7, paints[1])):
    m = Matrix.Rotation(turn, 3, "Z")
    for dx, dy in ((-0.14, 0), (0.14, 0), (0, 0.2)):
        tube(camp, Vector((ex, ey, 0)) + m @ Vector((dx, dy, 0)), Vector((ex, ey, 0.62)), 0.018, 0.012, 3, PLAIN, WOOD, WOOD)
    lean = m @ Matrix.Rotation(-0.25, 3, "X")
    box(camp, Vector((ex, ey, 0.55)) + m @ Vector((0, -0.04, 0)), (0.36, 0.03, 0.28), CANVAS, lean)
    box(camp, Vector((ex, ey, 0.54)) + m @ Vector((0, -0.062, 0)), (0.22, 0.012, 0.13), paint, lean)
posts = [Vector((-2.55, 2.55, 0)), Vector((-1.45, 2.6, 0))]
for p in posts:
    tube(camp, p, p + Vector((0, 0, 0.7)), 0.03, 0.02, 4, PLAIN, WOOD, WOOD)
tube(camp, posts[0] + Vector((0, 0, 0.68)), posts[1] + Vector((0, 0, 0.68)), 0.008, 0.008, 3, PLAIN, WOOD, WOOD)
for i, paint in enumerate(paints):
    c = posts[0].lerp(posts[1], 0.22 + 0.28 * i) + Vector((0, 0, 0.55))
    box(camp, c, (0.22, 0.015, 0.2), CANVAS)
    box(camp, c + Vector((0, -0.012, 0)), (0.13, 0.008, 0.11), paint)
for i in range(5):
    a = i * 2 * math.pi / 5
    box(camp, (-1.55 + 0.12 * math.cos(a), 1.72 + 0.12 * math.sin(a), 0.03), (0.09, 0.09, 0.06), linear((110, 110, 104)))
box(camp, (-1.55, 1.72, 0.07), (0.07, 0.07, 0.08), linear((236, 138, 48)))
box(camp, (-1.55, 1.72, 0.19), (0.13, 0.13, 0.11), linear((70, 74, 80)))
place("painters_camp", camp.mesh("camp"))

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
for k in kinds:
    k.calc_loop_triangles()
print("TRIS land", total, "trees", [len(k.loop_triangles) for k in kinds])

blend = os.path.join(repo, "art/pine_wood/pine_wood.blend")
glb = os.path.join(repo, "assets/art/pine_wood/pine_wood.glb")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_cameras=False, export_lights=False)

# Previews: the play view from straight above with a few marks placed, and a low slant.
nav_object.hide_render = True
before = set(scene.collection.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(repo, "assets/art/pine_wood/pine_wood_marks.glb"))
new = [o for o in bpy.data.objects if o.name not in {b.name for b in before}]
roots = {o.name.split(".")[0]: o for o in new if o.name.split(".")[0] in ("cross", "ring")}


def stamp(root, field):
    top = bpy.data.objects.new("m", None)
    top.location = (*centres[field], 0)
    scene.collection.objects.link(top)
    for child in root.children:
        c = child.copy()
        c.parent = top
        scene.collection.objects.link(c)
        if child.name.startswith("seam"):
            colour = (0.09, 0.57, 1.0) if root.name.startswith("cross") else (1.0, 0.35, 0.07)
            m = bpy.data.materials.new("glow")
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Emission Color"].default_value = (*colour, 1)
            b.inputs["Emission Strength"].default_value = 1
            c.data = child.data.copy()
            c.data.materials[0] = m


for field, kind in ((0, "cross"), (4, "ring"), (8, "cross"), (2, "ring")):
    stamp(roots[kind], field)
for o in new:
    o.hide_render = True

scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.55, 0.66, 0.78, 1)
bg.inputs["Strength"].default_value = 0.85
scene.world = world
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1.0, 0.88, 0.68), 0.03
sun.rotation_euler = (math.radians(48), 0, math.radians(-52))
scene.collection.objects.link(sun)
cam = bpy.data.cameras.new("cam")
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for name, tilt, size, look, ortho in (("top", 0, (1100, 1100), 0, 12.3), ("slant", 58, (1600, 1000), 0.9, None)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    if ortho:
        cam.type, cam.ortho_scale, dist = "ORTHO", ortho, 30
    else:
        cam.type, cam.lens, dist = "PERSP", 55, 21
    camera.location = (0, -dist * math.sin(t), look + dist * math.cos(t))
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(repo, f"art/pine_wood/concept/preview/pine_wood_3d_{name}.png")
    bpy.ops.render.render(write_still=True)
