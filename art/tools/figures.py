"""Soft, rounded figures for every land: villagers, animals and other living things.

A figure is a few soft parts (balls, ellipsoids and capsules) melted into one smooth
skin with Blender's metaballs, cut down to a triangle budget, coloured part by part
with vertex colours and shaded smooth. Hard things they hold or wear (a hat brim, a
brush, an easel) are added as ordinary smooth meshes.

    fig = Figure("pip")
    fig.ball((0, 0, 0.8), 0.13, colour("skin_2"))
    fig.capsule((0, 0, 0.3), (0, 0, 0.6), 0.12, colour("madder"))
    mesh = fig.mesh(tris=800, material=VCOL)

Runs inside Blender (bpy). Units are metres, Z up, the figure's front facing +Y.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

_count = [0]


def vcol_material(name="figure-vcol"):
    """The shared vertex-colour material: Godot uses vertex colours when a material's
    name ends in -vcol."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Specular IOR Level"].default_value = 0
    a = n.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    link(a.outputs["Color"], bsdf.inputs["Base Color"])
    return m


class _Part:
    def __init__(self, a, b, radius, colour, scale=(1, 1, 1), stiffness=None, blend=True):
        self.a, self.b = Vector(a), Vector(b)
        self.radius, self.colour = radius, tuple(colour)
        self.scale = Vector(scale)
        self.stiffness, self.blend = stiffness, blend

    def distance(self, p):
        """Roughly how far p is outside this part's surface."""
        ab = self.b - self.a
        t = 0.0 if ab.length < 1e-9 else max(0.0, min(1.0, (p - self.a).dot(ab) / ab.length_squared))
        d = p - (self.a + ab * t)
        d = Vector((d.x / self.scale.x, d.y / self.scale.y, d.z / self.scale.z))
        return d.length - self.radius


class Figure:
    """Soft parts melted into one skin, plus hard pieces."""

    def __init__(self, name, resolution=0.022, stiffness=4.0, threshold=0.6):
        self.name = name
        self.resolution = resolution
        self.parts = []
        self.hard = Hard()
        self.stiffness, self.threshold = stiffness, threshold
        # A metaball's field falls off as stiffness * (1 - (d / R)^2)^3, so its surface sits
        # inside its radius R. Grow R so each part's surface is where it was asked for.
        self.grow = 1 / math.sqrt(1 - (threshold / stiffness) ** (1 / 3))

    def ball(self, centre, radius, colour, scale=(1, 1, 1), stiffness=None):
        self.parts.append(_Part(centre, centre, radius, colour, scale, stiffness))
        return self

    def capsule(self, a, b, radius, colour, stiffness=None):
        self.parts.append(_Part(a, b, radius, colour, (1, 1, 1), stiffness))
        return self

    def limb(self, points, radii, colour, stiffness=None):
        """A chain of capsules through points, tapering through radii."""
        for (a, b), (ra, rb) in zip(zip(points, points[1:]), zip(radii, radii[1:])):
            self.capsule(a, b, (ra + rb) / 2, colour, stiffness)
        return self

    def _skin(self):
        _count[0] += 1
        mb = bpy.data.metaballs.new(f"mb{_count[0]}")
        mb.resolution = mb.render_resolution = self.resolution
        mb.threshold = self.threshold
        for p in self.parts:
            ab = p.b - p.a
            if ab.length < 1e-6:
                e = mb.elements.new(type="ELLIPSOID")
                e.co = p.a
                e.radius = p.radius * self.grow
                e.size_x, e.size_y, e.size_z = p.scale.x, p.scale.y, p.scale.z
            else:
                e = mb.elements.new(type="CAPSULE")
                e.co = (p.a + p.b) / 2
                e.radius = p.radius * self.grow
                e.size_x = ab.length / 2
                e.rotation = Vector((1, 0, 0)).rotation_difference(ab.normalized())
            e.stiffness = p.stiffness or self.stiffness
        # Each figure is its own metaball family (the object's base name), so they never melt together.
        ob = bpy.data.objects.new(f"mbfam{_count[0]}", mb)
        bpy.context.scene.collection.objects.link(ob)
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        bpy.data.objects.remove(ob)
        bpy.data.metaballs.remove(mb)
        return me

    def mesh(self, tris=800, material=None, name=None, on_skin=None):
        """The finished mesh: skin cut to about `tris` triangles (hard pieces on top),
        coloured by the nearest part, shaded smooth. on_skin(surface) runs once the skin
        exists, to stick hard pieces (eyes, buttons) onto it: surface(x, z) is how far
        the skin reaches forward (+Y) at that point."""
        material = material or vcol_material()
        skin = self._skin()
        bm = bmesh.new()
        bm.from_mesh(skin)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        have = len(bm.faces)
        budget = max(60, tris - self.hard.triangles())
        if have > budget:
            bm.to_mesh(skin)
            bm.free()
            ob = bpy.data.objects.new("dec", skin)
            bpy.context.scene.collection.objects.link(ob)
            mod = ob.modifiers.new("dec", "DECIMATE")
            mod.ratio = budget / have
            dg = bpy.context.evaluated_depsgraph_get()
            cut = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            bpy.data.objects.remove(ob)
            bpy.data.meshes.remove(skin)
            skin = cut
            bm = bmesh.new()
            bm.from_mesh(skin)
        bm.verts.ensure_lookup_table()
        colours = []
        for v in bm.verts:
            near = min(self.parts, key=lambda p: p.distance(v.co))
            colours.append(near.colour)
        me = bpy.data.meshes.new(name or self.name)
        bm.to_mesh(me)
        bm.free()
        bpy.data.meshes.remove(skin)
        me.materials.append(material)
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for poly in me.polygons:
            poly.use_smooth = True
            for li in poly.loop_indices:
                col.data[li].color = (*colours[me.loops[li].vertex_index], 1)
        if on_skin:
            pts = [v.co.copy() for v in me.vertices]

            def surface(x, z, r=0.02):
                near = [p.y for p in pts if abs(p.x - x) < r and abs(p.z - z) < r]
                return max(near) if near else 0.0

            on_skin(surface)
        if self.hard.faces:
            hard = self.hard.mesh("hard", material)
            me = join([me, hard], name or self.name)
        return me


