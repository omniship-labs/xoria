"""The clay every animal is made from: soft pieces in vertex colours, in the same round,
big-headed style as the villagers (art/villagers/scripts/figure.py).

Nothing is rigged. Every corner says which part it moves with in its first UV (PARTS) and
where that part's joint is in its second one, and assets/art/animals/animal.gdshader turns
the parts. A joint is two numbers: how far forward and how high for a head, a leg or a
tail, how far out and how high for a wing or a fin.

Runs inside Blender (bpy). Metres, Z up, the front facing +Y, feet (or the waterline) at 0.
"""
import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../../villagers/scripts"))
from figure import Shape, blend, col, turn, vcol_material  # noqa: E402,F401

PARTS = {"body": 0, "head": 1, "leg_a": 2, "leg_b": 3, "wing_l": 4, "wing_r": 5, "tail": 6, "spout": 7}
INK = col("2a2230")
APART = 4.0  # metres between the members of a flock while they are built
# The game's light and colour grade take pale colours to plain white. Holding them back
# here keeps the shading on wool and feathers.
KNEE, PALEST = 0.35, 0.52


def held_back(colour):
    """Pale, greyish colours squeezed from KNEE to 1 into KNEE to PALEST (linear light)."""
    top = max(colour)
    if top <= KNEE or min(colour) < top * 0.5:
        return colour
    k = (KNEE + (top - KNEE) * (PALEST - KNEE) / (1 - KNEE)) / top
    return tuple(v * k for v in colour)


class Creature(Shape):
    def __init__(self):
        super().__init__()
        self.joint, self.joints, self.member, self.members = (0.0, 0.0), [], 0, []

    def on(self, part, joint=(0.0, 0.0)):
        """What is made next moves with this part, round this joint."""
        self.kind, self.joint = part, joint

    def face(self, pts, colour, smooth=True):
        self.part = "body"  # Shape's own six parts are for people
        # Mesh building joins corners in the same place, which would make one of a whole flock.
        lift = Vector((0, 0, self.member * APART))
        super().face([Vector(p) + lift for p in pts], held_back(colour), smooth)
        self.parts[-1] = PARTS[getattr(self, "kind", "body")]
        self.joints.append(self.joint)
        self.members.append(self.member)

    def finish(self, name):
        """One animal: its parts in the first UV, their joints in the second."""
        me = self.mesh(name, vcol_material("animal-vcol"))
        part, joint = me.uv_layers.new(name="part"), me.uv_layers.new(name="joint")
        for poly, p, j in zip(me.polygons, self.parts, self.joints):
            for li in poly.loop_indices:
                part.data[li].uv = ((p + 0.5) / 8, 0.5)
                joint.data[li].uv = (j[0], 1 - j[1])  # glTF turns the second one over
        return me

    def finish_flock(self, name, count):
        """Many small animals in one mesh: which one a corner belongs to is in the second UV."""
        me = self.finish(name)
        joint = me.uv_layers["joint"]
        for poly, m in zip(me.polygons, self.members):
            for li in poly.loop_indices:
                joint.data[li].uv = ((m + 0.5) / count, 0.5)
        for v in me.vertices:
            v.co.z -= round(v.co.z / APART) * APART
        return me


def eyes(s, c, r, out=0.62, up=0.18, size=0.15, ahead=0.72):
    """Two dot eyes on a round head."""
    c, r = Vector(c), Vector(r if isinstance(r, tuple) else (r, r, r))
    for k in (-1, 1):
        s.ball(c + Vector((k * out * r.x, ahead * r.y, up * r.z)), max(r) * size, INK, 5, 3)


