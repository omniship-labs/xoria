"""Compare the old pine built whole and from parts, at several triangle counts.

    Blender -b -P art/lands/pine_wood/scripts/tree_test.py -- art/raw/3d

Reads pine512.glb and the reduced meshes from tree_simplify.py there, writes renders/<name>_<angle>.png
and renders/counts.json. The foliage is one decimated branch copied round the trunk.
"""
import json, math, os, random, sys, time
import bmesh, bpy
from mathutils import Matrix, Vector

root = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
out = os.path.join(root, "renders")
os.makedirs(out, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
counts = {}


def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


BARK, BARK_HIGH, NEEDLE = (0.23, 0.14, 0.09), (0.55, 0.22, 0.07), (0.08, 0.19, 0.08)


def paint(o):
    """Flat stand-in colours: these builds are shape only (--no-texture)."""
    lo, hi = bounds(o)
    h = hi.z - lo.z
    foot = [v.co for v in o.data.vertices if v.co.z < lo.z + 0.08 * h]
    axis = sum(foot, Vector()) / len(foot)
    while o.data.color_attributes:
        o.data.color_attributes.remove(o.data.color_attributes[0])
    attr = o.data.color_attributes.new("paint", "FLOAT_COLOR", "POINT")
    for v, c in zip(o.data.vertices, attr.data):
        z = (v.co.z - lo.z) / h
        wood = o.name.endswith("trunk") or (
            o.name.startswith(("pine", "whole"))
            and (z < 0.2 or (z < 0.75 and math.hypot(v.co.x - axis.x, v.co.y - axis.y) < 0.035 * h)))
        k = max(0, min(1, (z - 0.2) * 2.5))
        rgb = [a + (b - a) * k for a, b in zip(BARK, BARK_HIGH)] if wood else NEEDLE
        c.color = (*rgb, 1)
    o.data.color_attributes.active_color_index = 0


def drawn_pine():
    """A low-polygon pine made by script: tapered trunk and tiers of drooping, jagged boughs."""
    verts, faces, cols = [], [], []

    def ring(r, z, n, turn=0.0, jag=0.0, rgb=NEEDLE):
        first = len(verts)
        for i in range(n):
            a = turn + 2 * math.pi * i / n
            rr = r * (1 - jag * (i % 2))
            verts.append((rr * math.cos(a), rr * math.sin(a), z + (0.22 * (i % 2) if jag else 0)))
            cols.append(rgb)
        return first

    def band(a, b, n):
        for i in range(n):
            j = (i + 1) % n
            faces.extend([(a + i, a + j, b + j), (a + i, b + j, b + i)])

    levels = [(0.0, 0.62, BARK), (0.6, 0.36, BARK), (3.2, 0.3, BARK), (5.0, 0.26, BARK_HIGH), (9.4, 0.07, BARK_HIGH)]
    rings = [ring(r, z, 8, rgb=c) for z, r, c in levels]
    for a, b in zip(rings, rings[1:]):
        band(a, b, 8)
    # Flat needle clumps in loose tiers, as on an old Scots pine: (x, y, z, radius)
    rng = random.Random(3)
    clumps = [(1.7, 0.3, 4.8, 1.5), (-1.8, -0.4, 5.3, 1.6), (0.3, 1.6, 6.2, 1.4), (0.5, -1.7, 6.6, 1.4),
              (-1.4, 0.6, 7.4, 1.4), (1.5, -0.2, 7.9, 1.4), (-0.4, -0.8, 8.8, 1.3), (0.2, 0.2, 9.7, 1.2)]
    for x, y, z, r in clumps:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        bm.verts.ensure_lookup_table()
        first = len(verts)
        for i, v in enumerate(bm.verts):
            k = rng.uniform(0.72, 1.22)
            p = (x + v.co.x * k, y + v.co.y * k, z + v.co.z * k * (0.5 if v.co.z > 0 else 0.28))
            verts.append(p)
            light = 0.75 + 0.6 * max(0, v.co.z / r)
            cols.append(tuple(c * light for c in NEEDLE))
            v.index = i
        faces.extend([tuple(first + v.index for v in face.verts) for face in bm.faces])
        bm.free()
        limb = [ring(0.16, z - 1.0, 3, rgb=BARK_HIGH), len(verts)]  # a bough from trunk to clump
        for i in range(3):
            a = 2 * math.pi * i / 3
            verts.append((x * 0.8 + 0.06 * math.cos(a), y * 0.8 + 0.06 * math.sin(a), z - 0.1))
            cols.append(BARK_HIGH)
        band(limb[0], limb[1], 3)
    mesh = bpy.data.meshes.new("drawn")
    mesh.from_pydata(verts, [], faces)
    attr = mesh.color_attributes.new("paint", "FLOAT_COLOR", "POINT")
    for c, rgb in zip(attr.data, cols):
        c.color = (*rgb, 1)
    mesh.color_attributes.active_color_index = 0
    o = bpy.data.objects.new("drawn", mesh)
    scene.collection.objects.link(o)
    return o


def load(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(root, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.name = name
    # The files are already Z-up; undo the importer's Y-up conversion.
    o.data.transform(Matrix.Rotation(-math.pi / 2, 4, "X"))
    paint(o)
    return o


def bounds(o):
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    return lo, hi


def fit(o, height):
    """Stand the object on the ground, centred, at the given height."""
    lo, hi = bounds(o)
    s = height / (hi.z - lo.z)
    o.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))
    o.data.update()


def shoot(objs, name):
    for o in scene.collection.all_objects:
        if o.type == "MESH":
            o.hide_render = o not in objs
    counts[name] = sum(tris(o) for o in objs)
    pivot.rotation_euler.z = 0
    for angle in (0, 90, 180, 270):
        pivot.rotation_euler.z = math.radians(angle)
        scene.render.filepath = os.path.join(out, f"{name}_{angle}.png")
        bpy.ops.render.render(write_still=True)


cam = bpy.data.cameras.new("cam")
cam.type, cam.ortho_scale = "ORTHO", 11.5
camera = bpy.data.objects.new("cam", cam)
pivot = bpy.data.objects.new("pivot", None)
for o in (camera, pivot):
    scene.collection.objects.link(o)
camera.parent = pivot
camera.location = (0, -30, 5 + 30 * math.tan(math.radians(12)))
camera.rotation_euler = (math.radians(78), 0, 0)
scene.camera = camera
scene.render.engine = "BLENDER_WORKBENCH"
scene.render.resolution_x, scene.render.resolution_y = 500, 620
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.color = (0.55, 0.65, 0.72)
scene.world = world
shading = scene.display.shading
shading.light, shading.color_type = "STUDIO", "VERTEX"

t = time.time()
for label in ("pine512", "whole-800", "whole-20k"):
    o = load(label)
    fit(o, 10)
    shoot([o], label)
    bpy.data.objects.remove(o)

for label, copies in (("parts-800", 10), ("parts-20k", 16)):
    trunk = load(label + "-trunk")
    fit(trunk, 5.5)
    trunk.data.transform(Matrix.Diagonal((1, 1, 1.65, 1)))
    branch = load(label + "-branch")
    # The branch grows along -y from a stem at its high +y end: turn it to grow along +x
    # from the origin, drooping a little.
    stem = max((v.co.copy() for v in branch.data.vertices), key=lambda v: v.y + v.z)
    branch.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Translation(-stem))
    vs = [v.co for v in branch.data.vertices]
    mid = sum(vs, Vector()) / len(vs)
    branch.data.transform(Matrix.Rotation(math.atan2(mid.z, mid.x) - math.radians(-12), 4, "Y"))
    length = max(v.co.x for v in branch.data.vertices)
    branch.data.transform(Matrix.Scale(1 / length, 4))
    parts = [trunk]
    for i in range(copies):
        f = i / (copies - 1)  # 0 at the lowest branch, 1 at the top
        c = branch.copy()  # linked data: one mesh, many copies
        c.rotation_mode = "XYZ"  # the glTF importer leaves quaternions
        scene.collection.objects.link(c)
        c.location = (0, 0, 3.6 + 5.6 * f)
        c.rotation_euler = (0, 0, math.radians(i * 137.5))
        c.scale = (3.4 - 2.2 * f,) * 3
        parts.append(c)
    bpy.context.view_layer.update()
    shoot(parts, label)
    for o in parts + [branch]:
        o.hide_render = True

d = drawn_pine()
shoot([d], "drawn")

counts["minutes"] = round((time.time() - t) / 60, 1)
with open(os.path.join(out, "counts.json"), "w") as f:
    json.dump(counts, f, indent=1)
print(json.dumps(counts))
