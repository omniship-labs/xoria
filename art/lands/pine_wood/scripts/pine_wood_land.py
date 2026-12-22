"""Build the pine wood land to docs/import-format.md.

    Blender -b -P art/lands/pine_wood/scripts/pine_wood_land.py

Needs art/lands/pine_wood/textures/ (pine_wood_textures.py). Writes art/lands/pine_wood/models/pine_wood.blend,
assets/art/pine_wood/pine_wood.glb and previews in art/lands/pine_wood/renders/.
Add --no-previews to skip the painted previews (they take a while).

Every colour and texture goes through the shared palette (art/tools/palette.py), solid
things are welded and shaded smooth, the rim peaks are soft rounded mountains, and the
wood has its animals (art/tools/animals.py).
"""
import math, os, random, sys
import bpy
import bmesh
from mathutils import Matrix, Vector

repo = next(p for p in map(str, __import__("pathlib").Path(__file__).resolve().parents) if os.path.exists(os.path.join(p, "project.godot")))
sys.path.insert(0, os.path.join(repo, "art/tools"))
import animals  # noqa: E402
import palette  # noqa: E402

LAND = "pine_wood"
PREVIEWS = "--no-previews" not in sys.argv
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(21)

# The textures cut from the paintings, pulled onto the shared palette. The graded copies
# are what the .glb carries; Godot takes its pine_wood_*.png from the .glb on import.
source = os.path.join(repo, "art/lands/pine_wood/textures")
tex = os.path.join(source, "graded")
os.makedirs(tex, exist_ok=True)
for f in sorted(os.listdir(source)):
    if f.endswith(".png"):
        palette.grade_image(os.path.join(source, f), os.path.join(tex, f), LAND)


def linear(rgb):
    """Every colour picked in this script, pulled onto the shared palette."""
    return palette.linear(palette.grade(rgb, LAND))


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


GROUND = material("ground", "dirtfield.png", vcol=False)  # dirt fields (MJ), mossy ways between
PATH = material("path", "mossway.png", vcol=False, cutout=True)
FLOOR = material("floor", "clearing.png", vcol=False)  # the forest round the land (preview)
TRUNK = material("bark-vcol", "bark.png")
NEEDLES = material("needles-vcol", "needles.png", cutout=True, culling=False)  # seen from both sides
TUFTS = material("tufts-vcol", "tufts.png", cutout=True, culling=False)
PINEBARK = material("pinebark-vcol", "pinetrunk.png")
# The approved log and round pictures, as on the marks: bark on the left three quarters, the cut end top right.
LOGS = [material(f"log{v}-vcol", f"log{v}.png") for v in ("", "_b", "_c")]
ROUNDS = [material(f"round{v}-vcol", f"round{v}.png") for v in ("", "_b", "_c")]
FERN = material("fern-vcol", "fern.png", cutout=True, culling=False)
PLAIN = material("plain-vcol")
CARDS = {NEEDLES, TUFTS, FERN}


def average(m):
    """A material's picture, averaged (linear). Blender hands over an sRGB picture's pixels
    as they are stored, so they are made linear here, like the palette's colours."""
    img = next(n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE")
    px = list(img.pixels)
    rgba = [px[i:i + 4] for i in range(0, len(px), 4 * 37)]
    rgba = [p for p in rgba if p[3] > 0.5]
    rgb = [palette.linear([c * 255 for c in p[:3]]) for p in rgba]
    return [sum(p[c] for p in rgb) / len(rgb) for c in range(3)]


def tint(m, name):
    """Vertex colour that turns a material's picture into the palette's colour `name`."""
    have, want = average(m), palette.colour(name, LAND)
    return tuple(min(1.0, w / max(h, 1e-4)) for w, h in zip(want, have))


# The pines are teal in their depths and olive where the light catches them, as in the
# paintings. These are the leaves' own colours, before the game's light and shade darken
# them, so they sit a step above the paintings' darkest greens (needle_deep goes black).
NEEDLE_DEEP, NEEDLE_LIT = tint(TUFTS, "needle"), tint(TUFTS, "needle_lit")
BUSH_TINT, FERN_TINT = tint(NEEDLES, "leaf"), tint(FERN, "leaf")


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
        # Solid faces share corners where they meet, so they shade smooth; cards (needle
        # fans, ferns, tufts) keep their own corners and the normals given for them.
        verts, faces, seen = [], [], {}
        for f, m in zip(self.faces, self.mats):
            out = []
            for i in f:
                p = self.verts[i]
                if m in CARDS:
                    verts.append(p)
                    out.append(len(verts) - 1)
                    continue
                key = tuple(round(c, 5) for c in p)
                if key not in seen:
                    seen[key] = len(verts)
                    verts.append(p)
                out.append(seen[key])
            faces.append(tuple(out))
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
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
        for poly in me.polygons:
            poly.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(50))  # boxes and cut ends keep their edges
        if any(self.normals):
            me.update()
            auto = [v.normal.copy() for v in me.vertices]
            for f, given in zip(faces, self.normals):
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