def beast(coat, belly=None, legs=None, body=(0.13, 0.2, 0.13), stand=0.2, leg=0.034, hoof=None,
          neck=0.1, lean=0.06, head=0.105, snout=(0.6, 0.7, 0.5), nose=None, snout_col=None,
          ears="round", ear_col=None, tail=None, tail_col=None, extra=None, sees=True):
    """Anything on four legs. body: half its width, length and height; stand: how high its
    belly is; neck: how far the head's middle is above the back; lean: how far ahead of the
    chest; sees: False when extra makes the eyes. extra(s, places) adds what makes it that animal."""
    s = Creature()
    coat, belly = col(coat), col(belly or coat)
    legs, dark = col(legs) if legs else coat, col(hoof or "4a3326")
    w, l, h = body
    mid = Vector((0, 0, stand + h))
    s.ball(mid, (w, l, h), lambda p: belly if p.z < mid.z - h * 0.35 else coat, 12, 7)
    hip = stand + h * 0.55
    for i, (x, y) in enumerate(((-1, 1), (1, 1), (-1, -1), (1, -1))):
        s.on("leg_a" if i in (0, 3) else "leg_b", (y * l * 0.58, hip))
        top, foot = Vector((x * w * 0.6, y * l * 0.58, hip)), Vector((x * w * 0.64, y * l * 0.6, 0))
        s.rod(top, foot + Vector((0, 0, leg * 0.9)), leg * 1.25, legs, 6, leg)
        s.ball(foot + Vector((0, leg * 0.3, leg * 0.75)), (leg * 1.12, leg * 1.35, leg * 0.75), dark, 6, 3)
    c = Vector((0, l * 0.82 + lean, stand + 2 * h + neck))
    base = Vector((0, l * 0.55, stand + h * 1.25))
    s.on("head", (base.y, base.z))
    s.rod(base, c, w * 0.62, coat, 8, head * 0.62)
    s.ball(c, (head * 0.95, head, head * 0.95), coat, 10, 7)
    m = c + Vector((0, head * 0.78, -head * 0.28))
    s.ball(m, tuple(head * k for k in snout), col(snout_col) if snout_col else belly, 8, 5)
    s.ball(m + Vector((0, head * snout[1] * 0.93, head * snout[2] * 0.35)), head * 0.2, col(nose or "2a2230"), 6, 3)
    if sees:
        eyes(s, c, head)
    inner = col(ear_col) if ear_col else blend(coat, col("f2b8a8"), 0.5)
    for k in (-1, 1):
        if ears == "round":
            s.ball(c + Vector((k * head * 0.72, -head * 0.1, head * 0.78)), (head * 0.34, head * 0.18, head * 0.34), coat, 7, 4)
            s.ball(c + Vector((k * head * 0.72, head * 0.03, head * 0.78)), (head * 0.2, head * 0.1, head * 0.2), inner, 6, 3)
        elif ears == "point":
            t = turn(k * 0.28, "Y")
            s.lathe([(head * 0.36, 0), (head * 0.2, head * 0.42), (0.001, head * 0.75)], coat, c + Vector((k * head * 0.55, 0, head * 0.6)), 6, t, cap=False)
            s.ball(c + Vector((k * head * 0.6, head * 0.22, head * 0.85)), (head * 0.13, head * 0.08, head * 0.24), inner, 5, 3, t)
        elif ears == "side":
            s.ball(c + Vector((k * head * 1.18, -head * 0.12, head * 0.5)), (head * 0.6, head * 0.18, head * 0.27), coat, 7, 4, turn(-k * 0.3, "Y"))
            s.ball(c + Vector((k * head * 1.22, head * 0.02, head * 0.5)), (head * 0.4, head * 0.09, head * 0.16), inner, 6, 3, turn(-k * 0.3, "Y"))
        elif ears == "long":
            t = turn(k * 0.2, "Y")
            s.ball(c + Vector((k * head * 0.45, -head * 0.15, head * 1.55)), (head * 0.24, head * 0.14, head * 0.85), coat, 7, 5, t)
            s.ball(c + Vector((k * head * 0.45, -head * 0.03, head * 1.55)), (head * 0.13, head * 0.07, head * 0.62), inner, 5, 4, t)
        elif ears == "flop":
            s.ball(c + Vector((k * head * 0.95, -head * 0.05, head * 0.15)), (head * 0.2, head * 0.34, head * 0.6), inner, 7, 4, turn(-k * 0.18, "Y"))
    rump = Vector((0, -l * 0.9, stand + h * 1.25))
    if tail:
        s.on("tail", (rump.y, rump.z))
        tint = col(tail_col) if tail_col else coat
        if tail == "puff":
            s.ball(rump + Vector((0, -0.02, 0.02)), h * 0.38, tint, 7, 4)
        elif tail == "up":
            points = [rump, rump + Vector((0, -0.07, 0.05)), rump + Vector((0, -0.09, 0.16)), rump + Vector((0.03, -0.05, 0.25))]
            for a, b in zip(points, points[1:]):
                s.rod(a, b, 0.021, tint, 6)
                s.ball(b, 0.021, tint, 6, 3)
        elif tail == "bush":
            s.ball(rump + Vector((0, -0.13, -0.0)), (0.06, 0.16, 0.065), tint, 8, 6, turn(-0.35, "X"))
            s.ball(rump + Vector((0, -0.25, -0.05)), (0.042, 0.06, 0.045), col("f6efe2"), 7, 4, turn(-0.35, "X"))
        elif tail == "thin":
            s.rod(rump, rump + Vector((0, -0.2, 0.08)), 0.02, tint, 6, 0.012)
            s.ball(rump + Vector((0, -0.2, 0.08)), 0.0135, tint, 6, 3)
            s.rod(rump + Vector((0, -0.2, 0.08)), rump + Vector((0, -0.24, 0.24)), 0.013, tint, 6, 0.011)
    if extra:
        extra(s, dict(head=c, r=head, mid=mid, rump=rump, neck=(base.y, base.z), body=body))
    return s


