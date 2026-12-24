"""Every kind of animal in the nine lands (docs/design/09-land-sheets.md): CAST gives
each one's name and how to make it. Sizes follow the scale table in 02-art-bible.md,
against a villager 1 m tall. The game's colour grade makes colours stronger, so these
are a little muted."""
import math

from mathutils import Vector

from creature import Creature, INK, beast, blend, col, eyes, fowl, turn

CREAM = "f3eadb"


# --- On four legs ---------------------------------------------------------------

def deer(stag=False):
    def more(s, at):
        s.on("body")
        for x, y, z in ((0.6, 0.4, 0.75), (0.75, -0.1, 0.62), (0.6, -0.5, 0.75), (0.35, 0.1, 0.93)):
            for k in (-1, 1):
                w, l, h = at["body"]
                s.ball(at["mid"] + Vector((k * x * w, y * l, z * h * 0.92)), (0.02, 0.026, 0.016), col(CREAM), 6, 4)
        if stag:
            s.on("head", at["neck"])
            c, r = at["head"], at["r"]
            for k in (-1, 1):
                a, b = c + Vector((k * r * 0.4, -r * 0.2, r * 0.85)), c + Vector((k * r * 1.15, -r * 0.6, r * 2.1))
                tip = c + Vector((k * r * 1.0, -r * 0.5, r * 3.0))
                s.rod(a, b, 0.017, col("d9bd8e"), 5, 0.014)
                s.rod(b, tip, 0.014, col("d9bd8e"), 5, 0.007)
                s.rod(b, b + Vector((k * r * 0.75, r * 0.35, r * 0.6)), 0.012, col("d9bd8e"), 5, 0.006)
                s.rod((a + b) / 2, (a + b) / 2 + Vector((k * r * 0.1, r * 0.75, r * 0.5)), 0.011, col("d9bd8e"), 5, 0.006)
    return beast("b9774a", CREAM, body=(0.13, 0.23, 0.13), stand=0.36, leg=0.021, neck=0.19, lean=0.07, head=0.11,
                 snout=(0.44, 0.85, 0.4), ears="side", tail="puff", tail_col=CREAM, extra=more)


def fox():
    return beast("d2713a", "f6efe2", "4a3434", body=(0.09, 0.16, 0.09), stand=0.13, leg=0.024, neck=0.05, lean=0.05, head=0.1,
                 snout=(0.42, 0.85, 0.36), ears="point", ear_col="4a3434", tail="bush")


def goat(coat="efe9de"):
    def more(s, at):
        s.on("head", at["neck"])
        c, r = at["head"], at["r"]
        for k in (-1, 1):
            a, b = c + Vector((k * r * 0.38, -r * 0.1, r * 0.8)), c + Vector((k * r * 0.55, -r * 0.55, r * 1.7))
            s.rod(a, b, 0.021, col("7d6a58"), 6, 0.015)
            s.rod(b, b + Vector((k * r * 0.12, -r * 0.6, r * 0.25)), 0.015, col("7d6a58"), 6, 0.005)
        s.ball(c + Vector((0, r * 1.0, -r * 0.95)), (r * 0.2, r * 0.18, r * 0.42), col("d8cfbf"), 6, 4)
    return beast(coat, "e2d8c8", "d8cfbf", body=(0.125, 0.18, 0.125), stand=0.19, leg=0.025, neck=0.06, head=0.1, snout_col="e7c9b6",
                 ears="side", tail="puff", extra=more)


def sheep():
    def more(s, at):
        wool, (w, l, h) = col("f4efe4"), at["body"]
        s.on("body")
        for i in range(16):
            a, up = i * 2.4, -0.25 + 1.15 * (i / 15)
            q = math.sqrt(max(0.0, 1 - up * up))
            s.ball(at["mid"] + Vector((w * 0.86 * q * math.cos(a), l * 0.86 * q * math.sin(a), h * 0.86 * up)), 0.066,
                   blend(wool, col("d9d2c6"), 0.35 * (i % 2)), 6, 4)
        s.on("head", at["neck"])
        for x, y in ((-0.45, 0.0), (0.45, 0.0), (0, 0.25), (0, -0.4)):
            s.ball(at["head"] + Vector((x * at["r"], y * at["r"], at["r"] * 0.88)), at["r"] * 0.48, wool, 6, 4)
    return beast("f4efe4", None, "5a4a48", body=(0.15, 0.2, 0.14), stand=0.14, leg=0.026, neck=-0.02, lean=0.06, head=0.095,
                 snout=(0.72, 0.6, 0.62), snout_col="6a5754", nose="3a2d30", ears="side", ear_col="6a5754", tail="puff", extra=more)


