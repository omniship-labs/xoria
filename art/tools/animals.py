"""The animals of the lands, as soft rounded figures (figures.py), front facing +Y.

    from animals import deer, fox, squirrel, bird, sheep

Each returns a Blender mesh with its origin at the middle of its feet. Sizes follow the
scale reference in docs/design/02-art-bible.md (a villager is 1 m tall).
"""
from figures import Figure
from palette import colour


def _legs(fig, xs, ys, hip, foot, r, col, hoof=None):
    for x in xs:
        for y in ys:
            fig.capsule((x, y, hip), (x * 1.05, y, foot + r), r, col)
            if hoof:
                fig.ball((x * 1.05, y, foot + r * 0.8), r * 1.05, hoof)


def deer(land=None, stag=False, grazing=False, tris=700):
    """A red deer, about 1.1 m to the top of its head (a doe) or 1.5 m with antlers."""
    coat, belly, dark = colour("deer", land), colour("deer_belly", land), colour("bark_dark", land)
    f = Figure("stag" if stag else "deer", resolution=0.018)
    f.ball((0, 0, 0.66), 0.17, coat, scale=(0.95, 2.1, 1.05))
    f.ball((0, -0.04, 0.6), 0.13, belly, scale=(0.9, 1.9, 0.7))
    f.ball((0, -0.34, 0.7), 0.05, belly, scale=(1.1, 0.6, 1.0))  # rump patch
    _legs(f, (-0.09, 0.09), (-0.27, 0.26), 0.56, 0.0, 0.032, coat, dark)
    if grazing:
        neck = [(0, 0.28, 0.7), (0, 0.42, 0.45), (0, 0.48, 0.2)]
        head = (0, 0.53, 0.12)
        nose = (0, 0.62, 0.06)
    else:
        neck = [(0, 0.28, 0.72), (0, 0.38, 0.92), (0, 0.42, 1.02)]
        head = (0, 0.47, 1.06)
        nose = (0, 0.58, 1.02)
    f.limb(neck, (0.075, 0.065, 0.06), coat)
    f.ball(head, 0.075, coat, scale=(0.85, 1.3, 0.9))
    f.ball(nose, 0.04, dark)
    for s in (-1, 1):
        f.ball((s * 0.06, head[1] - 0.03, head[2] + 0.07), 0.035, coat, scale=(1.4, 0.5, 1.0))  # ears
    f.ball((0, -0.4, 0.74), 0.04, belly)  # tail
    if stag:
        a = f.hard
        for s in (-1, 1):
            base = (s * 0.04, head[1] - 0.02, head[2] + 0.06)
            mid = (s * 0.16, head[1] - 0.06, head[2] + 0.28)
            top = (s * 0.2, head[1] - 0.12, head[2] + 0.46)
            a.tube(base, mid, 0.014, 0.011, colour("wood_cut", land), 5)
            a.tube(mid, top, 0.011, 0.006, colour("wood_cut", land), 5)
            a.tube(mid, (s * 0.25, head[1] + 0.05, head[2] + 0.36), 0.009, 0.005, colour("wood_cut", land), 5)
    return f.mesh(tris=tris)


