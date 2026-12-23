"""Builds one villager: a big round head, a tunic, short legs and real arms.

One mesh and one material each, coloured with vertex colours. Nothing is rigged: every
corner says which part it belongs to (PARTS) in its UV, and assets/art/villagers/
villager.gdshader turns the parts round the joints below. The joints are the same for
everyone, so change them there too.

Runs inside Blender (bpy). Metres, Z up, the front facing +Y, feet at the origin.
"""
import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../tools"))
from figures import Hard, vcol_material  # noqa: E402

PARTS = {"body": 0, "head": 1, "arm_l": 2, "arm_r": 3, "leg_l": 4, "leg_r": 5}
SHOULDER, HIP, NECK = (0.085, 0, 0.475), (0.062, 0, 0.23), (0, 0, 0.53)
HEAD, R = Vector((0, 0.01, 0.69)), 0.185
HAND_L, HAND_R = Vector((-0.215, 0.05, 0.265)), Vector((0.235, 0.12, 0.35))
WOOD, STEEL, BRASS, INK, DARK = "8a5a34", "aab4c2", "d9a441", "2a2230", "4a3326"


def col(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def blend(a, b, t):
    return tuple(x * (1 - t) + y * t for x, y in zip(a, b))


def turn(angle, axis):
    return Matrix.Rotation(angle, 3, axis)


class Shape(Hard):
    """Hard pieces that remember which part of the body they move with."""

    def __init__(self):
        super().__init__()
        self.part, self.parts = "body", []

    def face(self, pts, colour, smooth=True):
        super().face(pts, colour, smooth)
        self.parts.append(PARTS[self.part])

    def loft(self, rings, colour):
        n = len(rings[0])
        for low, high in zip(rings, rings[1:]):
            for i in range(n):
                j, pts = (i + 1) % n, []
                for q in (low[i], low[j], high[j], high[i]):
                    if all((Vector(q) - Vector(o)).length > 1e-6 for o in pts):
                        pts.append(q)
                if len(pts) > 2:
                    self.face(pts, colour(sum(map(Vector, pts), Vector()) / len(pts)) if callable(colour) else colour)

    def ball(self, c, r, colour, n=7, rows=4, m=None):
        c, m = Vector(c), m or Matrix.Identity(3)
        r = (r, r, r) if isinstance(r, (int, float)) else r
        self.loft([[c + m @ Vector((r[0] * math.sin(math.pi * k / rows) * math.cos(2 * math.pi * i / n),
                                    r[1] * math.sin(math.pi * k / rows) * math.sin(2 * math.pi * i / n),
                                    -r[2] * math.cos(math.pi * k / rows))) for i in range(n)]
                   for k in range(rows + 1)], colour)

    def rod(self, a, b, r, colour, n=5, r2=None):
        self.tube(a, b, r, r if r2 is None else r2, colour, n)

    def finish(self, name):
        me = self.mesh(name, vcol_material("villager-vcol"))
        uv = me.uv_layers.new(name="part")
        for poly, part in zip(me.polygons, self.parts):
            for li in poly.loop_indices:
                uv.data[li].uv = ((part + 0.5) / 8, 0.5)
        return me


# --- Hats. Each sits on the head at c, with radius r. ---------------------------------

def brim(s, c, r, reach, drop, wave, crown, colour, n=14):
    x, y, z = c
    ring = lambda t, dz: [Vector((x + r * (0.8 + reach * t) * math.cos(a), y + r * (0.8 + reach * t) * math.sin(a),
                                  z + r * (0.47 - drop * t + 0.09 * t * math.sin(wave * a + 0.6)) + dz))
                          for a in (2 * math.pi * i / n for i in range(n))]
    s.loft([ring(0, -0.012), ring(1, -0.012), ring(1, 0), ring(0, 0)], colour)
    s.lathe([(q * r, h * r) for q, h in crown], colour, c, 12, cap=False)


def hat(s, who, c, r):
    kind = who["hat"]
    if not kind:
        return
    x, y, z = c
    colour, coat, trim = col(who["hat_col"] or who["coat"]), col(who["coat"]), col(who["trim"])
    dome = lambda low=0.3, high=1.12, out=1.05, tint=colour: s.lathe(
        [(r * out, r * low), (r * out * 0.93, r * 0.62), (r * 0.62, r * 0.98), (0.001, r * high)], tint, c, 12, cap=False)
    band = lambda tint, low=0.34, high=0.52, out=1.08: s.lathe([(r * out, r * low), (r * out, r * high)], tint, c, 12, cap=False)
    if kind in ("straw", "reed", "veil"):
        brim(s, c, r, 1.2 if kind != "reed" else 1.35, 0.06 if kind != "reed" else 0, 3 if kind != "reed" else 2,
             [(1.02, 0.42), (0.97, 0.88), (0.68, 1.18), (0.001, 1.25)] if kind != "reed" else [(1.02, 0.46), (0.95, 0.75), (0.6, 0.97), (0.001, 1.03)], colour)
        band(coat if kind != "reed" else col("5d8a4a"), 0.47, 0.66, 1.05)
        if "smudges" in who["extras"]:
            for i, h in enumerate(("d8483e", "3c78c8", "f4f0e4", "e8842c", "6a4aa8", "3f9f6a")):
                a, q = i * 2.4, r * (1.25 + 0.28 * (i % 3))
                s.ball((x + q * math.cos(a), y + q * math.sin(a), z + r * 0.5), (r * 0.14, r * 0.14, r * 0.05), col(h), 5, 2)
        if kind == "veil":
            n = 10
            ring = lambda q, h: [Vector((x + r * q * math.cos(a), y + r * q * math.sin(a), z + r * h)) for a in (math.pi * (0.92 + 1.16 * i / (n - 1)) for i in range(n))]
            a, b = ring(1.5, 0.42), ring(1.3, -1.15)
            for i in range(n - 1):
                s.face([a[i], a[i + 1], b[i + 1], b[i]], col("fbf6e8"))
                s.face([b[i], b[i + 1], a[i + 1], a[i]], col("e6dfcc"))
    elif kind in ("hood", "cowl"):
        back = (x, y - r * 0.16, z)
        s.lathe([(r * 1.0, -r * 0.6), (r * 1.15, -r * 0.1), (r * 1.12, r * 0.45), (r * 0.8, r * 0.95), (0.001, r * (1.25 if kind == "hood" else 1.5))],
                coat if kind == "hood" else colour, back, 12, cap=False, turn=turn(0.0 if kind == "hood" else 0.18, "X"))
        n = 9 if kind == "hood" else 0
        for i in range(n):
            a = 2 * math.pi * (i + 0.5) / n
            s.ball((x + r * 0.9 * math.cos(a), y + r * 0.52, z + r * 0.06 + r * 0.9 * math.sin(a)), (r * 0.37, r * 0.27, r * 0.37), trim, 6, 4)
        if kind == "cowl":
            ring = lambda q, d: [Vector((x + r * q * math.cos(a), y + r * d, z + r * 0.08 + r * q * math.sin(a))) for a in (2 * math.pi * i / 12 for i in range(12))]
            s.loft([ring(1.2, 0.05), ring(1.1, 0.62), ring(0.9, 0.7), ring(0.74, 0.6)], colour)
    elif kind in ("goggles", "headscarf", "bandana", "helmet"):
        dome(0.12 if kind != "bandana" else 0.28)
        if kind in ("headscarf", "bandana"):
            band(trim if kind == "headscarf" else colour, 0.16 if kind == "headscarf" else 0.28, 0.34 if kind == "headscarf" else 0.4)
            s.ball((x - r * 0.35 * (kind == "bandana"), y - r * 1.12, z + r * 0.2), r * 0.22, colour, 5, 3)
            for k in (-1, 1):
                s.ball((x + k * r * 0.24 - r * 0.35 * (kind == "bandana"), y - r * 1.3, z - r * 0.12), (r * 0.15, r * 0.1, r * 0.36), colour, 5, 3, turn(-k * 0.5, "Y"))
        else:
            band(col(DARK), 0.36, 0.52, 1.1)
            tip = turn(-math.pi / 2 + 0.35, "X")
            for k in (-1, 1):
                g = Vector((x + k * r * 0.4, y + r * 0.88, z + r * 0.52))
                s.lathe([(r * 0.33, 0), (r * 0.35, r * 0.2), (r * 0.24, r * 0.23)], col(BRASS), g, 8, tip, cap=False)
                s.ball(g + tip @ Vector((0, 0, r * 0.2)), (r * 0.25, r * 0.25, r * 0.08), col("9fe0ea"), 6, 2, tip)
        if kind == "helmet":
            s.loft([[Vector((x + dx * r, y + r * 1.02 * math.cos(a), z + r * (0.12 + 1.03 * math.sin(a)))) for dx in (-0.12, 0.12)] for a in (0.35 + i * 0.4 for i in range(7))], trim)
    elif kind == "tricorn":
        n = 18
        k = lambda a: 0.5 + 0.5 * math.cos(3 * (a - math.pi / 2))
        ring = lambda t, d: [Vector((x + r * (0.95 + t * (0.35 + 0.75 * k(a))) * math.cos(a), y + r * (0.95 + t * (0.35 + 0.75 * k(a))) * math.sin(a),
                                     z + r * (0.38 + t * (0.72 - 0.7 * k(a)) + d))) for a in (2 * math.pi * i / n for i in range(n))]
        s.loft([ring(0, -0.05), ring(1, -0.05)], colour)
        s.loft([ring(1, -0.05), ring(1.03, 0.08)], trim)
        s.loft([ring(1.03, 0.08), ring(0, 0.02)], colour)
        s.lathe([(r * 0.98, r * 0.36), (r * 0.95, r * 0.75), (r * 0.6, r * 1.02), (0.001, r * 1.05)], colour, c, 10, cap=False)
    elif kind in ("cap", "beret", "feathercap"):
        if kind == "beret":
            m = turn(0.22, "Y")
            s.lathe([(r * 0.98, r * 0.4), (r * 1.3, r * 0.62), (r * 1.15, r * 0.86), (r * 0.5, r * 1.02), (0.001, r * 1.04)], colour, c, 12, m, cap=False)
            s.rod(Vector(c) + m @ Vector((0, 0, r)), Vector(c) + m @ Vector((0, 0, r * 1.22)), r * 0.05, colour, 4)
        else:
            dome(0.34, 0.98, 1.08)
            a = [math.pi * (0.15 + 0.7 * i / 6) for i in range(7)]
            inner = [Vector((x + r * 1.0 * math.cos(t), y + r * 1.0 * math.sin(t), z + r * 0.42)) for t in a]
            outer = [Vector((x + r * 1.15 * math.cos(t), y + r * 1.62 * math.sin(t), z + r * 0.3)) for t in a]
            for i in range(6):
                s.face([inner[i], outer[i], outer[i + 1], inner[i + 1]][::-1], colour)
                s.face([inner[i], outer[i], outer[i + 1], inner[i + 1]], colour)
        if kind == "feathercap":
            for k in (0, 1):
                s.ball((x + r * 1.0, y - r * (0.2 + 0.3 * k), z + r * (1.05 - 0.1 * k)), (r * 0.06, r * 0.15, r * 0.5), col(("3c78c8", "f4f0e4")[k]), 5, 3, turn(-0.35 - 0.3 * k, "X"))
    elif kind == "beanie":
        dome(0.25, 1.25)
        band(trim, 0.22, 0.48, 1.12)
        s.ball((x, y, z + r * 1.32), r * 0.24, trim, 6, 3)
    elif kind == "bakercap":
        band(colour, 0.35, 0.75, 1.02)
        s.ball((x, y, z + r * 1.02), (r * 1.22, r * 1.22, r * 0.5), colour, 10, 5)
    elif kind == "tophat":
        brim(s, c, r, 0.62, 0, 1, [(0.92, 0.45), (0.86, 1.2), (0.95, 1.75), (0.001, 1.77)], colour)
        band(trim, 0.5, 0.75, 0.96)
    elif kind == "souwester":
        n = 14
        ring = lambda t: [Vector((x + r * (0.9 + 0.55 * t) * math.cos(a), y + r * (0.9 + (0.45 if math.sin(a) > 0 else 1.0) * t) * math.sin(a),
                                  z + r * (0.45 - t * (0.12 if math.sin(a) > 0 else 0.6)))) for a in (2 * math.pi * i / n for i in range(n))]
        under = [v - Vector((0, 0, 0.01)) for v in ring(1)]
        s.loft([ring(0), under, ring(1), ring(0)], colour)
        dome(0.4, 1.15, 1.02)
    elif kind == "mask":
        dome(0.3, 1.1, 1.05, col(DARK))
        m = turn(-0.75, "X")
        g = Vector((x, y + r * 0.62, z + r * 1.02))
        s.box(g, (r * 1.35, r * 0.22, r * 1.25), colour, m)
        s.box(g + m @ Vector((0, r * 0.13, r * 0.12)), (r * 0.8, r * 0.05, r * 0.36), col("2f3a4a"), m)
    elif kind == "headband":
        band(colour, 0.3, 0.52, 1.07)
        for k in (0, 1):
            s.ball((x + r * 0.1, y - r * 1.2, z + r * (0.2 - 0.18 * k)), (r * 0.1, r * 0.07, r * 0.3), colour, 5, 3, turn(0.4 - 0.7 * k, "Y"))
    elif kind == "leaves":
        for i in range(7):
            a = 2 * math.pi * i / 7 + 0.45
            d, w = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
            tint = blend(colour, col("2f6a2f"), 0.4 * (i % 2))
            o = Vector(c)
            top, mid, end = o + Vector((0, 0, r * 1.22)), o + d * r * 1.0 + Vector((0, 0, r * 0.78)), o + d * r * 1.75 + Vector((0, 0, r * 0.26))
            for sgn in (1, -1):
                edge = mid + w * sgn * r * 0.56 - Vector((0, 0, r * 0.08))
                quad = [top, edge, end, mid]
                s.face(quad if sgn < 0 else quad[::-1], tint)
                s.face(quad[::-1] if sgn < 0 else quad, blend(tint, (0, 0, 0), 0.25))
        s.rod(Vector(c) + Vector((0, 0, r * 1.15)), Vector(c) + Vector((0.01, 0, r * 1.42)), r * 0.06, col("5a7a3a"), 4)
    elif kind == "bun":
        hair = col(who["hair"])
        s.ball((x, y - r * 0.35, z + r * 1.05), r * 0.42, hair, 8, 5)
        flower(s, (x + r * 0.72, y + r * 0.35, z + r * 0.68), r * 0.2, colour)
    elif kind == "flowers":
        for i in range(8):
            a = 2 * math.pi * i / 8
            s.ball((x + r * 1.03 * math.cos(a), y + r * 1.03 * math.sin(a), z + r * 0.42), r * 0.17, colour if i % 2 else col("f07a9a"), 5, 3)


def flower(s, c, r, colour):
    for i in range(5):
        a = 2 * math.pi * i / 5
        s.ball(Vector(c) + Vector((math.cos(a), 0.3, math.sin(a))) * r * 0.7, r * 0.5, colour, 4, 2)
    s.ball(Vector(c) + Vector((0, r * 0.5, 0)), r * 0.35, col("f4d35e"), 4, 2)


# --- What they hold, in the right hand at h ---------------------------------------------

def prop(s, kind, h, who):
    x, y, z = h
    up = lambda a, b, r, c, r2=None: s.rod((x, y, z + a), (x, y, z + b), r, col(c), 5, r2)
    at = lambda dx=0, dy=0, dz=0: Vector((x + dx, y + dy, z + dz))
    if kind == "brush":
        up(-0.14, 0.2, 0.012, WOOD)
        up(0.19, 0.24, 0.021, STEEL)
        s.ball(at(dz=0.275), (0.028, 0.028, 0.055), col("d8483e"), 6, 3)
    elif kind == "palette":
        s.lathe([(0.105, 0), (0.105, 0.014)], col("c99a62"), at(-0.01, 0.07, 0.01), 10, turn(-0.5, "X"))
        m = turn(-0.5, "X")
        for i, c in enumerate(("d8483e", "3c78c8", "efc04a", "3f9f6a", "f4f0e4")):
            a = 0.5 + i * 1.1
            s.ball(at(-0.01, 0.07, 0.01) + m @ Vector((0.068 * math.cos(a), 0.068 * math.sin(a), 0.018)), (0.02, 0.02, 0.009), col(c), 5, 2)
    elif kind == "basket":
        s.lathe([(0.06, -0.06), (0.095, 0.05), (0.075, 0.03)], col("b98a4a"), at(-0.02, 0.07, -0.05), 9)
        for i, c in enumerate(("d8483e", "efc04a", "8f5fa8", "e8842c")):
            s.ball(at(-0.02 + 0.035 * math.cos(i * 1.57), 0.07 + 0.035 * math.sin(i * 1.57), 0.005), 0.032, col(c), 5, 3)
    elif kind == "frame":
        c = at(0.03, 0.03, 0.02)
        for dx, dz, w, t in ((0, 0.13, 0.26, 0.034), (0, -0.13, 0.26, 0.034), (0.113, 0, 0.034, 0.26), (-0.113, 0, 0.034, 0.26)):
            s.box(c + Vector((dx, 0, dz)), (w, 0.024, t), col(BRASS))
    elif kind == "saw":
        m = turn(-0.6, "Y")
        c = at(0, -0.02, 0.14)
        s.box(c, (0.12, 0.012, 0.6), col("c9d8e6"), m)
        for i in range(6):
            s.box(c + m @ Vector((0.06, 0, -0.25 + 0.1 * i)), (0.045, 0.011, 0.045), col("c9d8e6"), m @ turn(math.pi / 4, "Y"))
        for k in (-1, 1):
            s.rod(c + m @ Vector((-0.07, 0, k * 0.32)), c + m @ Vector((0.07, 0, k * 0.32)), 0.018, col(WOOD))
    elif kind == "ice":
        s.box(at(-0.05, 0.06, 0.07), (0.19, 0.17, 0.15), col("bfe6f4"), turn(0.2, "Z"))
    elif kind == "snowball":
        s.ball(at(0, 0.03, 0.05), 0.06, col("f7fbff"), 7, 4)
    elif kind in ("lantern", "paperlantern", "crooklantern"):
        d = Vector((0, 0.02, -0.12))
        if kind == "crooklantern":
            crook(s, h, 0.62)
            d = Vector((0, 0.13, 0.36))
        if kind == "paperlantern":
            up(-0.02, 0.24, 0.01, WOOD)
            s.rod(at(dz=0.24), at(0, 0.14, 0.26), 0.008, col(WOOD), 4)
            c = at(0, 0.14, 0.15)
            s.lathe([(0.035, -0.085), (0.075, -0.05), (0.082, 0), (0.075, 0.05), (0.035, 0.085)], col("ffd98a"), c, 8)
            return
        c = at() + d
        s.lathe([(0.045, -0.06), (0.05, -0.045), (0.05, 0.045)], col("ffd98a"), c, 6)
        s.lathe([(0.058, 0.045), (0.02, 0.09)], col("3a3040"), c, 6)
        s.lathe([(0.058, -0.075), (0.058, -0.055)], col("3a3040"), c, 6)
        s.rod(c + Vector((0, 0, 0.09)), c + Vector((0, 0, 0.125)), 0.006, col("3a3040"), 4)
    elif kind in ("shovel", "spade", "hoe", "broom", "rake"):
        s.rod((x, y, 0.06), (x, y, z + 0.32), 0.013, col(WOOD), 5)
        if kind in ("shovel", "spade"):
            s.box((x, y, z + 0.4), (0.13 if kind == "spade" else 0.17, 0.02, 0.17), col(STEEL))
        elif kind == "broom":
            s.lathe([(0.02, 0), (0.05, 0.05), (0.075, 0.19)], col("cfa45a"), (x, y, z + 0.3), 7)
        elif kind == "hoe":
            s.box((x, y + 0.05, z + 0.3), (0.1, 0.12, 0.018), col(STEEL), turn(-0.35, "X"))
        else:
            s.box((x, y, z + 0.32), (0.22, 0.02, 0.022), col(WOOD))
            for i in range(5):
                s.box((x - 0.09 + 0.045 * i, y + 0.02, z + 0.35), (0.012, 0.012, 0.06), col(WOOD))
    elif kind == "balance":
        s.rod((x - 0.95, y + 0.01, z + 0.02), (x + 0.5, y + 0.01, z + 0.02), 0.014, col(WOOD), 5)
        for q, c in ((-0.95, "d13f35"), (0.42, "d13f35")):
            s.rod((x + q, y + 0.01, z + 0.02), (x + q + 0.09, y + 0.01, z + 0.02), 0.02, col(c), 5)
    elif kind == "rope":
        coil(s, at(0.0, 0.02, -0.07), 0.075, 0.021, col("d8bd84"), turn(math.pi / 2, "Y"))
    elif kind == "plank":
        s.box(at(0, 0.0, 0.05), (0.075, 0.6, 0.028), col("c08a52"), turn(0.12, "X"))
    elif kind == "spanner":
        up(-0.1, 0.22, 0.018, STEEL)
        for k in (-1, 1):
            s.rod(at(k * 0.02, 0, 0.21), at(k * 0.058, 0, 0.27), 0.021, col(STEEL))
            s.rod(at(k * 0.058, 0, 0.26), at(k * 0.042, 0, 0.33), 0.021, col(STEEL), 5, 0.015)
    elif kind == "flag":
        up(-0.12, 0.72, 0.011, "f4f0e4")
        a = at(dz=0.7)
        for sgn in (1, -1):
            tri = [a, a + Vector((0, -0.3, -0.09)), a + Vector((0, 0, -0.2))]
            s.face([v + Vector((sgn * 0.003, 0, 0)) for v in (tri if sgn > 0 else tri[::-1])], col("f08a3c"), False)
    elif kind == "gear":
        c, m = at(-0.02, 0.06, 0.03), turn(math.pi / 2 - 0.2, "X")
        s.lathe([(0.1, -0.02), (0.1, 0.02), (0.035, 0.02)], col("b0603a"), c, 10, m)
        for i in range(8):
            a = 2 * math.pi * i / 8
            s.box(c + m @ Vector((0.11 * math.cos(a), 0.11 * math.sin(a), 0)), (0.045, 0.035, 0.036), col("b0603a"), m @ turn(a, "Z"))
    elif kind == "torch":
        s.rod(at(0, -0.05, -0.02), at(0, 0.14, 0.05), 0.018, col(BRASS))
        s.rod(at(0, 0.14, 0.05), at(0, 0.2, 0.03), 0.011, col(STEEL))
        s.ball(at(0, 0.22, 0.02), (0.02, 0.035, 0.02), col("9fe0ff"), 5, 3)
    elif kind == "pole":
        s.rod((x, y, 0.01), (x, y, 1.5), 0.016, col(WOOD), 5, 0.013)
    elif kind == "loaves":
        s.box(at(-0.09, 0.08, 0.035), (0.3, 0.17, 0.018), col(WOOD))
        for i, d in enumerate((-0.09, 0, 0.09)):
            s.ball(at(-0.09 + d, 0.08, 0.075), (0.042, 0.068, 0.04), col(("c9813a", "d9984a", "b8702f")[i]), 6, 4)
    elif kind == "crook":
        crook(s, h, 0.42)
    elif kind == "taper":
        up(-0.12, 0.6, 0.01, WOOD)
        s.ball(at(dz=0.63), (0.02, 0.02, 0.042), col("ffb53a"), 5, 3)
    elif kind == "boat":
        c = at(-0.02, 0.05, 0.05)
        s.loft([[c + Vector((math.cos(a) * q * 0.05, math.sin(a) * q * 0.11, dz)) for a in (2 * math.pi * i / 6 for i in range(6))]
                for q, dz in ((0.45, -0.03), (1, 0.03), (0.75, 0.03), (0.35, 0))], col("f4f0e4"))
        for sgn in (1, -1):
            s.face([c + v for v in ([Vector((0, -0.05, 0.03)), Vector((0, 0.05, 0.03)), Vector((0, 0, 0.14))][::sgn])], col("d8483e"), False)
    elif kind == "spyglass":
        a, d = at(0, -0.02), Vector((0.15, 0.6, 0.5)).normalized()
        s.rod(a - d * 0.08, a + d * 0.07, 0.022, col(BRASS), 6, 0.025)
        s.rod(a + d * 0.07, a + d * 0.2, 0.031, col("7a4a2a"), 6)
        s.rod(a + d * 0.2, a + d * 0.23, 0.038, col("e9c25a"), 6)
    elif kind == "rod":
        s.rod(at(dz=-0.1), at(0, 0.3, 0.75), 0.011, col(WOOD), 5, 0.005)
        s.rod(at(0, 0.3, 0.75), at(0, 0.32, 0.12), 0.002, col("f4f0e4"), 3)
        s.ball(at(0, 0.32, 0.1), 0.02, col("d13f35"), 5, 3)
    elif kind == "squeezebox":
        c = Vector((0.0, y + 0.05, z - 0.01))
        for i in range(5):
            s.box(c + Vector((-0.08 + 0.04 * i, 0, 0)), (0.034, 0.11, 0.13 if i % 2 else 0.15), col("d13f35" if i % 2 else "f4f0e4"))
        for k in (-1, 1):
            s.box(c + Vector((k * 0.125, 0, 0)), (0.05, 0.13, 0.17), col("6a2f2a"))
    elif kind == "hook":
        s.rod((x, y, 0.03), (x, y, z + 0.42), 0.014, col(WOOD), 5)
        s.rod((x, y, z + 0.42), (x, y + 0.09, z + 0.5), 0.016, col(STEEL), 5, 0.013)
        s.rod((x, y + 0.09, z + 0.5), (x, y + 0.14, z + 0.4), 0.013, col(STEEL), 5, 0.004)
    elif kind == "smoker":
        s.lathe([(0.05, -0.05), (0.05, 0.05), (0.015, 0.11)], col(STEEL), at(0, 0.05, 0.03), 7)
        s.box(at(0, -0.02, 0.03), (0.07, 0.05, 0.09), col("8a4f2c"))
    elif kind == "book":
        for k in (-1, 1):
            s.box(at(-0.02 + k * 0.05, 0.06, 0.05), (0.1, 0.13, 0.016), col("f4ecd6"), turn(k * 0.25, "Y"))
            s.box(at(-0.02 + k * 0.053, 0.06, 0.038), (0.108, 0.14, 0.01), col("8f3f5a"), turn(k * 0.25, "Y"))


def crook(s, h, up):
    x, y, z = h
    s.rod((x, y, 0.02), (x, y, z + up), 0.014, col(WOOD), 5)
    last = Vector((x, y, z + up))
    for i in range(1, 6):
        a = math.pi * i / 5 * 1.15
        q = Vector((x, y + 0.065 * (1 - math.cos(a)), z + up + 0.065 * math.sin(a)))
        s.rod(last, q, 0.014, col(WOOD), 5)
        last = q


def coil(s, c, big, small, colour, m, n=10):
    s.loft([[Vector(c) + m @ Vector(((big + small * math.cos(b)) * math.cos(a), (big + small * math.cos(b)) * math.sin(a), 1.6 * small * math.sin(b)))
             for b in (2 * math.pi * j / 5 for j in range(5))] for a in (2 * math.pi * i / n for i in range(n + 1))][::-1], colour)


# --- The whole person ---------------------------------------------------------------------

def build(who):
    s = Shape()
    b = who["wide"]
    skin, coat, trim, legs = (col(who[k]) for k in ("skin", "coat", "trim", "legs"))
    for side, name in ((-1, "leg_l"), (1, "leg_r")):
        s.part = name
        s.rod((side * 0.062, 0, 0.055), (side * 0.06, 0, 0.26), 0.047, legs, 6, 0.054)
        s.ball((side * 0.066, 0.028, 0.042), (0.056, 0.088, 0.043), col(DARK), 7, 4)
    s.part = "body"
    low = 0.1 if who["long"] else 0.19
    n = 12
    s.lathe([(0.12, low + 0.03), (0.188 * b, low)], blend(coat, (0, 0, 0), 0.4), n=n, cap=False)
    s.lathe([(0.19 * b, low), (0.184 * b, low + 0.035)], trim, n=n, cap=False)
    side = [(0.184 * b, low + 0.035), (0.165 * b, 0.3), (0.158 * b, 0.33)]
    s.lathe(side, coat, n=n, cap=False)
    s.lathe([(0.163 * b, 0.33), (0.158 * b, 0.368)], col(DARK), n=n, cap=False)
    chest = [(0.153 * b, 0.368), (0.128 * b, 0.45), (0.08, 0.53), (0.06, 0.56)]
    if "stripes" in who["extras"]:
        chest = [(0.153 * b, 0.368), (0.146 * b, 0.392), (0.139 * b, 0.416), (0.13 * b, 0.445), (0.11 * b, 0.48), (0.06, 0.56)]
        for i, (lo, hi) in enumerate(zip(chest, chest[1:])):
            s.lathe([lo, hi], trim if i % 2 else coat, n=n, cap=False)
    else:
        s.lathe(chest, coat, n=n, cap=False)
    extras(s, who, b)

    s.part = "head"
    hair = col(who["hair"]) if who["hair"] else skin
    hood = who["hat"] in ("hood", "cowl")

    def face_or_hair(p):
        d = (p - HEAD) / R
        return hair if not hood and (d.y < 0.08 or d.z > 0.62) else skin

    s.ball(HEAD, (R, R * 0.99, R * 0.98), face_or_hair, 14, 9)
    if not hood and who["hair"] and who["beard"] is None and who["name"] not in ("fenn", "obi", "ondo", "rivet"):
        s.ball(HEAD + Vector((0, -R * 0.45, -R * 0.45)), (R * 0.9, R * 0.62, R * 0.72), hair, 8, 5)
    face(s, who, skin)
    hat(s, who, tuple(HEAD - Vector((0, 0.01, 0))), R)
    if "feather" in who["extras"]:
        s.ball(HEAD + Vector((-R, -R * 0.5, R * 1.5)), (R * 0.1, R * 0.17, R * 0.6), col("f4f1ea"), 5, 4, turn(-0.35, "Y"))

    sleeve = coat if "stripes" not in who["extras"] else trim
    for name, k, hand in (("arm_l", -1, HAND_L), ("arm_r", 1, HAND_R)):
        s.part = name
        top, elbow = Vector((k * 0.085, 0, 0.485)), Vector((k * 0.19, -0.005 if k < 0 else 0.01, 0.375))
        s.rod(top, elbow, 0.05, sleeve, 6, 0.048)
        s.ball(elbow, 0.048, sleeve, 6, 3)
        s.rod(elbow, hand, 0.048, sleeve, 6, 0.042)
        s.ball(hand, 0.045, skin, 6, 4)
        if k > 0 and who["prop"]:
            prop(s, who["prop"], hand + Vector((0, 0.03, 0)), who)
    return s.finish(who["name"])


def face(s, who, skin):
    x, y, z = HEAD
    on = lambda u, v, out=1.0: Vector((x + R * u, y + R * math.sqrt(max(0, 1 - u * u - v * v)) * out, z + R * v))
    for k in (-1, 1):
        s.ball(on(0.36 * k, 0.02), (R * 0.095, R * 0.055, R * 0.135), col(INK), 6, 3)
        s.ball(on(0.6 * k, -0.27, 0.98), (R * 0.14, R * 0.05, R * 0.085), blend(skin, col("e8604c"), 0.38), 5, 2, turn(-0.7 * k, "Z"))
    s.ball(on(0, -0.16), R * 0.13, blend(skin, col("d8604c"), 0.18), 5, 3)
    hair = col(who["hair"] or "6a6660")
    if who["beard"] == "big":
        s.ball((x, y + R * 0.6, z - R * 0.88), (R * 0.85, R * 0.5, R * 0.78), hair, 8, 5)
    if who["beard"] in ("big", "short"):
        for k in (-1, 1):
            s.ball((x + k * R * 0.28, y + R * 0.97, z - R * 0.38), (R * 0.31, R * 0.14, R * 0.12), hair, 5, 3, turn(k * 0.35, "Y"))
    if who["beard"] == "short":
        s.ball((x, y + R * 0.42, z - R * 0.62), (R * 0.78, R * 0.55, R * 0.44), hair, 8, 4)
    if who["beard"] == "tuft":
        s.ball((x, y + R * 0.8, z - R * 0.85), (R * 0.25, R * 0.22, R * 0.5), hair, 6, 4)


def extras(s, who, b):
    ex, trim = who["extras"], col(who["trim"])
    front = lambda x, z, r: Vector((x, math.sqrt(max(0, r * r - x * x)) + 0.006, z))
    if "apron" in ex:
        c = trim if who["trim"] != who["coat"] else col("f4f0e4")
        rows = [(0.445, 0.128 * b, 0.055), (0.37, 0.155 * b, 0.08), (0.3, 0.167 * b, 0.1), (0.215, 0.187 * b, 0.11)]
        for (z0, r0, w0), (z1, r1, w1) in zip(rows, rows[1:]):
            for k in range(-2, 2):
                s.face([front(w1 * k / 2, z1, r1 + 0.004), front(w0 * k / 2, z0, r0 + 0.004), front(w0 * (k + 1) / 2, z0, r0 + 0.004), front(w1 * (k + 1) / 2, z1, r1 + 0.004)][::-1], c)
    if "scarf" in ex:
        s.lathe([(0.1, 0.49), (0.115, 0.52), (0.085, 0.56)], trim, n=10, cap=False)
        s.ball((0.05, 0.125 * b, 0.43), (0.032, 0.02, 0.09), trim, 5, 3, turn(-0.15, "Y"))
    if "shawl" in ex:
        s.lathe([(0.205 * b, 0.33), (0.15 * b, 0.46), (0.07, 0.56)], trim, n=10, cap=False)
        for i in range(6):
            a = i * 1.05
            s.ball((0.165 * b * math.cos(a), 0.165 * b * math.sin(a), 0.43), 0.02, col("fff4f6"), 4, 2)
    if "coils" in ex or "vines" in ex:
        c = col("d8bd84" if "coils" in ex else "5f9a3a")
        for k in ((-1, 1) if who["name"] == "saska" else (-1,)):
            coil(s, (0, 0.0, 0.42), 0.158 * max(b, 0.95), 0.02, c, turn(k * 0.75, "Y"), 12)
    if "satchel" in ex:
        s.box((-0.175 * b, 0.02, 0.27), (0.07, 0.13, 0.11), col("a8713a"))
        coil(s, (0, 0, 0.41), 0.15 * b, 0.009, col("7a4a2a"), turn(0.75, "Y"), 12)
    if "smudges" in ex:
        for i, h in enumerate(("d8483e", "3c78c8", "efc04a", "8f5fa8", "f08a3c")):
            z = 0.22 + 0.035 * i
            q = front((-0.1, 0.09, -0.03, 0.11, -0.09)[i], z, (0.186 - 0.1 * max(0, z - 0.2)) * b)
            s.ball(q, (0.02, 0.007, 0.016), col(h), 5, 2)
    if "bird" in ex or "parrot" in ex:
        body, wing = (col("2f3f5f"), col("f4f0e4")) if "bird" in ex else (col("d8323a"), col("2f6fc8"))
        c = Vector((-0.135, 0, 0.575))
        s.ball(c, (0.036, 0.05, 0.05), body, 6, 4)
        s.ball(c + Vector((0, 0.02, 0.055)), 0.032, body, 6, 4)
        s.ball(c + Vector((0, 0.055, 0.05)), (0.012, 0.02, 0.012), col("efb82c"), 4, 2)
        s.ball(c + Vector((0, -0.07, -0.045)), (0.018, 0.022, 0.07), wing, 5, 3, turn(-0.5, "X"))
        for k in (-1, 1):
            s.ball(c + Vector((k * 0.032, -0.012, 0)), (0.012, 0.04, 0.036), wing, 5, 3)