def dog():
    def more(s, at):
        s.on("body")
        s.ball(at["mid"] + Vector((0, at["body"][1] * 0.72, 0.0)), (0.075, 0.06, 0.085), col("f6efe2"), 8, 5)
        s.on("head", at["neck"])
        s.ball(at["head"] + Vector((0, at["r"] * 0.45, at["r"] * 0.62)), (at["r"] * 0.2, at["r"] * 0.5, at["r"] * 0.36), col("f6efe2"), 6, 4)
        s.lathe([(0.066, -0.014), (0.068, 0.014)], col("c9473d"), at["head"] + Vector((0, -0.035, -at["r"] * 0.95)), 9, turn(-0.5, "X"))
    return beast("3f3a42", "f6efe2", "f6efe2", body=(0.095, 0.16, 0.095), stand=0.15, leg=0.026, neck=0.05, head=0.105, hoof="f6efe2",
                 snout=(0.55, 0.75, 0.48), ears="flop", ear_col="2f2b33", tail="up", tail_col="f6efe2", extra=more)


def cat():
    def more(s, at):
        s.on("body")
        for y in (0.45, 0.0, -0.45):
            s.lathe([(0.078, -0.012), (0.08, 0.012)], col("c07a3a"), at["mid"] + Vector((0, y * at["body"][1], 0.006)), 10, turn(math.pi / 2, "X"), cap=False)
    return beast("e0a052", "f6e6cc", body=(0.078, 0.13, 0.075), stand=0.1, leg=0.021, neck=0.03, lean=0.03, head=0.09, hoof="f6e6cc",
                 snout=(0.45, 0.4, 0.36), nose="d8707a", ears="point", tail="up", tail_col="c98a44", extra=more)


def hare(coat="b08c64", tips="4a3a30"):
    return beast(coat, CREAM, body=(0.075, 0.115, 0.08), stand=0.055, leg=0.023, neck=0.02, lean=0.02, head=0.07, hoof=CREAM,
                 snout=(0.55, 0.42, 0.42), nose="d8808a", ears="long", tail="puff", tail_col="fbf7ee")


def squirrel():
    def more(s, at):
        s.on("tail", (-0.07, 0.09))
        for y, z, r in ((-0.09, 0.08, 0.034), (-0.115, 0.115, 0.043), (-0.13, 0.155, 0.05), (-0.132, 0.195, 0.054), (-0.12, 0.232, 0.054), (-0.095, 0.262, 0.046)):
            s.ball((0, y, z), (r * 0.8, r, r), col("b5552e"), 7, 5)
    return beast("c4623a", CREAM, body=(0.05, 0.075, 0.055), stand=0.035, leg=0.015, neck=0.025, lean=0.0, head=0.055, hoof="8a4326",
                 snout=(0.5, 0.45, 0.4), ears="point", extra=more)


def marmot():
    return beast("a07a52", "d9b384", body=(0.12, 0.17, 0.115), stand=0.03, leg=0.03, neck=-0.02, lean=-0.01, head=0.09, hoof="5a4030",
                 snout=(0.65, 0.5, 0.5), snout_col=CREAM, ears="round", tail="puff", tail_col="6a4c34")


def capybara():
    def more(s, at):
        s.on("head", at["neck"])
        bird = at["head"] + Vector((0, -at["r"] * 0.2, at["r"] * 0.95))
        s.ball(bird + Vector((0, 0, 0.025)), (0.024, 0.034, 0.028), col("f2c53d"), 6, 4)
        s.ball(bird + Vector((0, 0.022, 0.058)), 0.019, col("f2c53d"), 6, 4)
        s.ball(bird + Vector((0, 0.044, 0.056)), (0.006, 0.012, 0.006), col("e07a30"), 4, 2)
    return beast("a5754a", "c08e60", "8a5f3c", body=(0.155, 0.235, 0.15), stand=0.1, leg=0.036, neck=-0.02, lean=0.05, head=0.115,
                 snout=(0.78, 0.95, 0.72), snout_col="936540", ears="round", extra=more)