def pine(seed, limbs=13, fans=15):
    """The pine of the approved picture, about 10 m tall: knotty grey foot and roots, orange
    trunk and limbs, tiers of needle fans that narrow to a point, and cones."""
    r = random.Random(seed)
    s = Shape()
    lean = Vector((r.uniform(-0.15, 0.15), r.uniform(-0.15, 0.15), 0))
    at = lambda z: lean * (z / 9.6) ** 2 + Vector((0, 0, z))
    white = (1.0, 1.0, 1.0)
    orange = linear((188, 98, 48))
    # Trunk: the picture's own bark, grey at the foot, orange from about 4 m.
    levels = [(0.0, 0.46, 0.0), (0.5, 0.29, 0.1), (2.2, 0.25, 0.45), (4.2, 0.22, 0.9), (7.0, 0.14, 1.0), (9.7, 0.03, 0.9)]
    for (z0, r0, v0), (z1, r1, v1) in zip(levels, levels[1:]):
        ring = lambda z, rr: [at(z) + Vector((math.cos(t) * rr, math.sin(t) * rr, 0))
                              for t in (2 * math.pi * i / 7 for i in range(7))]
        low, high = ring(z0, r0), ring(z1, r1)
        for i in range(7):
            u0, u1 = 2 * i / 7, 2 * (i + 1) / 7
            s.face([low[i], low[(i + 1) % 7], high[(i + 1) % 7], high[i]], PINEBARK, white,
                   [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    for i in range(6):  # roots
        a = i * math.pi / 3 + r.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        tube(s, out * 0.2 + Vector((0, 0, 0.3)), out * r.uniform(0.9, 1.25) + Vector((0, 0, -0.02)),
             0.13, 0.02, 3, PINEBARK, white, white)

    def fan(centre, facing, size, tone, shade=NEEDLE_LIT):
        n = facing.normalized()
        side = n.orthogonal().normalized()
        side = Matrix.Rotation(r.uniform(0, 6.28), 3, n) @ side
        up = n.cross(side)
        pts = [centre + (side * x + up * y) * size / 2 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        k = r.randrange(4)
        u, v = 0.5 * (k % 2), 0.5 * (1 - k // 2)
        axis = at(centre.z - 1.2)
        s.face(pts, TUFTS, tuple(c * tone for c in shade), [(u, v), (u + 0.5, v), (u + 0.5, v + 0.5), (u, v + 0.5)],
               [(p - axis).normalized() for p in pts])

    def reach_at(z):  # half the crown's width at each height, measured on the picture
        heights = (3.4, 4.0, 5.3, 6.4, 7.4, 8.4, 9.3)
        widths = (2.7, 3.1, 2.9, 2.6, 2.1, 1.5, 0.8)
        for (h0, w0), (h1, w1) in zip(zip(heights, widths), zip(heights[1:], widths[1:])):
            if z <= h1:
                return w0 + (w1 - w0) * max(0, (z - h0) / (h1 - h0))
        return widths[-1]

    for i in range(limbs):
        f = i / (limbs - 1)
        z = 3.6 + 5.6 * f + r.uniform(-0.15, 0.15)
        a = i * 2.39996 + r.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        reach = reach_at(z) * r.uniform(0.82, 1.05)
        root = at(z - 0.45)
        elbow = at(z) + out * reach * 0.5 + Vector((0, 0, 0.15))
        tip = at(z) + out * reach * 0.92 + Vector((0, 0, r.uniform(-0.15, 0.3)))
        tube(s, root, elbow, 0.11, 0.06, 3, PLAIN, orange, orange)
        tube(s, elbow, tip, 0.06, 0.015, 3, PLAIN, orange, orange)
        for k in range(fans):
            t = 0.42 + 0.62 * ((k + 0.5) / fans)
            spread = (0.42 * reach * (1.15 - t) + 0.22) * (1 if k % 2 else -1) * r.uniform(0.25, 1.0)
            c = at(z) + out * reach * t + side * spread + Vector((0, 0, r.uniform(-0.18, 0.38)))
            facing = Vector((0, 0, r.uniform(0.35, 1.0))) + out * r.uniform(0.3, 1.0) + side * r.uniform(-0.8, 0.8)
            fan(c, facing, r.uniform(1.3, 1.7) * (1.05 - 0.3 * f), r.uniform(0.9, 1.0) * (0.9 + 0.1 * f),
                palette.mix(NEEDLE_DEEP, NEEDLE_LIT, min(1.0, 0.25 + 0.75 * k / fans)))
        if i % 2 == 0:  # a cone hanging under the fans
            c = at(z) + out * reach * 0.8 + side * r.uniform(-0.25, 0.25) + Vector((0, 0, -0.12))
            ring = [c + Vector((math.cos(t) * 0.09, math.sin(t) * 0.09, 0)) for t in (0, 2.09, 4.19)]
            for j in range(3):
                s.face([ring[j], ring[(j + 1) % 3], c + Vector((0, 0, 0.14))], PLAIN, linear((104, 66, 38)))
                s.face([ring[(j + 1) % 3], ring[j], c + Vector((0, 0, -0.2))], PLAIN, linear((86, 52, 30)))
    for k in range(9):  # the pointed top
        a = k * 2.39996
        d = 0.5 * k / 9
        c = at(10.0 - 0.95 * k / 9) + Vector((math.cos(a) * d, math.sin(a) * d, 0))
        fan(c, Vector((math.cos(a), math.sin(a), 0.8)), 0.6 + 0.5 * k / 9, 1.0)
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
N = 24
TURNS = (0, 1, 2, 3, 0, 2, 1, 3, 2)  # each field shows the clearing picture turned its own way


def field_uv(x, y, mx, my):
    """One picture per 4 m field; its edges fall under the paths. (mx, my): a point inside the face."""
    cx, cy = (min(1, max(-1, math.floor((v + 2) / 4))) for v in (mx, my))
    a, b = (x - 4 * cx) / 4, (y - 4 * cy) / 4
    for _ in range(TURNS[(cx + 1) + 3 * (cy + 1)]):
        a, b = -b, a
    return (a + 0.5, b + 0.5)


def height(x, y):
    hump = max(0, min(1, (clear_of_fields(x, y) - 1.9) / 0.8))
    edge = max(0, min(1, (6 - max(abs(x), abs(y))) / 0.6))
    return 0.14 * hump * edge * (0.6 + 0.4 * math.sin(x * 2.1) * math.cos(y * 1.7))


for i in range(N):
    for j in range(N):
        pts, uvs = [], []
        mx, my = -6 + 12 * (i + 0.5) / N, -6 + 12 * (j + 0.5) / N
        for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
            x, y = -6 + 12 * (i + di) / N, -6 + 12 * (j + dj) / N
            pts.append((x, y, height(x, y)))
            uvs.append(field_uv(x, y, mx, my))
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
# The needle paths, along the lines between fields, with plain dirt where they cross.
paths = Shape()
HALF, STEP = 0.8, 0.4


def lay(points_uvs, lift):
    pts = [(x, y, height(x, y) + lift) for (x, y), _ in points_uvs]
    paths.face(pts, PATH, (1, 1, 1), [uv for _, uv in points_uvs])


for line in (-6, -2, 2, 6):
    across = [o for o in (-HALF, 0, HALF) if -6 <= line + o <= 6]
    for k in range(int(12 / STEP)):
        t0, t1 = -6 + k * STEP, -6 + (k + 1) * STEP
        if min(abs((t0 + t1) / 2 - c) for c in (-6, -2, 2, 6)) < HALF:
            continue  # the crossing patch goes here
        v0, v1 = ((k % 3) / 3, (k % 3 + 1) / 3) if (k // 3) % 2 == 0 else (1 - (k % 3) / 3, 1 - (k % 3 + 1) / 3)
        for o0, o1 in zip(across, across[1:]):
            u0, u1 = (o0 + HALF) / (2 * HALF), (o1 + HALF) / (2 * HALF)
            lay([((line + o0, t0), (u0, v0)), ((line + o1, t0), (u1, v0)), ((line + o1, t1), (u1, v1)), ((line + o0, t1), (u0, v1))], 0.012)
            lay([((t0, line + o0), (u0, v0)), ((t1, line + o0), (u0, v1)), ((t1, line + o1), (u1, v1)), ((t0, line + o1), (u1, v0))], 0.016)
for cx in (-6, -2, 2, 6):
    for cy in (-6, -2, 2, 6):
        clamp = lambda v: max(-6, min(6, v))
        rim = []
        for k in range(10):
            a = 2 * math.pi * (k + 0.5) / 10
            d = 0.98 + rng.uniform(-0.1, 0.1)
            x, y = clamp(cx + math.cos(a) * d), clamp(cy + math.sin(a) * d)
            rim.append(((x, y), (0.5 + (x - cx) * 0.17, 0.45 + (y - cy) * 0.17)))
        for k in range(10):
            lay([((cx, cy), (0.5, 0.45)), rim[k], rim[(k + 1) % 10]], 0.022)
place("paths", paths.mesh("paths"))

nav_object = place("lanes-navmesh", nav.mesh("lanes-navmesh"))

# Pines where lanes cross and round the edge, small enough that their crowns stay off the marks.
kinds = [pine(3), pine(8, 12, 15), pine(12, 14, 14)]
# Only round the edge, as in the painting, so no trunk or crown hides a field.
spots = [(-5.3, 2), (5.3, 2), (-5.3, -2), (5.3, -2), (-2, 5.3), (2, 5.3),
         (-5.4, 5.4), (5.4, 5.4), (-5.4, -5.4), (5.4, -5.4)]
for i, (x, y) in enumerate(spots):
    k = rng.uniform(0.24, 0.29) * (0.72 if y < -5 else 1)  # low in front, so the board shows
    place(f"tree_{i}", kinds[i % 3], (x, y, height(x, y) - 0.02), rng.uniform(0, 6.28), (k, k, k * rng.uniform(0.95, 1.15)))
# Younger pines beside them, and saplings at the three free inner crossings.
young = [(-5.85, 2.55), (5.85, 2.55), (-5.85, -1.55), (5.85, -1.55), (-2.55, 5.85), (2.55, 5.85),
         (-5.85, 4.85), (5.85, 4.85)]
for i, (x, y) in enumerate(young + [(2.05, 2.05), (2.0, -2.0), (-2.0, -2.05)]):
    k = rng.uniform(0.17, 0.21) if i < len(young) else rng.uniform(0.14, 0.16)
    place(f"young_{i}", kinds[(i + 1) % 3], (x, y, height(x, y) - 0.02), rng.uniform(0, 6.28), (k, k, k * rng.uniform(1.0, 1.2)))
# The Old Pine, at the north-west corner of the centre field: far taller than the rest.
place("old_pine", pine(30, 17, 15), (-2.05, 2.05, 0.05), 0.7, (0.42, 0.42, 0.68))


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



# Painted ferns and juniper bushes: cards, so the brushwork stays sharp.
def frond_clump(seed, n=7):
    r = random.Random(seed)
    s = Shape()
    for i in range(n):
        a = i * 2 * math.pi / n + r.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        length = r.uniform(0.42, 0.62)
        mid = out * length * 0.5 + Vector((0, 0, length * r.uniform(0.45, 0.65)))
        tip = out * length + Vector((0, 0, length * r.uniform(0.15, 0.35)))
        w = length * 0.24
        tone = r.uniform(0.8, 1.1)
        t = tuple(min(1.0, c * tone) for c in FERN_TINT)
        up = [Vector((0, 0, 1))] * 4
        s.face([side * w * 0.3, -side * w * 0.3, mid - side * w, mid + side * w], FERN, t,
               [(0.65, 0), (0.35, 0), (0, 0.55), (1, 0.55)], up)
        s.face([mid + side * w, mid - side * w, tip - side * w * 0.5, tip + side * w * 0.5], FERN, t,
               [(1, 0.55), (0, 0.55), (0.2, 1), (0.8, 1)], up)
    return s.mesh(f"frond{seed}")


def bush(seed, cards=22):
    r = random.Random(seed)
    s = Shape()
    for k in range(cards):
        a = k * 2.39996
        d = math.sqrt((k + 0.5) / cards)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        mid = out * d * 0.32 + Vector((0, 0, 0.12 + 0.3 * (1 - d * d) * r.uniform(0.4, 1)))
        size = r.uniform(0.3, 0.42)
        down = (out + Vector((0, 0, r.uniform(-0.6, 0.1)))).normalized()
        base = mid - down * size * 0.5
        pts = [base + side * size * 0.5, base - side * size * 0.5, base - side * size * 0.5 + down * size,
               base + side * size * 0.5 + down * size]
        tone = r.uniform(0.6, 1.0)
        s.face(pts, NEEDLES, tuple(c * tone for c in BUSH_TINT), [(1, 1), (0, 1), (0, 0), (1, 0)],
               [(p + Vector((0, 0, 0.2))).normalized() for p in pts])
    return s.mesh(f"bush{seed}")


def end_uv(c, s_):
    return (0.875 + 0.122 * c, 0.75 + 0.244 * s_)


def cut_end(s, centre, side, up, radius, mat, n=10):
    """A painted cut end: a disc facing side x up."""
    angles = [2 * math.pi * i / n for i in range(n)]
    s.face([centre + (side * math.cos(t) + up * math.sin(t)) * radius for t in angles], mat, (1, 1, 1),
           [end_uv(math.cos(t), math.sin(t)) for t in angles])


def bark_band(s, a, b, ra, rb, mat, v0, v1, n=10):
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    ring = lambda c, r: [c + (x * math.cos(t) + y * math.sin(t)) * r for t in (2 * math.pi * i / n for i in range(n))]
    low, high = ring(a, ra), ring(b, rb)
    for i in range(n):
        j = (i + 1) % n
        u0, u1 = 0.75 * i / n, 0.75 * (i + 1) / n
        s.face([low[i], low[j], high[j], high[i]], mat, (1, 1, 1), [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    return x, y


def log_mesh(length, radius, LOG):
    """A fallen log from the approved log picture, with its sawn branches."""
    s = Shape()
    a, b = Vector((-length / 2, 0, radius)), Vector((length / 2, 0, radius))
    x, y = bark_band(s, a, b, radius, radius * 0.92, LOG, 0.0, 1.0)
    cut_end(s, b, x, y, radius * 0.92, LOG)
    cut_end(s, a, y, x, radius, LOG)
    for along, lean in ((-0.2, 1), (0.22, -1)):
        foot = Vector((along * length, lean * radius * 0.35, radius * 1.85))
        tip = foot + Vector((0.04 * lean, lean * 0.09, 0.13))
        sx, sy = bark_band(s, foot, tip, radius * 0.34, radius * 0.27, LOG, 0.1, 0.3, 6)
        cut_end(s, tip, sx, sy, radius * 0.27, LOG, 6)
    return s.mesh("log")


def mushrooms(seed):
    r = random.Random(seed)
    s = Shape()
    for i in range(4):
        c = Vector((r.uniform(-0.14, 0.14), r.uniform(-0.14, 0.14), 0))
        h, cap = r.uniform(0.07, 0.13), r.uniform(0.045, 0.075)
        tube(s, c, c + Vector((0, 0, h)), 0.018, 0.014, 4, PLAIN, linear((236, 226, 204)), linear((236, 226, 204)))
        colour = linear((204, 84, 48)) if seed % 2 else linear((226, 196, 150))
        ring = [c + Vector((math.cos(t) * cap, math.sin(t) * cap, h)) for t in (2 * math.pi * j / 6 for j in range(6))]
        for j in range(6):
            s.face([ring[j], ring[(j + 1) % 6], c + Vector((0, 0, h + cap * 0.6))], PLAIN, colour)
    return s.mesh("mushrooms")


def scatter(mesh, count, name, lo=1.75, size=(0.7, 1.0), margin=5.6, sink=0.0):
    done = 0
    while done < count:
        x, y = rng.uniform(-margin, margin), rng.uniform(-margin, margin)
        if clear_of_fields(x, y) < lo or math.hypot(x + 2.05, y - 2.05) < 0.5:
            continue
        k = rng.uniform(*size)
        place(f"{name}_{done}", mesh[done % len(mesh)], (x, y, height(x, y) - sink), rng.uniform(0, 6.28), (k, k, k))
        done += 1


scatter([frond_clump(41), frond_clump(42, 6), frond_clump(43, 8)], 60, "fern", size=(0.65, 1.05))
scatter([bush(51), bush(52, 16)], 22, "bush", lo=2.1, size=(0.7, 1.1))
scatter([mushrooms(1), mushrooms(2)], 14, "shroom", size=(0.8, 1.2))
scatter([rocks[0], rocks[1]], 16, "pebble", size=(0.35, 0.7))
for i, (x, y, turn, length) in enumerate(((2.05, -4.2, 1.5, 1.3), (-4.1, -2.0, 0.1, 1.5), (4.3, 2.05, -0.12, 1.2), (-2.0, 4.6, 1.62, 1.0))):
    place(f"log_{i}", log_mesh(length, 0.15, LOGS[i % 3]), (x, y, 0.0), turn)


def stump_mesh(ROUND):
    stump = Shape()
    foot, neck, top = Vector((0, 0, 0)), Vector((0, 0, 0.09)), Vector((0, 0, 0.28))
    bark_band(stump, foot, neck, 0.23, 0.19, ROUND, 0.0, 0.3, 12)
    sx, sy = bark_band(stump, neck, top, 0.19, 0.185, ROUND, 0.3, 1.0, 12)
    cut_end(stump, top, sx, sy, 0.185, ROUND, 12)
    return stump.mesh("stump")


stumps = [stump_mesh(m) for m in ROUNDS]
for i, (x, y) in enumerate(((2.35, 5.0), (-4.7, -2.25), (5.1, -1.75), (-1.55, 1.45))):
    place(f"stump_{i}", stumps[i % 3], (x, y, 0.0), i)

# The Old Pine's great roots, running out along the paths.
roots_shape = Shape()
foot = Vector((-2.05, 2.05, 0.0))
for i, (ax, ay, reach) in enumerate(((1, 0, 1.3), (-1, 0, 1.25), (0, 1, 1.2), (0, -1, 1.1), (0.7, -0.7, 0.55), (-0.7, 0.7, 0.6))):
    d = Vector((ax, ay, 0)).normalized()
    side = Vector((-d.y, d.x, 0))
    p0 = foot + d * 0.12 + Vector((0, 0, 0.22))
    p1 = foot + d * reach * 0.5 + side * 0.1 + Vector((0, 0, 0.09))
    p2 = foot + d * reach - side * 0.05 + Vector((0, 0, -0.01))
    tube(roots_shape, p0, p1, 0.14, 0.08, 6, TRUNK, (0.13, 0.075, 0.045), (0.11, 0.07, 0.045))
    tube(roots_shape, p1, p2, 0.08, 0.02, 6, TRUNK, (0.11, 0.07, 0.045), (0.09, 0.06, 0.04))
place("old_pine_roots", roots_shape.mesh("roots"))

# More of the painters' camp: a canvas awning, a second line of paintings, paint pots.
more = Shape()
for px, py, h in ((-2.75, 1.95, 0.8), (-2.35, 2.35, 0.8), (-3.05, 2.25, 0.58), (-2.65, 2.65, 0.58)):
    tube(more, (px, py, 0), (px, py, h), 0.025, 0.02, 4, PLAIN, WOOD, WOOD)
awning = [Vector((-2.77, 1.91, 0.81)), Vector((-2.31, 2.37, 0.81)), Vector((-2.65, 2.69, 0.59)), Vector((-3.09, 2.23, 0.59))]
more.face(awning, PLAIN, linear((214, 120, 74)))
more.face(awning[::-1], PLAIN, linear((180, 96, 60)))
for i in range(5):
    x = -1.7 + 0.12 * i
    tube(more, (x, 1.5 + 0.03 * (i % 2), 0), (x, 1.5 + 0.03 * (i % 2), 0.08), 0.035, 0.035, 6, PLAIN, paints[i % 3], paints[i % 3])
    more.face([Vector((x + 0.035 * math.cos(t), 1.5 + 0.03 * (i % 2) + 0.035 * math.sin(t), 0.081)) for t in (2 * math.pi * j / 6 for j in range(6))], PLAIN, paints[(i + 1) % 3])
place("painters_awning", more.mesh("awning"))

# --- The north rim: the wood rolls on past the board's north and west edges, into
# the tall peaks along the north (the same slate and snow as the snowy ridge's).
beyond = Shape()
SHADED = material("forestfloor-vcol", "clearing.png")  # darker under the trees
for x0, y0, x1, y1 in ((-12.5, -6, -6, 6), (-12.5, 6, 6, 12.6)):
    u, v = (x1 - x0) / 4, (y1 - y0) / 4
    beyond.face([(x0, y0, -0.02), (x1, y0, -0.02), (x1, y1, -0.02), (x0, y1, -0.02)], SHADED, (0.3, 0.42, 0.34),
                [(0, 0), (u, 0), (u, v), (0, v)])
place("beyond_ground", beyond.mesh("beyond_ground"))


# As tall as the snowy ridge's peaks next door, so the north rim reads as one range (#202).
RIM = ((-10.8, 10.8, 8.0, 3.0, 11), (-7.4, 11.4, 9.8, 3.4, 12), (-3.6, 11.9, 8.2, 3.0, 13),
       (0.2, 11.3, 10.8, 3.4, 14), (3.0, 11.9, 9.0, 2.9, 15))


def range_height(x, y):
    """One soft mountain range along the north rim: each peak a rounded cone with a few
    ridges running down it, joined by saddles, with gentle painted lumps."""
    top = 0.0
    for px, py, h, rr, seed in RIM:
        dx, dy = x - px, (y - py) / 0.62
        d = math.hypot(dx, dy) / (rr * 1.25)
        if d >= 1:
            continue
        a = math.atan2(dy, dx)
        ridge = 0.16 * math.cos(3 * a + seed) + 0.1 * math.cos(5 * a + 2 * seed)
        top = max(top, h * (1 - d) ** (1.25 - ridge))
    lumps = 0.35 * math.sin(x * 0.9 + 1.3) * math.cos(y * 1.1) + 0.2 * math.sin(x * 2.3 + y * 1.7)
    return max(0.0, top + lumps * min(1.0, top / 2))


rim_peaks = Shape()
snow, shade = palette.colour("snow", LAND), palette.colour("snow_shade", LAND)
rock, rock_dark, rock_lit = (palette.colour(k, LAND) for k in ("rock", "rock_shade", "rock_lit"))
X0, X1, Y0, Y1, STEP = -15.0, 7.0, 8.6, 14.2, 0.36
nx, ny = int((X1 - X0) / STEP), int((Y1 - Y0) / STEP)
hts = [[range_height(X0 + i * STEP, Y0 + j * STEP) for i in range(nx + 1)] for j in range(ny + 1)]


def rim_tone(i, j):
    x, y, z = X0 + i * STEP, Y0 + j * STEP, hts[j][i]
    gx = (hts[j][min(i + 1, nx)] - hts[j][max(i - 1, 0)]) / (2 * STEP)
    gy = (hts[min(j + 1, ny)][i] - hts[max(j - 1, 0)][i]) / (2 * STEP)
    up = 1 / math.sqrt(1 + gx * gx + gy * gy)  # 1 on the flat, small on cliffs
    line = 5.0 + 0.6 * math.sin(x * 1.9) + 0.5 * math.sin(y * 2.7 + x)
    lit = max(0.0, min(1.0, 0.5 - 0.35 * gx + 0.25 * gy))  # light from the south-west
    if z > line and up > 0.22:
        return palette.mix(shade, snow, lit)
    if z < 0.4:
        return palette.colour("needle_deep", LAND)
    return palette.mix(rock_dark, rock_lit if z > 3 else rock, lit)


for j in range(ny):
    for i in range(nx):
        quad = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        rim_peaks.face([(X0 + a * STEP, Y0 + b * STEP, hts[b][a] - 0.05) for a, b in quad], PLAIN,
                       [rim_tone(a, b) for a, b in quad])
place("peaks", rim_peaks.mesh("peaks"))

edge_rng = random.Random(33)
stood = []
while len(stood) < 46:  # thickest by the board's edge, thinning into the hills
    if len(stood) % 2:
        x, y = -6.4 - 5.4 * edge_rng.random() ** 1.4, edge_rng.uniform(-5.8, 9.0)
    else:
        x, y = edge_rng.uniform(-11.6, 5.0), 6.4 + 3.6 * edge_rng.random() ** 1.4
    if any((x - a) ** 2 + (y - b) ** 2 < 1.1 for a, b in stood):
        continue
    stood.append((x, y))
    k = edge_rng.uniform(0.2, 0.32)
    place(f"edge_{len(stood)}", kinds[len(stood) % 3], (x, y, -0.02), edge_rng.uniform(0, 6.28),
          (k, k, k * edge_rng.uniform(0.95, 1.2)))

# The wood's animals (land sheet): deer in the mist past the north-west edge, a fox asleep
# by a log, a squirrel on top of an easel, and jays in the Old Pine and on the line post.
deer = [animals.deer(LAND, stag=True), animals.deer(LAND), animals.deer(LAND, grazing=True)]
for i, (x, y, turn) in enumerate(((-7.6, 7.4, -0.5), (-8.6, 6.5, -1.1), (-6.9, 8.6, 0.6))):
    place(f"deer_{i}", deer[i], (x, y, 0.0), turn)
place("fox", animals.fox(LAND, curled=True), (2.0, -5.35, height(2.0, -5.35)), 2.2)
place("squirrel", animals.squirrel(LAND), (-2.75, 1.72, 0.63), -0.4)
jay = animals.bird(LAND)
for i, (x, y, z, turn) in enumerate(((-1.45, 2.6, 0.72, 0.3), (4.25, 2.0, 0.3, -1.4), (-5.85, 4.85, 0.0, 2.0))):
    place(f"jay_{i}", jay, (x, y, z), turn)

bpy.context.view_layer.update()
total = 0
for o in scene.collection.objects:
    if o.type == "MESH":
        o.data.calc_loop_triangles()
        total += len(o.data.loop_triangles)
for k in kinds:
    k.calc_loop_triangles()
print("TRIS land", total, "trees", [len(k.loop_triangles) for k in kinds])

blend = os.path.join(repo, "art/lands/pine_wood/models/pine_wood.blend")
glb = os.path.join(repo, "assets/art/pine_wood/pine_wood.glb")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_cameras=False, export_lights=False)
# Godot takes the land's pictures out of the .glb as pine_wood_<name>.png; keep those in step.
import shutil  # noqa: E402
for f in sorted(os.listdir(tex)):
    if os.path.exists(os.path.join(repo, "assets/art/pine_wood", "pine_wood_" + f)):
        shutil.copyfile(os.path.join(tex, f), os.path.join(repo, "assets/art/pine_wood", "pine_wood_" + f))
if not PREVIEWS:
    raise SystemExit(0)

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
            m = bpy.data.materials.new("twine")  # plain, unlit: no player colour (MJ)
            m.use_nodes = True
            b = m.node_tree.nodes["Principled BSDF"]
            b.inputs["Base Color"].default_value = (*linear((150, 120, 76)), 1)
            b.inputs["Roughness"].default_value = 1
            c.data = child.data.copy()
            c.data.materials[0] = m


for field, kind in ((0, "cross"), (4, "ring"), (8, "cross"), (2, "ring")):
    stamp(roots[kind], field)
for o in new:
    o.hide_render = True

# ---- Preview only, never exported: what the game adds round a land (forest, grass, mist, light). ----
def only(name, mesh, at, turn=0.0, scale=1.0, sz=1.0):
    return place(name, mesh, at, turn, (scale, scale, scale * sz), None)


skirt = Shape()
for x0 in range(-48, 48, 6):
    for y0 in range(-30, 66, 6):
        if -6 <= x0 < 6 and -6 <= y0 < 6:
            continue
        uv = [(0, 0), (1.5, 0), (1.5, 1.5), (0, 1.5)]
        turn = rng.randrange(4)
        skirt.face([(x0, y0, -0.03), (x0 + 6, y0, -0.03), (x0 + 6, y0 + 6, -0.03), (x0, y0 + 6, -0.03)], FLOOR,
                   (1, 1, 1), uv[turn:] + uv[:turn])
only("skirt", skirt.mesh("skirt"), (0, 0, 0))


def cone_tree(seed):
    """A far pine as the paintings draw it: a short orange trunk and jagged, stacked cones."""
    r = random.Random(seed)
    s = Shape()
    tube(s, (0, 0, 0), (0, 0, 2.4), 0.24, 0.16, 4, PLAIN, linear((168, 82, 46)), linear((140, 70, 42)))
    for k, (z, radius, rise) in enumerate(((1.8, 2.1, 3.4), (3.7, 1.75, 3.2), (5.6, 1.35, 3.0), (7.4, 0.95, 2.8))):
        rim = []
        for i in range(10):
            a = 2 * math.pi * (i + 0.5 * k) / 10
            d = radius * (1.0 if i % 2 else 0.68) * r.uniform(0.88, 1.12)  # ragged skirt
            rim.append(Vector((math.cos(a) * d, math.sin(a) * d, z - (0.4 if i % 2 else 0))))
        tip = Vector((0, 0, z + rise))
        green = linear((54, 82, 72)) if k % 2 else linear((62, 92, 76))
        for i in range(10):
            lit = 1.18 if i < 5 else 0.85  # two flat tones, like brush strokes
            s.face([rim[i], rim[(i + 1) % 10], tip], PLAIN, tuple(c * lit for c in green))
    return s.mesh(f"cone{seed}")


cones = [cone_tree(61), cone_tree(62), cone_tree(63)]
taken = []
i = 0
while i < 720:
    x, y = rng.uniform(-36, 36), rng.uniform(-14, 50)
    edge = max(abs(x), abs(y))
    if edge < 7.2 or (y < -6.5 and abs(x) < 9) or any((x - a) ** 2 + (y - b) ** 2 < 1.5 for a, b in taken):
        continue
    taken.append((x, y))
    k = rng.uniform(0.34, 0.5) * (0.55 + 0.45 * min(1, abs(x) / 16) if y > 8 else 1)
    only(f"wood_{i}", kinds[i % 3], (x, y, 0), rng.uniform(0, 6.28), k, rng.uniform(0.95, 1.2))
    i += 1
tuft = Shape()
for k in range(5):
    a = k * 1.3
    d_, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0)) * 0.018
    base = d_ * 0.04
    tip = d_ * 0.13 + Vector((0, 0, 0.17))
    col = linear((150, 186, 70)) if k % 2 else linear((116, 158, 56))
    tuft.face([base + side, base - side, tip], PLAIN, col)
    tuft.face([tip, base - side, base + side], PLAIN, col)
tuft_mesh = tuft.mesh("tuft")
n = 0
while n < 2600:
    x, y = rng.uniform(-9, 9), rng.uniform(-9, 9)
    inside = max(abs(x), abs(y)) < 6
    lane = min(min(abs(x - c) for c in (-6, -2, 2, 6)), min(abs(y - c) for c in (-6, -2, 2, 6))) < 0.45
    if inside and (lane or clear_of_fields(x, y) < 1.55):
        continue
    only(f"tuft_{n}", tuft_mesh, (x, y, height(x, y) if inside else 0), rng.uniform(0, 6.28), rng.uniform(0.6, 1.2))
    n += 1


def soft(name, colour, strength, streaks=False):
    """A see-through glowing material that fades to nothing at a card's edges."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.surface_render_method = "BLENDED"
    n_, link = m.node_tree.nodes, m.node_tree.links.new
    n_.remove(n_["Principled BSDF"])
    uv = n_.new("ShaderNodeUVMap")
    sub = n_.new("ShaderNodeVectorMath")
    sub.operation = "SUBTRACT"
    sub.inputs[1].default_value = (0.5, 0.5, 0)
    link(uv.outputs["UV"], sub.inputs[0])
    length = n_.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    link(sub.outputs[0], length.inputs[0])
    fade = n_.new("ShaderNodeMapRange")
    fade.interpolation_type = "SMOOTHSTEP"
    fade.inputs["From Min"].default_value, fade.inputs["From Max"].default_value = 0.5, 0.05
    link(length.outputs["Value"], fade.inputs["Value"])
    noise_ = n_.new("ShaderNodeTexNoise")
    noise_.inputs["Scale"].default_value = 0.35
    pos = n_.new("ShaderNodeNewGeometry")
    link(pos.outputs["Position"], noise_.inputs["Vector"])
    mul = n_.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    link(fade.outputs["Result"], mul.inputs[0])
    link(noise_.outputs["Fac"], mul.inputs[1])
    amount = n_.new("ShaderNodeMath")
    amount.operation = "MULTIPLY"
    amount.inputs[1].default_value = strength
    link(mul.outputs[0], amount.inputs[0])
    clear, glow, mix = n_.new("ShaderNodeBsdfTransparent"), n_.new("ShaderNodeEmission"), n_.new("ShaderNodeMixShader")
    glow.inputs["Color"].default_value = (*colour, 1)
    link(amount.outputs[0], mix.inputs["Fac"])
    link(clear.outputs[0], mix.inputs[1])
    link(glow.outputs[0], mix.inputs[2])
    link(mix.outputs[0], n_["Material Output"].inputs["Surface"])
    return m


def card(name, mat, centre, width, height_, direction=None):
    c = Vector(centre)
    up = Vector(direction).normalized() if direction else Vector((0, 0, 1))
    side = Vector((1, 0, 0))
    s = Shape()
    pts = [c - side * width / 2 - up * height_ / 2, c + side * width / 2 - up * height_ / 2,
           c + side * width / 2 + up * height_ / 2, c - side * width / 2 + up * height_ / 2]
    s.face(pts, mat, (1, 1, 1), [(0, 0), (1, 0), (1, 1), (0, 1)])
    o = only(name, s.mesh(name), (0, 0, 0))
    o.visible_shadow = False
    return o


mist = soft("mist", linear((206, 216, 222)), 1.5)
for i, (y, z, count) in enumerate(((10, 1.0, 9), (17, 1.6, 10), (27, 2.2, 10), (40, 3.0, 9))):
    for k in range(count):
        card(f"mist_{i}_{k}", mist, (rng.uniform(-32, 32), y + rng.uniform(-2, 2), z + 1.6), rng.uniform(9, 16), rng.uniform(2.4, 3.6))
shaft = soft("shaft", linear((255, 214, 128)), 0.42)
for i, (x, y, w) in enumerate(((-3.6, 4.0, 1.5), (-1.9, 3.0, 0.9), (0.4, 5.5, 2.0), (-5.0, 1.0, 1.1))):
    card(f"shaft_{i}", shaft, (x, y, 3.6), w, 9.0, (-0.45, 0, 1))
hills = Shape()
for i in range(40):
    x = -100 + i * 5
    h0, h1 = (4 + 2.4 * math.sin(j * 0.55) + 1.2 * math.sin(j * 1.3) for j in (i, i + 1))
    hills.face([(x, 64, -1), (x + 5, 64, -1), (x + 5, 64, h1), (x, 64, h0)], PLAIN, linear((112, 140, 166)))
only("hills", hills.mesh("hills"), (0, 0, 0))

scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.55, 0.66, 0.78, 1)
coords = world.node_tree.nodes.new("ShaderNodeTexCoord")
stretch = world.node_tree.nodes.new("ShaderNodeMapping")
stretch.inputs["Scale"].default_value = (1.6, 1.6, 5.0)
clouds = world.node_tree.nodes.new("ShaderNodeTexNoise")
clouds.inputs["Scale"].default_value, clouds.inputs["Detail"].default_value = 1.6, 7
ramp = world.node_tree.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.46, (*linear((148, 182, 208)), 1)
ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.62, (*linear((246, 232, 208)), 1)
wl = world.node_tree.links.new
wl(coords.outputs["Generated"], stretch.inputs["Vector"])
wl(stretch.outputs["Vector"], clouds.inputs["Vector"])
wl(clouds.outputs["Fac"], ramp.inputs["Fac"])
wl(ramp.outputs["Color"], bg.inputs["Color"])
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
# Painted distance, as in the concept pictures: everything fades to a soft blue-grey with distance.
HAZE = linear((150, 174, 188))
for m in bpy.data.materials:
    if not m.use_nodes or "Principled BSDF" not in m.node_tree.nodes:
        continue
    n, link = m.node_tree.nodes, m.node_tree.links.new
    b = n["Principled BSDF"]
    if b.inputs["Emission Strength"].default_value and b.inputs["Emission Color"].default_value[0] > 0:
        continue
    pos = n.new("ShaderNodeNewGeometry")
    xyz = n.new("ShaderNodeSeparateXYZ")
    link(pos.outputs["Position"], xyz.inputs[0])
    fade = n.new("ShaderNodeMapRange")
    fade.interpolation_type = "SMOOTHSTEP"
    fade.inputs["From Min"].default_value, fade.inputs["From Max"].default_value = 5, 48  # metres north
    fade.inputs["To Max"].default_value = 0.82
    link(xyz.outputs["Y"], fade.inputs["Value"])
    keep = n.new("ShaderNodeMix")
    keep.data_type = "RGBA"
    link(fade.outputs["Result"], keep.inputs["Factor"])
    base = b.inputs["Base Color"]
    if base.is_linked:
        link(base.links[0].from_socket, keep.inputs["A"])
    else:
        keep.inputs["A"].default_value = base.default_value
    keep.inputs["B"].default_value = (0, 0, 0, 1)
    link(keep.outputs["Result"], base)
    b.inputs["Emission Color"].default_value = (*HAZE, 1)
    link(fade.outputs["Result"], b.inputs["Emission Strength"])

for name, tilt, size, look, ortho in (("top", 0, (1100, 1100), 0, 12.3), ("slant", 71, (1600, 960), 2.6, None), ("painting", 79, (1600, 912), 3.4, None), ("far", 52, (1600, 960), 0, None)):
    t = math.radians(tilt)
    camera.rotation_euler = (t, 0, 0)
    if ortho:
        cam.type, cam.ortho_scale, dist = "ORTHO", ortho, 30
    else:
        cam.type, cam.lens, dist = "PERSP", 36, 20
    camera.location = (0, -dist * math.sin(t) + (1.0 if name == "slant" else 0), look + dist * math.cos(t))
    if name == "painting":  # low and wide, with sky, like the concept pictures
        cam.lens = 30
        camera.location = (0, -19.0, 8.6)
        camera.rotation_euler = (math.radians(77), 0, 0)
        sun.data.energy, sun.data.color = 3.4, (1.0, 0.78, 0.52)
        sun.rotation_euler = (math.radians(62), 0, math.radians(52))
    if name == "far":  # zoomed out, or seen from another board: every pine is a simple cone
        for i, o in enumerate(o for o in scene.collection.objects if o.name.startswith(("wood_", "tree_", "young_"))):  # the Old Pine stays itself
            o.data = cones[i % 3]
        for k in range(150):  # trees in front too, clear of the board
            x, y = rng.uniform(-34, 34), rng.uniform(-30, -8.5)
            if abs(x) > 8 or y < -15:
                only(f"front_{k}", cones[k % 3], (x, y, 0), rng.uniform(0, 6.28), rng.uniform(0.34, 0.5), 1.1)
        cam.lens = 38
        camera.location = (0, -36.0, 33.0)
        camera.rotation_euler = (math.radians(49), 0, 0)
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(repo, f"art/lands/pine_wood/renders/pine_wood_3d_{name}.png")
    bpy.ops.render.render(write_still=True)
