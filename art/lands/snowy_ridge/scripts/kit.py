"""Small helpers the snowy ridge land and marks scripts share."""
import math, random
import bpy
import bmesh
from mathutils import Matrix, Vector


def linear(rgb):
    return tuple(((c / 255 + 0.055) / 1.055) ** 2.4 for c in rgb)


def material(name, picture=None, emit=0.0):
    """Vertex colours, or one picture."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    if picture:
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(picture)
        out = t.outputs["Color"]
    else:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        out = a.outputs["Color"]
    link(out, bsdf.inputs["Base Color"])
    if emit:
        link(out, bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


class Shape:
    """Faces with a material, a colour and a UV per corner, gathered into one mesh."""

    def __init__(self):
        self.verts, self.faces, self.mats, self.cols, self.uvs = [], [], [], [], []

    def face(self, points, mat, colour, uvs=None):
        """colour: one colour, or a list with one per corner."""
        first = len(self.verts)
        self.verts += [tuple(p) for p in points]
        self.faces.append(tuple(range(first, first + len(points))))
        self.mats.append(mat)
        self.cols.append(colour)
        self.uvs.append(uvs or [(0, 0)] * len(points))

    def mesh(self, name, soft=True):
        """The mesh. soft: faces that meet share their corners and shade smooth, with sharp
        edges kept where faces meet at more than 50 degrees (box corners, cut ends), so round
        things look round instead of faceted. Colours and UVs stay per corner. A second face on the
        same corners, turned the other way (the back of a leaf or a sail), keeps corners of its own:
        welded to the first, one of the two would be lost, and the leaf could be seen through."""
        verts, faces, mats, cols, uvs = self.verts, self.faces, self.mats, self.cols, self.uvs
        if soft:
            verts, faces, mats, cols, uvs, seen, taken = [], [], [], [], [], {}, set()
            for f, m, c, uv in zip(self.faces, self.mats, self.cols, self.uvs):
                out, keep, corner = [], [], []
                per = c if isinstance(c, list) else [c] * len(f)
                spots = [tuple(round(c_, 5) for c_ in self.verts[i]) for i in f]
                back = frozenset(spots) in taken
                taken.add(frozenset(spots))
                for i, u, cc, key in zip(f, uv, per, spots):
                    key = (key, back)
                    if key not in seen:
                        seen[key] = len(verts)
                        verts.append(self.verts[i])
                    if seen[key] not in out:  # a corner that welds onto another drops out
                        out.append(seen[key])
                        keep.append(u)
                        corner.append(cc)
                if len(out) >= 3:
                    faces.append(tuple(out))
                    mats.append(m)
                    cols.append(corner)
                    uvs.append(keep)
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        used = list(dict.fromkeys(mats))
        for m in used:
            me.materials.append(m)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv = me.uv_layers.new().data
        for f, m, colour, uvs in zip(me.polygons, mats, cols, uvs):
            f.material_index = used.index(m)
            for k, li in enumerate(f.loop_indices):
                col.data[li].color = (*(colour[k] if isinstance(colour, list) else colour), 1)
                uv[li].uv = uvs[k]
        if soft:
            for poly in me.polygons:
                poly.use_smooth = True
            me.set_sharp_from_angle(angle=math.radians(50))
        return me


def tube(s, a, b, ra, rb, n, mat, colour):
    """A tapered tube from a to b."""
    a, b = Vector(a), Vector(b)
    z = (b - a).normalized()
    x = z.orthogonal().normalized()
    y = z.cross(x)
    ring = lambda c, r: [c + (x * math.cos(t) + y * math.sin(t)) * r for t in (2 * math.pi * i / n for i in range(n))]
    low, high = ring(a, ra), ring(b, rb)
    for i in range(n):
        j = (i + 1) % n
        s.face([low[i], low[j], high[j], high[i]], mat, colour)


def box(s, centre, size, mat, colour, turn=None, jitter=0.0, rng=random):
    """A box; jitter roughens its corners like a hand-cut block. Lit faces are paler."""
    c, h = Vector(centre), Vector(size) / 2
    corners = []
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                p = Vector((x * h.x, y * h.y, z * h.z))
                p += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * jitter
                corners.append((turn @ p if turn else p) + c)
    for quad, tone in zip(((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)),
                          (0.82, 1.0, 0.9, 0.95, 0.7, 1.12)):
        s.face([corners[i] for i in quad], mat, tuple(min(1.0, v * tone) for v in colour))


def blob(s, centre, radius, mat, colour, squash=0.7, seed=1, rough=0.22, above=None, snow=None):
    """A lumpy rock or heap. Faces above `above` (a share of the height) take the snow colour."""
    r = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)
    c = Vector(centre)
    for v in bm.verts:
        v.co *= r.uniform(1 - rough, 1 + rough)
        v.co.z = max(0.0, v.co.z * squash + radius * 0.3)
    top = max(v.co.z for v in bm.verts)
    for f in bm.faces:
        k = r.uniform(0.85, 1.12)
        is_snow = snow is not None and f.calc_center_median().z > top * above and f.normal.z > 0.2
        base = snow if is_snow else colour
        s.face([v.co + c for v in f.verts], mat, base if is_snow else tuple(x * k for x in base))
    bm.free()


def disc(s, centre, rx, ry, mat, colour, n=20, wobble=0.0, seed=1):
    r = random.Random(seed)
    c = Vector(centre)
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        k = 1 + r.uniform(-wobble, wobble)
        pts.append(c + Vector((math.cos(a) * rx * k, math.sin(a) * ry * k, 0)))
    for i in range(n):
        s.face([c, pts[i], pts[(i + 1) % n]], mat, colour)