def monkey():
    def more(s, at):
        c, r = at["head"], at["r"]
        s.on("head", at["neck"])
        for k in (-1, 1):
            s.ball(c + Vector((k * r * 0.36, r * 0.62, r * 0.12)), (r * 0.44, r * 0.34, r * 0.46), col("efcfa8"), 7, 4)
        eyes(s, c, r, 0.36, 0.2, 0.15, 0.97)
        s.ball(c + Vector((0, 0, r * 0.95)), (r * 0.3, r * 0.4, r * 0.2), col("4a3024"), 6, 3)
    return beast("7a5238", "d8b088", body=(0.075, 0.115, 0.08), stand=0.13, leg=0.022, neck=0.05, lean=0.0, head=0.09, hoof="d8b088",
                 snout=(0.6, 0.45, 0.45), snout_col="efcfa8", ears="round", ear_col="efcfa8", tail="thin", extra=more, sees=False)


# --- Low to the ground ------------------------------------------------------------

def shelled(sea):
    """The tortoise (rust wastes) and the sea turtle (the cove, waterline at 0)."""
    s = Creature()
    skin, shell, plate = (col("7fa86a"), col("3f7a68"), col("6fb08a")) if sea else (col("a8a070"), col("8a5f3c"), col("c08a50"))
    up, big = (-0.03, 1.15) if sea else (0.07, 1.0)
    flat = 0.62 if sea else 0.95
    c = Vector((0, 0, up))
    s.lathe([(0.17 * big, 0.0), (0.185 * big, 0.03), (0.165 * big, 0.09 * flat), (0.11 * big, 0.155 * flat), (0.001, 0.18 * flat)], shell, c, 12)
    for i in range(6):
        a = i * math.pi / 3
        s.ball(c + Vector((0.115 * big * math.cos(a), 0.115 * big * math.sin(a), 0.125 * flat)), (0.045 * big, 0.045 * big, 0.022), plate, 6, 3)
    s.ball(c + Vector((0, 0, 0.17 * flat)), (0.052 * big, 0.052 * big, 0.02), plate, 6, 3)
    base = Vector((0, 0.15 * big, up + 0.045))
    s.on("head", (base.y, base.z))
    head = base + Vector((0, 0.12, 0.03 if sea else 0.07))
    s.rod(base, head, 0.036, skin, 7)
    s.ball(head, (0.058, 0.066, 0.055), skin, 9, 6)
    eyes(s, head, 0.058, 0.62, 0.25, 0.17, 0.7)
    for i, (x, y) in enumerate(((-1, 1), (1, 1), (-1, -1), (1, -1))):
        if sea:
            s.on("wing_l" if x < 0 else "wing_r", (0.15, up + 0.03))
            long = 0.15 if y > 0 else 0.08
            s.ball((x * (0.15 + long * 0.75), y * 0.12 - 0.04, up + 0.03), (long, 0.055, 0.016), skin, 8, 4, turn(-x * y * 0.5, "Z"))
        else:
            s.on("leg_a" if i in (0, 3) else "leg_b", (y * 0.1, 0.08))
            s.rod((x * 0.11, y * 0.11, 0.08), (x * 0.135, y * 0.13, 0.015), 0.036, skin, 7)
    s.on("tail", (-0.17 * big, up + 0.03))
    s.rod((0, -0.17 * big, up + 0.03), (0, -0.23 * big, up + 0.015), 0.018, skin, 5, 0.005)
    return s


def lizard():
    s = Creature()
    back, belly = col("7fae9a"), col("efd9a0")
    s.ball((0, 0, 0.045), (0.045, 0.115, 0.035), lambda p: belly if p.z < 0.035 else back, 9, 6)
    for i in range(4):
        s.ball((0, 0.07 - 0.045 * i, 0.076), (0.02, 0.014, 0.01), col("e08a4a"), 5, 3)
    s.on("head", (0.09, 0.05))
    s.ball((0, 0.15, 0.065), (0.047, 0.062, 0.04), back, 9, 6)
    eyes(s, (0, 0.15, 0.065), 0.045, 0.75, 0.55, 0.24, 0.4)
    for i, (x, y) in enumerate(((-1, 1), (1, 1), (-1, -1), (1, -1))):
        s.on("leg_a" if i in (0, 3) else "leg_b", (y * 0.065, 0.045))
        s.rod((x * 0.035, y * 0.065, 0.045), (x * 0.085, y * 0.075, 0.03), 0.014, back, 5)
        s.rod((x * 0.085, y * 0.075, 0.03), (x * 0.095, y * 0.085, 0.006), 0.012, back, 5)
    s.on("tail", (-0.09, 0.04))
    s.rod((0, -0.09, 0.042), (0.015, -0.2, 0.025), 0.027, back, 7, 0.016)
    s.rod((0.015, -0.2, 0.025), (0.05, -0.29, 0.012), 0.016, back, 6, 0.003)
    return s


