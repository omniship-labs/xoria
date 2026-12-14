"""The scripted pine with colours from the approved picture and painted needle cards.

    Blender -b -P art/lands/pine_wood/scripts/tree_colour.py -- art/raw/3d

Needs tree_test.py's shapes (imported from it) and the cut-out piece-pine and part-branch pictures.
"""
import math, os, random, sys
import bpy
from mathutils import Vector

root = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "tree_test.py")).read()
exec(src[:src.index("t = time.time()")])  # setup, camera and drawn_pine()


def picked(name, keep, q):
    """A colour from the approved picture: the q-th brightest of the pixels keep() accepts."""
    im = bpy.data.images.load(os.path.join(root, name))
    px = list(im.pixels)
    cols = [px[i:i + 3] for i in range(0, len(px), 4 * 7) if px[i + 3] > 0.9 and keep(*px[i:i + 3])]
    cols.sort(key=sum)
    srgb = cols[int(q * (len(cols) - 1))]
    return tuple(((c + 0.055) / 1.055) ** 2.4 for c in srgb)


bark_low = picked("piece-pine_s101.png", lambda r, g, b: r > g > b and r - b < 0.2, 0.55)
bark_high = picked("piece-pine_s101.png", lambda r, g, b: r > 1.35 * g and r > 0.45, 0.6)
needle = picked("piece-pine_s101.png", lambda r, g, b: g > 1.12 * r and g > 1.2 * b, 0.65)
BARK, BARK_HIGH, NEEDLE = bark_low, bark_high, needle
tree = drawn_pine()