class Hard:
    """Hard pieces: lathed discs and brims, tubes, boxes, each shaded smooth where round."""

    def __init__(self):
        self.verts, self.faces, self.cols, self.smooth = [], [], [], []

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    def face(self, pts, colour, smooth=True):
        first = len(self.verts)
        self.verts += [tuple(p) for p in pts]
        self.faces.append(tuple(range(first, first + len(pts))))
        self.cols.append(tuple(colour))
        self.smooth.append(smooth)

    def lathe(self, profile, colour, centre=(0, 0, 0), n=16, turn=None, cap=True):
        """Spin a profile of (radius, height) points round the Z axis (then turn it)."""
        c = Vector(centre)
        m = turn or Matrix.Identity(3)
        rings = [[c + m @ Vector((math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r, z))
                  for i in range(n)] for r, z in profile]
        for low, high in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                self.face([low[i], low[j], high[j], high[i]], colour)
        if cap and profile[-1][0] > 1e-4:
            self.face(rings[-1], colour)
        if cap and profile[0][0] > 1e-4:
            self.face(rings[0][::-1], colour)

    def tube(self, a, b, ra, rb, colour, n=6, caps=True):
        a, b = Vector(a), Vector(b)
        z = (b - a).normalized()
        x = z.orthogonal().normalized()
        y = z.cross(x)
        ring = lambda c, r: [c + (x * math.cos(t) + y * math.sin(t)) * r for t in (2 * math.pi * i / n for i in range(n))]
        low, high = ring(a, ra), ring(b, rb)
        for i in range(n):
            j = (i + 1) % n
            self.face([low[i], low[j], high[j], high[i]], colour)
        if caps:
            self.face(high, colour)
            self.face(low[::-1], colour)

    def box(self, centre, size, colour, turn=None, smooth=False):
        c, h = Vector(centre), Vector(size) / 2
        m = turn or Matrix.Identity(3)
        corners = [c + m @ Vector((x * h.x, y * h.y, z * h.z)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        for quad in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.face([corners[i] for i in quad], colour, smooth)

    def sphere(self, centre, radius, colour, n=8):
        rows = max(3, n // 2)
        prof = [(math.sin(math.pi * k / rows) * radius, -math.cos(math.pi * k / rows) * radius) for k in range(rows + 1)]
        self.lathe(prof, colour, centre, n, cap=False)

    def mesh(self, name, material=None):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        me.materials.append(material or vcol_material())
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for poly, c, s in zip(me.polygons, self.cols, self.smooth):
            poly.use_smooth = s
            for li in poly.loop_indices:
                col.data[li].color = (*c, 1)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.to_mesh(me)
        bm.free()
        return me


def join(meshes, name):
    """One mesh from several (materials and colours kept)."""
    obs = []
    for me in meshes:
        ob = bpy.data.objects.new("j", me)
        bpy.context.scene.collection.objects.link(ob)
        obs.append(ob)
    bm = bmesh.new()
    for ob in obs:
        bm.from_mesh(ob.data)
    out = bpy.data.meshes.new(name)
    # bmesh.from_mesh drops materials beyond the first; joined figures share one material.
    bm.to_mesh(out)
    bm.free()
    for m in meshes[0].materials:
        out.materials.append(m)
    for ob in obs:
        bpy.data.objects.remove(ob)
    for me in meshes:
        bpy.data.meshes.remove(me)
    return out


def soften(mesh, merge=1e-4, smooth=True):
    """Weld a mesh's loose corners and shade it smooth, so rounded things look round
    instead of faceted. Vertex colours and UVs stay per corner, so nothing else changes."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = smooth
    return mesh