def frog(coat="5fae48", belly="e9e6a8"):
    s = Creature()
    coat, belly = col(coat), col(belly)
    s.ball((0, 0, 0.065), (0.075, 0.09, 0.058), lambda p: belly if p.z < 0.045 and p.y > -0.02 else coat, 10, 6)
    s.on("head", (0.03, 0.08))
    s.ball((0, 0.05, 0.1), (0.07, 0.065, 0.045), lambda p: belly if p.z < 0.085 else coat, 10, 6)
    for k in (-1, 1):
        s.ball((k * 0.042, 0.065, 0.14), 0.026, coat, 7, 4)
        s.ball((k * 0.046, 0.083, 0.145), 0.016, INK, 6, 3)
    for i, k in enumerate((-1, 1)):
        s.on("leg_a" if i else "leg_b", (-0.04, 0.05))
        s.ball((k * 0.075, -0.035, 0.045), (0.032, 0.06, 0.04), coat, 7, 5, turn(-k * 0.4, "Z"))
        s.ball((k * 0.1, 0.02, 0.01), (0.024, 0.045, 0.01), coat, 6, 3)
        s.on("body")
        s.rod((k * 0.05, 0.06, 0.05), (k * 0.065, 0.085, 0.01), 0.015, coat, 5)
        s.ball((k * 0.067, 0.1, 0.008), (0.022, 0.024, 0.008), coat, 6, 2)
    return s


def crab():
    s = Creature()
    shell, pale = col("dc5a3c"), col("f2a07a")
    s.ball((0, 0, 0.085), (0.11, 0.08, 0.05), lambda p: pale if p.z < 0.07 else shell, 11, 6)
    for k in (-1, 1):
        s.rod((k * 0.035, 0.06, 0.11), (k * 0.04, 0.07, 0.16), 0.009, shell, 5)
        s.ball((k * 0.04, 0.072, 0.172), 0.021, col("fbf7ee"), 7, 4)
        s.ball((k * 0.04, 0.087, 0.174), 0.012, INK, 5, 3)
        for i in range(3):
            s.on("leg_a" if (i + (k > 0)) % 2 else "leg_b", (0.02 - 0.035 * i, 0.075))
            a = Vector((k * 0.09, 0.02 - 0.035 * i, 0.075))
            b = a + Vector((k * 0.07, -0.01 * i, 0.03))
            s.rod(a, b, 0.012, shell, 5)
            s.rod(b, b + Vector((k * 0.035, -0.005, -0.1)), 0.011, shell, 5, 0.004)
        s.on("wing_l" if k < 0 else "wing_r", (0.09, 0.09))
        s.rod((k * 0.09, 0.05, 0.09), (k * 0.15, 0.1, 0.1), 0.016, shell, 6)
        s.ball((k * 0.155, 0.135, 0.115), (0.04, 0.052, 0.034), shell, 8, 5)
        for q in (-1, 1):
            s.ball((k * 0.155 + q * 0.021, 0.185, 0.12), (0.014, 0.036, 0.016), shell, 6, 4, turn(q * 0.25, "Z"))
        s.on("body")
    return s


# --- In the water (the waterline at 0) ---------------------------------------------

def seal():
    s = Creature()
    coat, belly = col("8d97a6"), col("d8dde3")
    s.loft([[Vector((r * math.cos(a), y, max(0.004, z + r * 0.86 * math.sin(a)))) for a in (2 * math.pi * i / 11 for i in range(11))]
            for y, r, z in ((-0.36, 0.02, 0.05), (-0.3, 0.06, 0.06), (-0.15, 0.115, 0.1), (0.02, 0.145, 0.13), (0.14, 0.125, 0.16), (0.2, 0.07, 0.2), (0.21, 0.01, 0.2))][::-1],
           lambda p: belly if p.y > 0.1 and p.z < 0.17 else coat)
    s.on("head", (0.14, 0.2))
    s.rod((0, 0.13, 0.17), (0, 0.19, 0.3), 0.105, coat, 10, 0.08)
    c = Vector((0, 0.2, 0.33))
    s.ball(c, (0.1, 0.1, 0.095), coat, 11, 7)
    for k in (-1, 1):
        s.ball(c + Vector((k * 0.03, 0.088, -0.03)), (0.036, 0.032, 0.028), belly, 7, 4)
    s.ball(c + Vector((0, 0.115, -0.008)), 0.017, INK, 6, 3)
    eyes(s, c, 0.1, 0.5, 0.2, 0.18, 0.82)
    for name, k in (("wing_l", -1), ("wing_r", 1)):
        s.on(name, (0.12, 0.09))
        s.ball((k * 0.17, 0.09, 0.03), (0.08, 0.045, 0.016), coat, 8, 4, turn(k * 0.35, "Y"))
    s.on("tail", (-0.3, 0.05))
    for k in (-1, 1):
        s.ball((k * 0.05, -0.41, 0.045), (0.035, 0.08, 0.016), coat, 7, 4, turn(k * 0.5, "Z"))
    return s