def material(name, picture=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(os.path.join(root, picture))
        link(t.outputs["Color"], bsdf.inputs["Base Color"])
        link(t.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 0.08
        clip = n.new("ShaderNodeMath")
        clip.operation = "GREATER_THAN"
        clip.inputs[1].default_value = 0.5
        link(t.outputs["Alpha"], clip.inputs[0])
        link(clip.outputs[0], bsdf.inputs["Alpha"])
    else:
        a = n.new("ShaderNodeAttribute")
        a.attribute_name = "paint"
        link(a.outputs["Color"], bsdf.inputs["Base Color"])
    return m


tree.data.materials.append(material("vcol"))
# Drop the solid pads: keep only trunk and boughs, and build every clump from needle sprigs.
import bmesh
bm = bmesh.new()
bm.from_mesh(tree.data)
layer = bm.verts.layers.float_color["paint"]
pads = [v for v in bm.verts if v[layer][1] > v[layer][0]]  # green vertices
bmesh.ops.delete(bm, geom=pads, context="VERTS")
bm.to_mesh(tree.data)
bm.free()

# Bark: the grain of the approved trunk picture, wrapped round the trunk and tinted by the sampled colours.
me = tree.data
bark_uv = me.uv_layers.new().data
for f in me.polygons:
    angs = [math.atan2(me.vertices[me.loops[li].vertex_index].co.y, me.vertices[me.loops[li].vertex_index].co.x) for li in f.loop_indices]
    if max(angs) - min(angs) > math.pi:
        angs = [a + 2 * math.pi if a < 0 else a for a in angs]
    for li, a in zip(f.loop_indices, angs):
        bark_uv[li].uv = (a / math.pi, me.vertices[me.loops[li].vertex_index].co.z / 2.6)
mat = me.materials[0]
nodes, lk = mat.node_tree.nodes, mat.node_tree.links.new
grain = nodes.new("ShaderNodeTexImage")
grain.image = bpy.data.images.load(os.path.join(root, "bark.png"))
grain.image.colorspace_settings.name = "Non-Color"
double = nodes.new("ShaderNodeVectorMath")
double.operation = "MULTIPLY"
double.inputs[1].default_value = (2, 2, 2)
lk(grain.outputs["Color"], double.inputs[0])
tinted = nodes.new("ShaderNodeVectorMath")
tinted.operation = "MULTIPLY"
lk(double.outputs[0], tinted.inputs[0])
lk(next(x for x in nodes if x.type == "ATTRIBUTE").outputs["Color"], tinted.inputs[1])
lk(tinted.outputs[0], nodes["Principled BSDF"].inputs["Base Color"])

rng = random.Random(5)
clumps = [(1.7, 0.3, 4.8, 1.6), (-1.8, -0.4, 5.3, 1.7), (0.3, 1.6, 6.2, 1.5), (0.5, -1.7, 6.6, 1.5),
          (-1.4, 0.6, 7.4, 1.5), (1.5, -0.2, 7.9, 1.5), (-0.4, -0.8, 8.8, 1.4), (0.2, 0.2, 9.6, 1.3)]
verts, faces, normals, tones = [], [], [], []
PER = 43  # sprigs per clump
for x, y, z, r in clumps:
    centre = Vector((x, y, z))
    for i in range(PER):
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)
        d = math.sqrt((i + 0.5) / PER)  # even cover of the pad, centre to rim
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        top = 0.5 * r * (1 - d * d)  # domed pad
        h = rng.uniform(-0.12, 1.0) * top
        mid = centre + out * r * d * 0.9 + Vector((0, 0, h))
        size = r * rng.uniform(0.62, 0.85)
        down = (out + Vector((0, 0, rng.uniform(-0.55, 0.05)))).normalized()
        lift = Vector((0, 0, rng.uniform(-0.25, 0.25)))
        base = mid - down * size * 0.5
        first = len(verts)
        corners = [base + (side + lift) * size * 0.5, base - (side + lift) * size * 0.5,
                   base - (side + lift) * size * 0.5 + down * size, base + (side + lift) * size * 0.5 + down * size]
        verts += corners
        faces.append((first, first + 1, first + 2, first + 3))
        normals += [((c - centre) * 0.8 + Vector((0, 0, r * 0.7))).normalized() for c in corners]
        tones.append(0.55 + 0.75 * max(0, h / (0.5 * r)) + rng.uniform(-0.1, 0.15))  # darker underneath
mesh = bpy.data.meshes.new("cards")
mesh.from_pydata(verts, [], faces)
uv = mesh.uv_layers.new().data
tint = mesh.color_attributes.new("tone", "FLOAT_COLOR", "CORNER")
for f in mesh.polygons:  # the stem, at the top of the picture, sits at the card's inner edge
    for k, li in enumerate(f.loop_indices):
        uv[li].uv = [(1, 0.86), (0, 0.86), (0, 0), (1, 0)][k]  # crop off the cut stem
        t = tones[f.index]
        tint.data[li].color = (t * 1.05, t, t * 0.8, 1)
mesh.normals_split_custom_set_from_vertices(normals)  # soft, rounded shading across the flat cards
cards = bpy.data.objects.new("cards", mesh)
scene.collection.objects.link(cards)
m = material("needles", "branch-square.png")
n, link = m.node_tree.nodes, m.node_tree.links.new
pic = next(x for x in n if x.type == "TEX_IMAGE")
a = n.new("ShaderNodeAttribute")
a.attribute_name = "tone"
mix = n.new("ShaderNodeVectorMath")
mix.operation = "MULTIPLY"
link(pic.outputs["Color"], mix.inputs[0])
link(a.outputs["Color"], mix.inputs[1])
for slot in ("Base Color", "Emission Color"):
    link(mix.outputs[0], n["Principled BSDF"].inputs[slot])
n["Principled BSDF"].inputs["Emission Strength"].default_value = 0.25
cards.data.materials.append(m)

scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 750, 930
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.55, 0.65, 0.75, 1)
bg.inputs["Strength"].default_value = 0.9
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.color = 3.0, (1.0, 0.92, 0.78)
sun.rotation_euler = (math.radians(50), 0, math.radians(35))
scene.collection.objects.link(sun)
for name, shown in (("sprigs", [tree, cards]),):
    for o in (tree, cards):
        o.hide_render = o not in shown
    for angle in (0, 90, 180):
        pivot.rotation_euler.z = math.radians(angle)
        scene.render.filepath = os.path.join(root, "renders", f"{name}_{angle}.png")
        bpy.ops.render.render(write_still=True)
mesh.calc_loop_triangles()
tree.data.calc_loop_triangles()
print("TRIS", len(tree.data.loop_triangles), len(mesh.loop_triangles), "COLOURS", bark_low, bark_high, needle)