def fox(land=None, curled=False, tris=500):
    """A fox, about 0.45 m tall, sitting up or curled asleep."""
    red, white, dark = colour("fox", land), colour("white", land), colour("black", land)
    f = Figure("fox", resolution=0.012)
    if curled:
        f.ball((0, 0, 0.11), 0.15, red, scale=(1.3, 1.0, 0.7))
        f.ball((0.12, 0.14, 0.1), 0.07, red, scale=(1.0, 1.3, 0.9))  # head on the paws
        f.ball((0.13, 0.24, 0.09), 0.03, dark)
        f.limb([(-0.18, 0.0, 0.08), (-0.12, 0.2, 0.07), (0.02, 0.25, 0.06)], (0.07, 0.06, 0.04), red)
        f.ball((0.04, 0.25, 0.06), 0.045, white)  # tail tip
        for s in (-1, 1):
            f.ball((0.12 + s * 0.04, 0.12, 0.17), 0.028, red, scale=(0.7, 0.5, 1.3))
    else:
        f.ball((0, -0.02, 0.2), 0.11, red, scale=(0.9, 1.1, 1.3))
        f.ball((0, 0.06, 0.22), 0.07, white, scale=(0.8, 0.7, 1.2))  # chest
        f.ball((0, 0.06, 0.4), 0.075, red)
        f.ball((0, 0.15, 0.38), 0.04, white, scale=(0.8, 1.4, 0.7))  # muzzle
        f.ball((0, 0.21, 0.385), 0.016, dark)
        for s in (-1, 1):
            f.ball((s * 0.045, 0.05, 0.47), 0.028, red, scale=(0.7, 0.5, 1.4))
            f.capsule((s * 0.04, 0.06, 0.16), (s * 0.04, 0.08, 0.02), 0.022, dark)
        f.limb([(0, -0.12, 0.1), (0.1, -0.12, 0.03), (0.2, 0.02, 0.02)], (0.055, 0.06, 0.045), red)
        f.ball((0.22, 0.06, 0.02), 0.035, white)
    return f.mesh(tris=tris)


def squirrel(land=None, tris=300):
    """A red squirrel sitting up, about 0.2 m tall, tail curled over its back."""
    red, belly, dark = colour("squirrel", land), colour("cream", land), colour("black", land)
    f = Figure("squirrel", resolution=0.008)
    f.ball((0, 0, 0.07), 0.05, red, scale=(0.9, 1.0, 1.3))
    f.ball((0, 0.03, 0.07), 0.035, belly, scale=(0.8, 0.6, 1.2))
    f.ball((0, 0.03, 0.14), 0.035, red)
    f.ball((0, 0.065, 0.135), 0.012, dark)
    for s in (-1, 1):
        f.ball((s * 0.02, 0.02, 0.18), 0.012, red, scale=(0.6, 0.5, 1.6))
    f.limb([(0, -0.05, 0.03), (0, -0.1, 0.1), (0, -0.07, 0.2), (0, -0.02, 0.22)], (0.03, 0.045, 0.045, 0.03), red)
    return f.mesh(tris=tris)


def bird(land=None, kind="jay", tris=200):
    """A small perching bird, about 0.15 m long: a jay (pinkish-brown, blue wing patch)."""
    body = colour("jay", land) if kind == "jay" else colour("leather", land)
    f = Figure(kind, resolution=0.006)
    f.ball((0, 0, 0.06), 0.04, body, scale=(0.9, 1.4, 0.9))
    f.ball((0, 0.05, 0.09), 0.028, body)
    f.capsule((0, -0.05, 0.06), (0, -0.11, 0.05), 0.016, colour("black", land))
    for s in (-1, 1):
        f.ball((s * 0.034, 0.0, 0.07), 0.018, colour("jay_blue", land), scale=(0.5, 1.5, 0.8))
    f.hard.tube((0, 0.07, 0.09), (0, 0.1, 0.087), 0.008, 0.001, colour("black", land), 4)
    f.hard.tube((0, 0.01, 0.03), (0, 0.01, 0.0), 0.004, 0.004, colour("black", land), 4, caps=False)
    return f.mesh(tris=tris)


def sheep(land=None, tris=500):
    """A woolly sheep, about 0.45 m tall."""
    wool, face = colour("white", land), colour("black", land)
    f = Figure("sheep", resolution=0.014)
    f.ball((0, 0, 0.3), 0.16, wool, scale=(1.0, 1.4, 0.9))
    f.ball((0, 0.24, 0.36), 0.065, face, scale=(0.8, 1.2, 0.9))
    for s in (-1, 1):
        f.ball((s * 0.06, 0.2, 0.4), 0.025, face, scale=(1.6, 0.6, 0.6))
    _legs(f, (-0.07, 0.07), (-0.14, 0.14), 0.22, 0.0, 0.022, face)
    return f.mesh(tris=tris)