def whale_body(rings, back, belly, waterline, n=12):
    s = Creature()
    s.loft([[Vector((r * math.cos(a), y, z + r * 0.92 * math.sin(a))) for a in (2 * math.pi * i / n for i in range(n))] for y, r, z in rings][::-1],
           lambda p: belly if p.z < waterline(p.y) else back)
    return s


def dolphin(back="5f86a8", belly="e6edf0"):
    back, belly = col(back), col(belly)
    s = whale_body([(-0.5, 0.02, 0.0), (-0.38, 0.05, 0.0), (-0.2, 0.095, 0.0), (0.02, 0.13, 0.0), (0.2, 0.125, 0.0), (0.34, 0.09, 0.0), (0.41, 0.045, -0.02), (0.43, 0.01, -0.025)],
                   back, belly, lambda y: -0.035)
    s.ball((0, 0.44, -0.045), (0.038, 0.085, 0.028), lambda p: belly if p.z < -0.045 else back, 8, 5)
    eyes(s, (0, 0.33, -0.01), (0.088, 0.09, 0.08), 0.93, 0.15, 0.17, 0.25)
    s.loft([[Vector((x * w, y, z)) for x, y in ((-1, y0), (1, y0), (1, y1), (-1, y1))] for z, w, y0, y1 in ((0.1, 0.02, 0.07, -0.09), (0.18, 0.012, -0.02, -0.11), (0.23, 0.003, -0.1, -0.13))], back)
    for name, k in (("wing_l", -1), ("wing_r", 1)):
        s.on(name, (0.1, -0.05))
        s.ball((k * 0.17, 0.14, -0.08), (0.095, 0.04, 0.014), back, 8, 4, turn(k * 0.45, "Y") @ turn(-k * 0.5, "Z"))
    s.on("body")
    for k in (-1, 1):
        s.ball((k * 0.07, -0.49, 0.0), (0.1, 0.05, 0.016), back, 8, 4, turn(k * 0.45, "Z"))
    return s


def whale():
    back, belly = col("3f6486"), col("dfe7ea")
    s = whale_body([(-1.55, 0.03, 0.1), (-1.25, 0.13, 0.06), (-0.75, 0.33, 0.0), (-0.1, 0.56, -0.05), (0.5, 0.62, -0.06), (0.95, 0.5, -0.06), (1.18, 0.28, -0.08), (1.25, 0.04, -0.09)],
                   back, belly, lambda y: -0.16, 16)
    for i in range(5):
        x = -0.24 + 0.12 * i
        s.rod((x, 1.12, -0.28), (x * 1.25, 0.35, -0.6), 0.02, col("b7c6cf"), 5)
    eyes(s, (0, 0.72, -0.12), (0.58, 0.3, 0.5), 0.97, 0.08, 0.1, 0.1)
    s.lathe([(0.075, 0), (0.05, 0.03)], col("2f4c68"), (0, 0.55, 0.5), 8)
    s.ball((0, -0.6, 0.38), (0.035, 0.13, 0.09), back, 7, 4)
    for name, k in (("wing_l", -1), ("wing_r", 1)):
        s.on(name, (0.5, -0.25))
        s.ball((k * 0.82, 0.42, -0.32), (0.38, 0.15, 0.045), back, 9, 5, turn(k * 0.35, "Y") @ turn(-k * 0.5, "Z"))
    s.on("body")
    for k in (-1, 1):
        s.ball((k * 0.3, -1.62, 0.12), (0.33, 0.16, 0.045), back, 9, 5, turn(k * 0.45, "Z"))
    s.on("spout", (0.55, 0.5))
    foam = col("eef6fa")
    s.lathe([(0.03, 0), (0.05, 0.35), (0.1, 0.62)], foam, (0, 0.55, 0.5), 7, cap=False)
    for i in range(6):
        a = i * math.pi / 3
        s.ball((0.15 * math.cos(a), 0.55 + 0.15 * math.sin(a), 1.14 - 0.05 * (i % 2)), 0.095, foam, 6, 4)
    return s