def fowl(coat, belly=None, wing=None, beak="e8a33c", feet="e8a33c", body=(0.07, 0.1, 0.075), legs=0.06,
         neck=0.06, head=0.055, bill=(0.35, 0.8, 0.3), cap=None, tail=0.09, tips=None, extra=None, swims=False):
    """Any bird. legs: how long; swims: sits in the water at 0 instead."""
    s = Creature()
    coat, belly, wing = col(coat), col(belly or coat), col(wing or coat)
    w, l, h = body
    mid = Vector((0, 0, h * 0.55 if swims else legs + h * 0.9))
    s.ball(mid, (w, l, h), lambda p: belly if p.y > l * 0.25 or p.z < mid.z - h * 0.4 else coat, 10, 6)
    if not swims:
        for i, k in enumerate((-1, 1)):
            s.on("leg_a" if i else "leg_b", (0, mid.z - h * 0.5))
            s.rod((k * w * 0.45, 0, mid.z - h * 0.5), (k * w * 0.45, 0, 0.008), max(0.006, w * 0.1), col(feet), 5)
            s.ball((k * w * 0.45, w * 0.22, 0.008), (w * 0.24, w * 0.42, 0.009), col(feet), 6, 2)
    base = mid + Vector((0, l * 0.6, h * 0.4))
    c = base + Vector((0, l * 0.18 + neck * 0.12, neck + head * 0.5))
    s.on("head", (base.y, base.z))
    s.rod(base, c, min(w * 0.55, head * 0.75) if neck > 0.1 else w * 0.62, belly if neck > 0.1 else coat, 7, head * 0.62)
    top = col(cap) if cap else coat
    s.ball(c, head, lambda p: top if p.z > c.z + head * 0.12 or p.y < c.y - head * 0.3 else (belly if cap else coat), 9, 6)
    tint = col(beak)
    s.lathe([(head * bill[0], 0), (head * bill[2], head * bill[1] * 0.6), (0.001, head * bill[1] * 1.5)], tint,
            c + Vector((0, head * 0.75, -head * 0.12)), 6, turn(-math.pi / 2 - 0.12, "X"), cap=False)
    eyes(s, c, head, 0.68, 0.22, 0.17, 0.62)
    for name, k in (("wing_l", -1), ("wing_r", 1)):
        s.on(name, (w * 0.8, mid.z + h * 0.35))
        s.ball((k * w * 0.98, -l * 0.12, mid.z + h * 0.02), (w * 0.2, l * 0.82, h * 0.62), wing, 8, 5, turn(-0.2, "X"))
        if tips:
            s.ball((k * w * 0.98, -l * 0.78, mid.z - h * 0.16), (w * 0.16, l * 0.36, h * 0.28), col(tips), 6, 4, turn(-0.3, "X"))
    s.on("tail", (-l * 0.8, mid.z))
    s.ball((0, -l * 0.95 - tail * 0.4, mid.z + h * 0.18), (w * 0.5, tail * 0.7, h * 0.16), col(tips) if tips else wing, 7, 4, turn(-0.25, "X"))
    if extra:
        extra(s, dict(head=c, r=head, mid=mid, neck=(base.y, base.z), body=body))
    return s