def octopus():
    s = Creature()
    skin, pale = col("c8627e"), col("f0a9b0")
    s.lathe([(0.1, 0.0), (0.13, 0.05), (0.15, 0.13), (0.135, 0.22), (0.08, 0.285), (0.001, 0.305)], skin, (0, 0, -0.02), 12, cap=False)
    for x, y, z in ((0.08, -0.09, 0.2), (-0.07, -0.1, 0.16), (0.02, -0.1, 0.25), (-0.1, -0.02, 0.23)):
        s.ball((x, y, z), 0.021, pale, 5, 3)
    for k in (-1, 1):
        s.ball((k * 0.055, 0.115, 0.1), (0.036, 0.024, 0.042), col("fbf7ee"), 8, 5)
        s.ball((k * 0.053, 0.137, 0.1), (0.016, 0.01, 0.022), INK, 6, 3)
        s.ball((k * 0.095, 0.112, 0.055), (0.02, 0.01, 0.012), pale, 5, 3)
    for i in range(8):
        a = (i + 0.5) * math.pi / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        s.on("leg_a" if i % 2 else "leg_b", (0.1 * d.y, 0.02))
        points = [d * 0.08 + Vector((0, 0, 0.01)), d * 0.17 + Vector((0, 0, 0.02)), d * 0.24 + Vector((0, 0, -0.02)), d * 0.3 + Vector((0, 0, 0.03))]
        for (p, q), r in zip(zip(points, points[1:]), (0.04, 0.031, 0.021)):
            s.rod(p, q, r, skin, 6, r * 0.72)
    return s


def otter():
    """Floating on its back, a stone on its belly."""
    s = Creature()
    coat, belly = col("7a5238"), col("d2ac84")
    s.ball((0, -0.03, 0.0), (0.09, 0.21, 0.075), lambda p: belly if p.z > 0.03 else coat, 11, 7)
    s.on("head", (0.15, 0.02))
    c = Vector((0, 0.24, 0.055))
    s.ball(c, (0.085, 0.082, 0.08), coat, 10, 7)
    m = c + Vector((0, -0.02, 0.06))
    s.ball(m, (0.055, 0.05, 0.036), belly, 8, 5)
    s.ball(m + Vector((0, 0.002, 0.036)), 0.016, INK, 6, 3)
    for k in (-1, 1):
        s.ball(c + Vector((k * 0.043, 0.028, 0.066)), 0.0135, INK, 5, 3)
        s.ball(c + Vector((k * 0.075, 0.04, 0.02)), 0.022, coat, 6, 3)
        s.on("wing_l" if k < 0 else "wing_r", (0.07, 0.04))
        s.rod((k * 0.08, 0.08, 0.04), (k * 0.03, 0.05, 0.1), 0.024, coat, 6)
        s.on("head", (0.15, 0.02))
    s.on("body")
    s.ball((0, 0.045, 0.1), (0.032, 0.04, 0.022), col("a8b0b4"), 7, 4)
    for k in (-1, 1):
        s.ball((k * 0.05, -0.2, 0.06), (0.028, 0.04, 0.034), coat, 6, 4)
    s.on("tail", (-0.2, 0))
    s.rod((0, -0.2, 0.0), (0, -0.4, 0.012), 0.036, coat, 7, 0.012)
    return s


# --- Birds --------------------------------------------------------------------------

def duck(young=3):
    """A duck on the water with its ducklings in a line behind."""
    def more(s, at):
        s.on("body")
        s.lathe([(0.043, -0.008), (0.043, 0.008)], col("f4f0e4"), at["head"] + Vector((0, -0.012, -0.052)), 8)
        down = col("f0cf55")
        for i in range(young):
            y, x = -0.25 - 0.14 * i, 0.018 * (-1) ** i
            s.ball((x, y, 0.022), (0.034, 0.046, 0.032), down, 7, 5)
            s.ball((x, y + 0.03, 0.068), 0.026, down, 7, 5)
            s.ball((x, y + 0.058, 0.064), (0.01, 0.014, 0.006), col("e8853a"), 5, 2)
            eyes(s, (x, y + 0.03, 0.068), 0.026, 0.7, 0.2, 0.2, 0.6)
    return fowl("9a7a5c", "b8977a", "7d6048", body=(0.075, 0.12, 0.07), neck=0.05, head=0.052, cap="3f7f5c", tips="f4f0e4",
                bill=(0.42, 0.9, 0.42), swims=True, extra=more)


def heron():
    def more(s, at):
        s.on("head", at["neck"])
        c, r = at["head"], at["r"]
        s.rod(c + Vector((0, -r * 0.4, r * 0.55)), c + Vector((0, -r * 2.8, r * 0.1)), 0.013, col("3a4458"), 5, 0.003)
    return fowl("8fa3b8", "f2f0ea", "71879f", beak="e8a33c", feet="c98a3c", body=(0.075, 0.125, 0.075), legs=0.3, neck=0.24, head=0.05,
                bill=(0.4, 1.9, 0.25), cap="5a6b84", tips="4a5a72", extra=more)


def owl(coat="a9835c", face="efe0c4", wing="86623f"):
    s = fowl(coat, face, wing, beak="e0a03a", body=(0.09, 0.08, 0.115), legs=0.02, neck=0.0, head=0.092, bill=(0.17, 0.3, 0.15), tail=0.05)
    c = Vector((0, 0.0624, 0.2155))
    s.on("head", (0.048, 0.17))
    for k in (-1, 1):
        s.ball(c + Vector((k * 0.038, 0.066, 0.016)), (0.042, 0.018, 0.044), col(face), 9, 5)
        s.ball(c + Vector((k * 0.038, 0.0795, 0.016)), (0.021, 0.007, 0.023), col("f2b83a"), 8, 4)
        s.ball(c + Vector((k * 0.038, 0.084, 0.016)), (0.0145, 0.006, 0.017), INK, 6, 3)
        s.lathe([(0.026, 0), (0.001, 0.06)], col(coat), c + Vector((k * 0.055, 0, 0.066)), 5, turn(k * 0.35, "Y"), cap=False)
    return s


def pelican():
    def more(s, at):
        s.on("head", at["neck"])
        s.ball(at["head"] + Vector((0, at["r"] * 1.7, -at["r"] * 0.75)), (at["r"] * 0.42, at["r"] * 1.2, at["r"] * 0.55), col("f2b25a"), 8, 5)
    return fowl("f3efe6", None, "f3efe6", beak="e8a050", feet="e8a050", body=(0.11, 0.155, 0.11), legs=0.08, neck=0.13, head=0.066,
                bill=(0.42, 2.0, 0.3), tips="4a4a58", extra=more)


# --- Many in one ----------------------------------------------------------------------

def many(name, count, one):
    def make():
        s = Creature()
        for i in range(count):
            s.member = i
            one(s, i)
        return s
    make.count = count
    return make


def fish(tints, long=0.13):
    def one(s, i):
        tint, r = col(tints[i % len(tints)]), long * (0.85 + 0.3 * ((i * 7) % 5) / 4)
        s.on("body")
        s.ball((0, 0, 0), (r * 0.27, r, r * 0.36), lambda p: blend(tint, (1, 1, 1), 0.45) if p.z < -r * 0.08 else tint, 7, 6)
        s.ball((0, -r * 0.05, r * 0.36), (r * 0.05, r * 0.35, r * 0.17), blend(tint, (0, 0, 0), 0.2), 5, 3)
        for k in (-1, 1):
            s.ball((0, -r * 1.12, k * r * 0.14), (r * 0.06, r * 0.32, r * 0.13), blend(tint, (0, 0, 0), 0.2), 5, 3, turn(-k * 0.6, "X"))
            s.ball((k * r * 0.2, r * 0.62, r * 0.1), r * 0.07, INK, 4, 2)
    return one


def flutter(tints, size=0.055):
    """Butterflies: two wings and a little body."""
    def one(s, i):
        tint = col(tints[i % len(tints)])
        s.on("body")
        s.ball((0, 0, 0), (size * 0.12, size * 0.6, size * 0.12), INK, 5, 3)
        for name, k in (("wing_l", -1), ("wing_r", 1)):
            s.on(name)
            for y, r in ((0.35, 0.62), (-0.38, 0.45)):
                for up in (1, -1):
                    ring = [Vector((k * size * (0.08 + r * (1 + math.cos(a)) * 0.75), size * (y + r * math.sin(a)), up * 0.001)) for a in (2 * math.pi * q / 7 for q in range(7))]
                    s.face(ring if k * up > 0 else ring, tint if up > 0 else blend(tint, (0, 0, 0), 0.15))
                    if k:
                        s.face(ring[::-1], tint)
    return one


def swift(body="34405a", belly="e9e4da", size=0.11, gull=False):
    def one(s, i):
        b, w = col(body), col(belly)
        s.on("body")
        s.ball((0, 0, 0), (size * 0.24, size, size * 0.22), lambda p: w if p.z < 0 else b, 7, 5)
        s.ball((0, size * 0.85, size * 0.05), size * 0.24, w if gull else b, 6, 4)
        if gull:
            s.rod((0, size, size * 0.04), (0, size * 1.35, 0), size * 0.09, col("efaa3c"), 5, size * 0.02)
        for k in (-1, 1):
            s.ball((k * size * 0.12, -size * 1.15, 0), (size * 0.09, size * 0.4, size * 0.04), w if gull else b, 5, 3, turn(k * 0.3, "Z"))
        for name, k in (("wing_l", -1), ("wing_r", 1)):
            s.on(name)
            s.ball((k * size * 0.75, size * 0.05, 0), (size * 0.72, size * 0.3, size * 0.05), b, 7, 3, turn(-k * 0.25, "Z"))
            s.ball((k * size * 1.7, -size * 0.25, 0), (size * 0.55, size * 0.17, size * 0.04), col("3a3f4c") if gull else b, 6, 3, turn(-k * 0.5, "Z"))
    return one


def bee(s, i):
    for q, c in enumerate(("f0b93a", "3a2d30", "f0b93a", "3a2d30")):
        s.on("body")
        s.ball((0, 0.03 - 0.02 * q, 0), (0.021 - 0.003 * abs(q - 1), 0.014, 0.021 - 0.003 * abs(q - 1)), col(c), 6, 4)
    for name, k in (("wing_l", -1), ("wing_r", 1)):
        s.on(name)
        s.ball((k * 0.028, 0.005, 0.018), (0.026, 0.014, 0.003), col("f2f6fa"), 6, 2)


def glow(s, i):
    s.on("body")
    s.ball((0, 0, 0), 0.02, col("f7e58a"), 5, 4)


CAST = {
    "deer": deer, "stag": lambda: deer(True), "fox": fox, "squirrel": squirrel,
    "owl": owl, "snowy_owl": lambda: owl("eef0f2", "ffffff", "cfd6de"),
    "goat": goat, "brown_goat": lambda: goat("a98a68"), "sheep": sheep, "dog": dog, "cat": cat,
    "hare": hare, "snow_hare": lambda: hare("f2f4f6"), "marmot": marmot, "capybara": capybara, "monkey": monkey,
    "tortoise": lambda: shelled(False), "turtle": lambda: shelled(True), "lizard": lizard,
    "frog": frog, "red_frog": lambda: frog("d8483a", "4a78c0"), "crab": crab,
    "seal": seal, "dolphin": dolphin, "pink_dolphin": lambda: dolphin("dc93a4", "f6dcdc"), "whale": whale, "octopus": octopus, "otter": otter,
    "raven": lambda: fowl("343a4e", None, "272c3e", beak="4a4e5c", feet="4a4e5c", body=(0.075, 0.115, 0.08), legs=0.06, neck=0.05, head=0.06, bill=(0.38, 1.1, 0.28)),
    "duck": duck, "heron": heron, "pelican": pelican,
    "gull": lambda: fowl("f6f3ec", None, "a9b4c2", body=(0.068, 0.11, 0.07), legs=0.06, neck=0.045, head=0.054, tips="3a3f4c"),
    "jay": lambda: fowl("c89a82", "ecd8c8", "4f86c0", beak="3a3a44", feet="7a5a4a", body=(0.05, 0.075, 0.052), legs=0.04, neck=0.03, head=0.043, tips="33384a"),
    "songbird": lambda: fowl("6f9fc8", "f2a873", "4f7fae", beak="4a4a54", feet="7a5a4a", body=(0.045, 0.062, 0.047), legs=0.035, neck=0.022, head=0.04),
    "parrot": lambda: fowl("d23f38", None, "2f6fc0", beak="efe6d2", feet="5a5a64", body=(0.06, 0.085, 0.07), legs=0.03, neck=0.045, head=0.056, bill=(0.42, 0.65, 0.34), tail=0.2, tips="f0c13c"),
}
FLOCKS = {
    "carp": many("carp", 5, fish(("e8743a", "f4efe4", "e8a23a", "d8503a", "f4efe4"), 0.14)),
    "silver_fish": many("silver_fish", 9, fish(("8fb8cf", "b9d3dd", "6f9fc0"), 0.1)),
    "bright_fish": many("bright_fish", 7, fish(("f2b63a", "e8643a", "3f9fc8"), 0.12)),
    "butterflies": many("butterflies", 6, flutter(("3f8fe0", "f2a83a", "e8628a"))),
    "bees": many("bees", 8, bee), "fireflies": many("fireflies", 12, glow),
    "swifts": many("swifts", 6, swift()), "gulls": many("gulls", 5, swift("aebaca", "f6f3ec", 0.17, True)),
    "hawk": many("hawk", 1, swift("8a5a38", "ecd9b8", 0.26)),
}
