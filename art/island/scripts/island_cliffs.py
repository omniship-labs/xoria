"""Sculpt the island's cliffs and what hangs and spills over them.

    pip install bpy numpy scipy pillow meshoptimizer
    python art/island/scripts/island_edges.py    # first: the ground out to the rim, models/rim.json
    python art/island/scripts/island_cliffs.py

Writes assets/art/island/island.glb, one painted picture per land beside it, and rock_detail.png.

The cliffs are one closed surface round the island, from under the ground's lip down the wall and in
along the underside to the rock's point. Every point of a fine grid (6 cm) is pushed in or out by the
land's own kind of rock (STYLES), so each crack, ledge and boulder is really there, from any side.
From that fine shape come two things: a light mesh, as near as 15 mm to it, and the land's picture,
painted on the shape itself (its cracks, worn edges, moss and layers lie exactly where they are
modelled). Nothing is a painting of rock glued to a flat wall.

Each land's rock:

- pine wood: grey granite in big broken blocks under dark earth, roots and ferns hanging out of it;
- snowy ridge: a wall of fluted blue ice under a deep snow cornice with icicles;
- cliff falls: dark slate in thin jutting layers with turf on the ledges;
- rust wastes: sandstone in soft and hard bands of rust, ochre and cream, with gullies the sand runs in;
- pirate cove: pale limestone rounded and undercut by the sea;
- blossom hills: big round garden boulders set in mossy earth, blossom trailing down;
- jungle falls: tall mossy limestone buttresses with lianas and ferns;
- standing stones: round columns of grey rock in narrowing drums, with turfed ledges.

Nodes, one set per land: "cliff_<land>" the rock, "hung_<land>" the plants, roots and ice (the game
hides them from far away), "lip_<land>" the ground rolling over the rim, and
"spill_<kind>_<land>" flat ribbons that say where something runs over the rim, which assets/art/island_post_import.gd turns into falling water, sand or mist.
"""
import json, math, sys, time
from pathlib import Path

import bpy
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d, map_coordinates

here = Path(__file__).resolve()
repo = here.parents[3]
sys.path.insert(0, str(here.parent))
import falling  # noqa: E402
import rim  # noqa: E402
from rock import Cells, corner_normals, fbm, mix, noise, painted, rgb, simplify, smooth  # noqa: E402

OUT = repo / "assets/art/island"
PAINTED = here.parents[1] / "textures"
TIP = np.array([-2.5, -3.0, -21.0])  # the rock's point; it leans a little, like a hanging crag
COLS = 2880
WALL_ROWS, UNDER_ROWS = 156, 104
ROWS = WALL_ROWS + UNDER_ROWS
ERROR = 0.04  # metres the light mesh may stray from the sculpted shape near the lip
DEEP = 1.5
OUTER = ["pine_wood", "snowy_ridge", "cliff_falls", "rust_wastes", "pirate_cove", "blossom_hills", "jungle_falls",
         "standing_stones"]
PICTURE = {True: (1536, 512), False: (704, 512)}  # corner lands, side lands
START = time.time()


def say(*a):
    print("%5.1f s" % (time.time() - START), *a, flush=True)


# --- The plain shape: wall and underside before any rock. ----------------------------------------
data = json.loads((here.parents[1] / "models/rim.json").read_text())
angle = np.arange(COLS) * 360.0 / COLS
ray = np.arange(0, rim.RAYS + 1, 2)  # the fill is laid every second ray, so the wall's top follows those
height = np.interp(angle * rim.RAYS / 360, ray, np.array(data["height"] + data["height"][:1])[ray])
land_at = np.array([OUTER.index(data["land"][int(a * rim.RAYS / 360)]) for a in angle])
SEA = OUTER.index("pirate_cove")
reach_at = np.interp(angle * rim.RAYS / 360, ray,
                     [rim.reach(k * 360 / rim.RAYS, data["land"][k % rim.RAYS] == "pirate_cove") for k in ray])
rad = np.radians(angle)
way = np.stack([np.cos(rad), np.sin(rad)], 1)
along = rad * rim.RADIUS

# How much each land's rock has a say at each angle: they grow into each other over a metre or so.
share = np.stack([gaussian_filter1d((land_at == i).astype(float), 0.45 / (along[1] - along[0]), mode="wrap") for i in range(8)])
share /= share.sum(0)
FOOT = dict(pine_wood=-5.2, snowy_ridge=-7.4, cliff_falls=-7.0, rust_wastes=-6.6, pirate_cove=-6.0, blossom_hills=-4.6,
            jungle_falls=-6.2, standing_stones=-6.6)
LIP = dict(pine_wood=0.32, snowy_ridge=1.0, cliff_falls=0.3, rust_wastes=0.3, pirate_cove=0.12, blossom_hills=0.42,
           jungle_falls=0.5, standing_stones=0.3)
foot_y = sum(share[i] * FOOT[k] for i, k in enumerate(OUTER))
ring = np.stack([way[:, 0] * rim.RADIUS, way[:, 1] * rim.RADIUS, np.zeros(COLS)], 1)
foot_y = foot_y + 1.1 * fbm(ring, 7.0, 3, 2)
lip = sum(share[i] * LIP[k] for i, k in enumerate(OUTER))
lip_deep = lip * np.clip(0.85 + 1.1 * fbm(ring, 1.7, 5) + 0.55 * noise(ring, 0.4, 6) + 0.35 * noise(ring, 0.14, 9), 0.3, 2.2)

# Behind the cliff falls the crag stands on the rim itself in many places: no turf rolls over it there.
bare = np.array([rim.bare(a) for a in angle]) * share[OUTER.index("cliff_falls")]
lip_deep = lip_deep * (1 - bare)

# Rows: a few round the lip, evenly down the wall, then in along the underside.
base = np.zeros((ROWS, COLS, 3))
under = np.zeros((ROWS, COLS))
depth = np.zeros((ROWS, COLS))
start_r = rim.RADIUS + reach_at
tuck = 0.3 + 0.35 * share[SEA]  # the sea's falls hang clear of the rock behind them
for r in range(ROWS):
    if r < WALL_ROWS:
        t = r / (WALL_ROWS - 1)
        fall = (0.35 * t + 0.65 * t ** 1.35)
        z = height + (foot_y - height) * fall
        q = height - z
        out = start_r - tuck * smooth(0.0, 0.5, q) - 0.07 * q
        base[r, :, :2] = way * out[:, None]
    else:
        t = (r - WALL_ROWS + 1) / UNDER_ROWS
        t = t ** 1.12
        z = foot_y + (TIP[2] - foot_y) * t
        wall = np.linalg.norm(base[WALL_ROWS - 1, :, :2], axis=1)
        out = wall * np.maximum(1 - t, 0) ** 0.86 + 0.02
        base[r, :, :2] = way * out[:, None] + TIP[:2] * (t ** 2)[..., None] if np.ndim(t) else way * out[:, None] + TIP[:2] * t ** 2
        under[r] = smooth(0.0, 0.12, t)
    base[r, :, 2] = z
    depth[r] = height - z


def normals_of(p):
    down = np.gradient(p, axis=0)
    round_ = (np.roll(p, -1, 1) - np.roll(p, 1, 1)) / 2
    n = np.cross(down, round_)
    return n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)


push = normals_of(base)
push[ROWS - 3:] = (0, 0, -1)
P = base.reshape(-1, 3)
Q = depth.reshape(-1)
U = under.reshape(-1)
S = np.tile(along, ROWS)
Z = P[:, 2]
LIPQ = np.tile(lip_deep, ROWS)


def spill_cut(kind_lands, most=0.5):
    """How far what spills over has worn the wall back: a groove under each spill."""
    out = np.zeros(COLS)
    for s in rim.SPILLS:
        if s["land"] in kind_lands and s["deep"] > 0:
            off = np.abs((angle - s["at"] + 180) % 360 - 180) * math.pi / 180 * rim.RADIUS
            out = np.maximum(out, most * (1 - smooth(s["wide"] * 0.35, s["wide"] * 0.75 + 0.3, off)))
    return np.tile(out, ROWS)


# --- The rock of each land. ----------------------------------------------------------------------
# Each takes the points it covers (a mask over the grid) and gives how far they stand out (metres),
# their colour, how cracked they are (0..1) and where moss, turf or snow may lie (a colour or None).
def warp(p, much, size, seed):
    return p + much * np.stack([noise(p, size, seed + k) for k in range(3)], 1)


def tones(pick, colours):
    c = np.array(colours) / 255.0 * 0.84
    x = np.clip(pick, 0, 0.9999) * len(c)
    return c[x.astype(int)]


def granite(m):
    p = warp(P[m], 0.25, 1.3, 11)
    big, mid, small = Cells(p, (2.5, 2.5, 3.1), 21), Cells(p, (1.05, 1.05, 1.3), 22), Cells(p, 0.42, 23)
    crack = np.maximum(1 - smooth(0.0, 0.085, big.edge), 0.75 * (1 - smooth(0.0, 0.05, mid.edge)))
    d = 0.75 * (big.pick() - 0.5) + 0.32 * big.tilt() + 0.3 * (mid.pick() - 0.5) + 0.28 * mid.tilt() + 0.13 * small.tilt()
    d -= 0.3 * (1 - smooth(0.0, 0.16, big.edge)) + 0.1 * (1 - smooth(0.0, 0.07, mid.edge))
    colour = tones(0.55 * mid.pick(1) + 0.45 * big.pick(1), [(112, 114, 116), (128, 129, 128), (120, 118, 114), (140, 140, 137)])
    colour = colour * (0.93 + 0.14 * small.pick(1))[:, None]
    q = Q[m]
    soil = 1 - smooth(0.75, 1.0, q + 0.45 * noise(p, 1.4, 31) + 0.15 * noise(p, 0.3, 32))
    lumps = Cells(p, 0.2, 33)
    d = d * (1 - soil) + soil * (-0.28 + 0.1 * (lumps.pick() - 0.5) + 0.12 * noise(p, 0.7, 34) + 0.05 * smooth(0, 0.05, lumps.edge))
    earth = tones(lumps.pick(1), [(92, 66, 46), (104, 76, 52), (84, 60, 44), (118, 90, 64)])
    colour = mix(colour, earth, soil)
    return d, colour, crack * (1 - soil), rgb(82, 98, 54), 0.35


def ice(m):
    p = warp(P[m], 0.18, 1.6, 41)
    s = np.stack([p[:, 0], p[:, 1], p[:, 2]], 1)
    big, mid, small = Cells(s, (1.5, 1.5, 9.0), 42), Cells(s, (0.62, 0.62, 3.6), 43), Cells(p, (0.5, 0.5, 0.9), 44)
    dome = lambda c, w: np.sqrt(np.clip(1 - (1 - np.clip(c.edge / w, 0, 1)) ** 2, 0, 1))
    d = 0.75 * (big.pick() - 0.5) + 0.42 * dome(big, 0.5) + 0.26 * dome(mid, 0.2) + 0.14 * mid.tilt() + 0.1 * small.tilt() - 0.45
    crack = 1 - smooth(0.0, 0.12, big.edge)
    deep = np.clip(1 - dome(big, 0.5) * 0.7 - dome(mid, 0.2) * 0.45, 0, 1)
    colour = mix(rgb(186, 198, 204), rgb(108, 146, 166), deep)
    colour = mix(colour, rgb(70, 118, 150), crack * 0.7)
    colour = colour * (0.94 + 0.12 * small.pick(1))[:, None]
    layers = np.sin(Z[m] * 7.0 + 1.6 * noise(P[m], 2.2, 45))
    colour = mix(colour, rgb(216, 226, 230), 0.4 * smooth(0.55, 0.95, layers))
    return d, colour, crack * U[m], rgb(206, 216, 228), 0.25


def iceberg(m):
    """Below its cliff the snowy ridge goes on as an iceberg does: great smooth faces, bluer the deeper."""
    p = warp(P[m], 0.4, 2.6, 46)
    huge, big, mid = Cells(p, (3.4, 3.4, 4.6), 47), Cells(p, (1.5, 1.5, 2.2), 48), Cells(p, (0.6, 0.6, 0.8), 49)
    d = 1.3 * (huge.pick() - 0.5) + 0.75 * huge.tilt() + 0.35 * (big.pick() - 0.5) + 0.4 * big.tilt() + 0.12 * mid.tilt()
    crack = 0.7 * (1 - smooth(0.0, 0.1, huge.edge))
    sunk = smooth(-5.0, -17.0, P[m][:, 2] + 1.2 * noise(p, 1.6, 40))
    colour = mix(rgb(196, 206, 210), rgb(104, 142, 162), sunk) * (0.88 + 0.24 * big.pick(1) + 0.1 * mid.pick(1))[:, None]
    veins = np.sin(P[m][:, 2] * 3.2 + 2.6 * noise(P[m], 2.4, 39))
    return d, mix(colour, rgb(216, 228, 232), 0.4 * smooth(0.8, 0.98, veins)), crack


def slate(m):
    p = P[m]
    z = p[:, 2] + 0.22 * noise(p, (9, 9, 60), 51) + 0.03 * noise(p, 0.8, 52)
    # Layers of uneven thickness; each breaks off at its own place, block by block along the wall.
    edges = np.cumsum(np.random.default_rng(52).choice([0.12, 0.16, 0.22, 0.3, 0.46, 0.62], 90, p=[.15, .2, .25, .2, .12, .08]))
    level = -z + 6.0
    k = np.clip(np.searchsorted(edges, level), 0, 89)
    top, bottom = np.where(k > 0, edges[np.maximum(k - 1, 0)], 0), edges[k]
    seam = np.minimum(level - top, bottom - level)
    flat = np.stack([p[:, 0], p[:, 1], k * 50.0], 1)
    long_ = Cells(warp(flat, 0.18, 0.8, 53), (1.5, 1.5, 50), 54)
    long_.away[:, 2] = 0
    bays = Cells(warp(p, 0.4, 2.0, 55), (3.2, 3.2, 2.6), 56)
    thick = np.clip((bottom - top) / 0.4, 0.45, 1)  # a thin layer can't stand out far
    d = 0.6 * thick * (long_.pick() - 0.5) + 0.6 * (bays.pick() - 0.5) + 0.12 * long_.tilt() + 0.12 * bays.tilt()
    d += 0.05 * noise(p, 0.35, 57) - 0.09 * (1 - smooth(0, 0.035, seam)) - 0.16 * (1 - smooth(0, 0.07, long_.edge))
    crack = np.maximum(1 - smooth(0.0, 0.03, seam), 1 - smooth(0.0, 0.05, long_.edge))
    pick = 0.6 * long_.pick(1) + 0.4 * bays.pick(1)
    colour = tones(pick, [(82, 92, 108), (96, 106, 120), (74, 82, 98), (110, 118, 128)])
    # Weathered pale near the top, like the crag that stands on it (crags.py), block by block.
    pale = tones(pick, [(104, 113, 126), (118, 126, 136), (94, 103, 118), (130, 136, 142)])
    colour = mix(colour, pale, smooth(4.6, 0.4, Q[m] + 2.4 * (long_.pick(2) - 0.5)))
    return d, colour, crack * 0.9, rgb(86, 106, 56), 0.85


def sandstone(m):
    p = P[m]
    z = p[:, 2] + 0.5 * noise(p, (11, 11, 80), 61) + 0.05 * noise(p, 1.1, 62)
    edges = np.cumsum(np.random.default_rng(61).uniform(0.28, 1.05, 60))
    level = -z + 6.0
    k = np.clip(np.searchsorted(edges, level), 0, 59)
    top = np.where(k > 0, edges[np.maximum(k - 1, 0)], 0)
    t = (level - top) / (edges[k] - top)
    own = np.random.default_rng(63)
    hard = own.uniform(0, 1, 60)[k]
    belly = np.sin(np.pi * np.clip(t, 0, 1)) ** 0.6
    joints = Cells(warp(p, 0.3, 1.8, 64), (2.6, 2.6, 5.0), 65)
    fine = np.sin(level * 38 + 2.5 * noise(p, 1.0, 66)) + 0.8 * np.sin(level * 17 + 3 * noise(p, 1.4, 69))
    d = (hard - 0.5) * 0.75 + 0.2 * belly * (0.5 + hard) - 0.2 + 0.4 * (joints.pick() - 0.5) + 0.16 * joints.tilt()
    d -= 0.3 * (1 - smooth(0, 0.22, joints.edge)) + 0.012 * fine
    caves = smooth(0.42, 0.62, noise(p, (1.6, 1.6, 0.8), 67)) * (hard < 0.6)
    d += 0.1 * noise(p, 0.8, 68) - 0.45 * caves
    bands = np.array([(176, 92, 58), (194, 122, 76), (156, 76, 52), (196, 138, 90), (184, 104, 64), (166, 84, 56), (198, 134, 84)]) / 255
    colour = bands[own.permutation(np.arange(60) % 7)[k]] * (0.95 + 0.1 * joints.pick(1))[:, None] * (1 + 0.045 * np.sign(fine) * smooth(0.1, 0.4, np.abs(fine)))[:, None]
    crack = np.maximum(1 - smooth(0.0, 0.05, joints.edge), 0.55 * (1 - smooth(0, 0.06, np.minimum(t, 1 - t))))
    return d, colour, crack * 0.8, rgb(196, 118, 72), 0.7


def limestone(m):
    p = warp(P[m], 0.3, 1.2, 71)
    big, mid = Cells(p, (2.0, 2.0, 1.7), 72), Cells(p, (0.8, 0.8, 0.7), 73)
    dome = lambda c, w: np.sqrt(np.clip(1 - (1 - np.clip(c.edge / w, 0, 1)) ** 2, 0, 1))
    d = 0.6 * (big.pick() - 0.5) + 0.42 * dome(big, 0.6) + 0.14 * dome(mid, 0.24) - 0.5
    pits = smooth(0.35, 0.6, noise(p, 0.3, 74))
    d -= 0.07 * pits + 0.3 * smooth(0.3, 0.7, noise(P[m], (6, 6, 0.9), 75))  # notches the sea has cut
    d -= 0.45 * share[SEA][np.nonzero(m)[0] % COLS]
    colour = tones(big.pick(1), [(214, 204, 178), (198, 192, 172), (224, 214, 188), (186, 184, 170)]) * (0.94 + 0.1 * mid.pick(1))[:, None]
    wet = smooth(3.4, 0.2, Q[m] + noise(p, 1.0, 76))
    colour = mix(colour, colour * rgb(132, 158, 150), wet * 0.8)
    return d, colour, 0.8 * (1 - smooth(0.0, 0.06, big.edge)), rgb(86, 116, 84), 0.45


def boulders(m):
    p = warp(P[m], 0.15, 0.9, 81)
    big, mid = Cells(p, (1.75, 1.75, 1.25), 82, 0.7), Cells(p, (0.62, 0.62, 0.45), 83, 0.8)
    round_ = lambda c, w: np.sqrt(np.clip(1 - (1 - np.clip(c.edge / w, 0, 1)) ** 2, 0, 1))
    here_ = smooth(0.12, 0.3, big.pick(7))  # here and there the gap between boulders is packed with small stones
    d = here_ * (0.72 * round_(big, 0.62) + 0.3 * (big.pick() - 0.5) + 0.16 * big.tilt()) \
        + (1 - here_) * (0.3 * round_(mid, 0.22) + 0.14 * (mid.pick() - 0.5) + 0.05) - 0.5
    d += 0.03 * noise(p, 0.3, 84)
    edge = np.where(here_ > 0.5, big.edge, mid.edge)
    gap = 1 - smooth(0.02, 0.13, edge)
    colour = np.where((here_ > 0.5)[:, None], tones(big.pick(1), [(142, 142, 132), (126, 130, 126), (154, 148, 134), (134, 132, 120)]),
                      tones(mid.pick(1), [(138, 136, 126), (120, 124, 118), (150, 144, 130)]))
    veins = smooth(0.8, 1.0, np.sin(p[:, 2] * 9 + 5 * noise(p, 1.1, 85)))
    colour = mix(colour, colour * 1.14, veins * 0.6)
    colour = mix(colour, rgb(78, 92, 48) * (0.9 + 0.25 * noise(p, 0.14, 86))[:, None], gap * (1 - 0.8 * U[m]))  # moss packs the gaps
    return d, colour, gap * 0.35, rgb(88, 112, 54), 0.75


def buttress(m):
    p = warp(P[m], 0.35, 1.5, 91)
    big, mid, small = Cells(p, (1.9, 1.9, 5.5), 92), Cells(p, (0.9, 0.9, 1.4), 93), Cells(p, 0.36, 94)
    round_ = np.sqrt(np.clip(1 - (1 - np.clip(big.edge / 0.7, 0, 1)) ** 2, 0, 1))
    d = 0.9 * (big.pick() - 0.5) + 0.55 * round_ + 0.26 * (mid.pick() - 0.5) + 0.26 * mid.tilt() + 0.1 * small.tilt() - 0.5
    d -= 0.13 * (1 - smooth(0, 0.08, mid.edge))
    crack = np.maximum(1 - smooth(0.0, 0.12, big.edge), 0.7 * (1 - smooth(0.0, 0.05, mid.edge)))
    colour = tones(0.5 * mid.pick(1) + 0.5 * big.pick(1), [(126, 128, 108), (112, 118, 98), (140, 138, 118), (120, 116, 96)])
    drip = smooth(0.1, 0.5, noise(p, (0.4, 0.4, 3.5), 95) - 0.12 * Q[m] + 0.3)  # green runs down from the lip
    colour = mix(colour, rgb(88, 112, 54) * (0.92 + 0.2 * noise(p, 0.16, 96))[:, None], 0.75 * drip * (1 - U[m]))
    return d, colour, crack, rgb(74, 104, 44), 0.9


def columns(m):
    p = P[m]
    upright = np.stack([p[:, 0] + 0.05 * noise(p, 1.5, 101), p[:, 1] + 0.05 * noise(p, 1.5, 102), np.zeros(len(p))], 1)
    col = Cells(upright, (1.15, 1.15, 50.0), 103, 0.55)
    col.away[:, 2] = 0
    # Each column is cut into drums; each drum a little narrower than the one above, or broken away.
    tall = 0.75 + 0.9 * col.pick(1)
    lev = (-p[:, 2] + 9 * col.pick(2) + 0.05 * noise(p, 0.9, 104)) / tall
    drum = np.floor(lev)
    t = lev - drum
    own = _pick(col, drum, 1)
    round_ = np.sqrt(np.clip(1 - (1 - np.clip(col.edge / 0.5, 0, 1)) ** 2, 0, 1))
    d = 0.62 * round_ + 0.7 * (col.pick(3) - 0.5) + 0.34 * (own - 0.5) - 0.09 * t * (1 + own) - 0.45
    d += 0.25 * col.tilt() * 0.5
    seam = np.minimum(t, 1 - t) * tall
    d -= 0.08 * (1 - smooth(0.0, 0.05, seam))
    chips = Cells(p, 0.4, 105)
    d += 0.07 * chips.tilt()
    crack = np.maximum(1 - smooth(0.0, 0.1, col.edge), 1 - smooth(0.0, 0.035, seam))
    colour = tones(0.5 * own + 0.5 * col.pick(4), [(136, 136, 134), (120, 121, 122), (148, 146, 140), (128, 126, 122)]) * (0.94 + 0.1 * chips.pick(1))[:, None]
    lichen = smooth(0.45, 0.6, noise(p, 0.55, 106))
    colour = mix(colour, rgb(170, 168, 138), lichen * 0.45)
    return d, colour, crack * 0.95, rgb(86, 98, 56), 0.85


def _pick(cells, extra, seed):
    n = (cells.id * 7349 + extra.astype(np.int64) * 9151 + seed * 131).astype(np.int64)
    n = (n ^ (n >> 7)) * 1274126177 & 0x7FFFFFFF
    n = (n ^ (n >> 15)) * 668265263 & 0x7FFFFFFF
    return (n ^ (n >> 13)) % 10007 / 10007


def deep_rock(m):
    """The shared rock below all the edges: big hanging blocks."""
    p = warp(P[m], 0.5, 3.0, 111)
    huge, big, mid = Cells(p, (4.4, 4.4, 5.2), 112), Cells(p, (1.9, 1.9, 2.4), 113), Cells(p, 0.8, 114)
    d = 1.7 * (huge.pick() - 0.5) + 0.35 * huge.tilt() + 0.7 * (big.pick() - 0.5) + 0.35 * big.tilt() + 0.22 * mid.tilt()
    d -= 0.45 * (1 - smooth(0.0, 0.3, huge.edge)) + 0.18 * (1 - smooth(0.0, 0.12, big.edge))
    crack = np.maximum(1 - smooth(0.0, 0.14, huge.edge), 0.8 * (1 - smooth(0.0, 0.07, big.edge)))
    colour = tones(0.5 * big.pick(1) + 0.5 * huge.pick(1), [(136, 118, 102), (122, 106, 94), (148, 130, 112), (128, 114, 104)])
    return d, colour * (0.93 + 0.14 * mid.pick(1))[:, None], crack


STYLES = dict(pine_wood=granite, snowy_ridge=ice, cliff_falls=slate, rust_wastes=sandstone, pirate_cove=limestone,
              blossom_hills=boulders, jungle_falls=buttress, standing_stones=columns)
# The ground that rolls over the rim, and how far it stands out over the rock.
TURF = dict(pine_wood=(rgb(62, 82, 42), 0.2), snowy_ridge=(rgb(208, 218, 230), 0.42), cliff_falls=(rgb(74, 98, 48), 0.2),
            rust_wastes=(rgb(188, 92, 56), 0.12), pirate_cove=(rgb(206, 196, 170), 0.02), blossom_hills=(rgb(92, 118, 52), 0.26),
            jungle_falls=(rgb(70, 104, 42), 0.3), standing_stones=(rgb(84, 94, 56), 0.2))

N = ROWS * COLS
disp, colour, crack = np.zeros(N), np.zeros((N, 3)), np.zeros(N)
moss, moss_most = np.zeros((N, 3)), np.zeros(N)
turf, turf_out = np.zeros((N, 3)), np.zeros(N)
grain = 0.35 * noise(P, 0.5, 7) + 0.25 * noise(P, 0.15, 8)  # ragged where two lands' rock meets
# Where two lands meet, the seam wanders in and out down the wall, never in a straight line.
stray = (0.25 + 0.75 * smooth(0.0, 1.6, Q)) * (1.5 * noise(P, 2.1, 141) + 0.7 * noise(P, 0.8, 142) + 0.3 * noise(P, 0.3, 143))
seam = (np.tile(np.arange(COLS), ROWS) + np.rint(stray / (along[1] - along[0])).astype(int)) % COLS
weights = share[:, seam]
SNOW = OUTER.index("snowy_ridge")
frost = gaussian_filter1d(share[SNOW], 1.5 / (along[1] - along[0]), mode="wrap")[seam]
winner = np.argmax(np.where(weights > 0.01, weights + 0.4 * np.stack([noise(P, 0.6, 200 + i) for i in range(8)]), -9), 0)
for i, key in enumerate(OUTER):
    m = (weights[i] > 0.01) & (U < 0.999)
    d, c, k, green, most = STYLES[key](m)
    disp[m] += weights[i][m] * d
    mine = winner[m] == i
    spots = np.nonzero(m)[0][mine]
    colour[spots], crack[spots], moss[spots], moss_most[spots] = c[mine], k[mine], green, most
    everywhere = winner == i
    turf[everywhere] = TURF[key][0]
    turf_out += weights[i] * TURF[key][1]
    say("rock of", key)
disp -= spill_cut(["cliff_falls", "pine_wood", "jungle_falls", "blossom_hills"], 0.35) * smooth(0.2, 0.8, Q) * (1 - U)
disp -= spill_cut(["rust_wastes"], 0.7) * smooth(0.1, 0.8, Q) * (1 - smooth(4.0, 7.0, Q))

d, c, k = deep_rock(U > 0.001)
m = U > 0.001
disp[m] = disp[m] * (1 - U[m]) + d * U[m]
ragged = smooth(0.35, 0.65, U[m] + 0.7 * grain[m])
# The snowy ridge's part of it is ice to near the tip.
berg = weights[SNOW][m] * smooth(-19.5, -17.0, P[m][:, 2])
d_ice, c_ice, k_ice = iceberg(m)
d = d * (1 - berg) + (d_ice + 0.5 * berg) * berg
icy = smooth(0.42, 0.58, berg + 0.35 * grain[m])
c, k = mix(c, c_ice, icy), k * (1 - icy) + k_ice * icy
colour[m] = mix(colour[m], c, ragged)
crack[m] = crack[m] * (1 - ragged) + k * ragged
moss_most[m] *= 1 - ragged
tip = smooth(0.8, 1.0, np.repeat(np.arange(ROWS) / (ROWS - 1), COLS))
disp *= 1 - 0.9 * tip

# The lip: the ground rolls over the rim and hangs a little over the rock, ragged along its hem.
t = Q / np.maximum(LIPQ, 0.05)
over = np.where(t < 1, np.sqrt(np.clip(1 - (2 * np.clip(t, 0, 1) ** 0.7 - 1) ** 2, 0, 1)), 0.0)
rolled = turf_out * over * (0.65 + 0.5 * noise(P, 0.8, 122)) + (0.045 * noise(P, 0.24, 121) + 0.03 * noise(P, (0.09, 0.09, 0.4), 123)) * smooth(0, 0.2, t)
on_lip = smooth(1.02, 0.98, t)
into = smooth(0.0, 0.35, Q)
disp = np.where(t < 1, 0.62 * tuck.mean() * smooth(0, 0.6, t) + rolled, disp * (0.4 + 0.6 * smooth(1.0, 2.2, t)) * into - 0.05)
# Snow and frost from the ridge lie on the rock beside it, thinner the further off.
frosted = smooth(0.0, 0.22, frost + 0.16 * noise(P, 0.5, 144) - 0.1) * (winner != SNOW)
for part in (turf, moss):
    part[:] = mix(part, np.broadcast_to(TURF["snowy_ridge"][0], part.shape), frosted)
moss_most = np.maximum(moss_most, 0.8 * frosted * (1 - U))
say("shaped")

disp = gaussian_filter(disp.reshape(ROWS, COLS), 0.8, mode=("nearest", "wrap")).reshape(-1)  # no step thinner than the grid can hold
grid = base + push * disp.reshape(ROWS, COLS, 1)
grid[0] = base[0]
grid[0, :, :2] -= way * 0.12  # steeply down behind the ground's edge
grid[0, :, 2] -= 0.22
grid[1, :, :2] = way * (start_r + 0.01)[:, None]
grid[1, :, 2] = height - 0.012
grid[1:, :, 2] = np.minimum(grid[1:, :, 2], height - 0.012 - 0.16 * share[SEA])  # nothing of the lip stands over the ground
# But along the snowy ridge, drifts lie up against the foot of the ice, so no ruled line shows between them.
drift = share[SNOW] * (0.38 + 0.5 * noise(ring, 1.3, 145) + 0.3 * noise(ring, 0.5, 146)).clip(0.2, 1.1)
for s in rim.SPILLS:
    if s["land"] == "snowy_ridge":  # not in the meltwater's way
        off = np.abs((angle - s["at"] + 180) % 360 - 180) * math.pi / 180 * rim.RADIUS
        drift = drift * (0.3 + 0.7 * smooth(s["wide"] * 0.5, s["wide"] + 0.6, off))
grid[..., 2] += drift * smooth(1.0, 0.0, depth)
grid[0, :, :2] -= way * (0.45 * np.minimum(drift * 3, 1))[:, None]
# And it covers the edge of the ground and the foot of the peaks all along.
out = np.linalg.norm(grid[..., :2], axis=2)
least = np.where((share[SNOW] > 0.02) & (grid[..., 2] > height - 0.75), start_r + 0.05, 0)
least[0] = 0
grid[..., :2] *= (np.maximum(out, least) / np.maximum(out, 1e-6))[..., None]
fine_n = normals_of(grid)

# --- The painting, on the shape itself. ----------------------------------------------------------
D = disp.reshape(ROWS, COLS)
wide = lambda a, s: gaussian_filter(a, (s, s * 0.8), mode=("nearest", "wrap"))
hollow = np.clip((wide(D, 9) - D) * 2.2, 0, 1) * 0.55 + np.clip((wide(D, 3) - D) * 7, 0, 1) * 0.45
worn = np.clip((D - wide(D, 2.2)) * 16, 0, 1)
up = gaussian_filter(fine_n[..., 2], 1.0, mode=("nearest", "wrap")).reshape(-1)
c = painted(colour, worn.reshape(-1), up, crack, hollow.reshape(-1), 130, P)
lying = smooth(0.42, 0.62, up + 0.28 * noise(P, 0.35, 131) + 0.1 * noise(P, 0.1, 132)) * moss_most * smooth(6.5, 3.5, Q) * (1 - U)
near_lip = smooth(1.9, 1.0, t + 0.5 * noise(P, 0.3, 133)) * moss_most * 0.7
lying = np.maximum(lying, near_lip)
tuft = 0.86 + 0.2 * noise(P, 0.12, 134) + 0.16 * noise(P, (0.05, 0.05, 0.3), 135)
c = mix(c, moss * tuft[:, None], lying)
hem = 1 - 0.38 * smooth(0.55, 1.0, t) + 0.08 * smooth(0.4, 0.0, t)
c = mix(c, turf * (tuft * hem)[:, None], on_lip)
c = c * (1 - 0.35 * smooth(1.0, 1.08, t) * smooth(2.0, 1.1, t))[:, None]  # the lip's shadow on the rock
picture = np.clip(c, 0, 1).reshape(ROWS, COLS, 3)
say("painted")

# --- The light mesh. -----------------------------------------------------------------------------
points = grid.reshape(-1, 3)
point = np.concatenate([points, TIP[None] + (0, 0, -0.6)])
r, k = np.meshgrid(np.arange(ROWS - 1), np.arange(COLS), indexing="ij")
a, b = r * COLS + k, r * COLS + (k + 1) % COLS
e, f = a + COLS, b + COLS
faces = np.concatenate([np.stack([a, e, f], -1).reshape(-1, 3), np.stack([a, f, b], -1).reshape(-1, 3)])
last = (ROWS - 1) * COLS + np.arange(COLS)
faces = np.concatenate([faces, np.stack([last, np.full(COLS, len(points)), np.roll(last, -1)], 1)])
# The deep rock is only seen from further off, so it may stray up to DEEP times as far: it is lightened
# at a smaller size.
size = 1 / (1 + (DEEP - 1) * smooth(-1.5, -7.0, point[:, 2]))
light = simplify(point * size[:, None], faces, ERROR)
flat = np.linalg.norm(np.cross(point[light[:, 1]] - point[light[:, 0]], point[light[:, 2]] - point[light[:, 0]]), axis=1) < 1e-7
light = light[~flat]
light = light[np.unique(np.sort(light, 1), axis=0, return_index=True)[1]]
say("mesh", len(faces), "->", len(light))
normals = corner_normals(point, light)

np.savez(here.parents[1] / "models/cliffs.npz", grid=grid.astype(np.float32), normal=fine_n.astype(np.float32),
         lip=lip_deep, height=height) if "--keep" in sys.argv else None

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def material(name, picture=None):
    """The material of that name: one of each, or the game would not know a second one by its name."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = n["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1
    if picture:
        tex = n.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(picture))
        link(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        a = n.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        link(a.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def put(name, p, f, mat, uv=None, normals=None, colours=None):
    """A mesh in the scene. uv, normals and colours: one per corner, shaped (faces, 3, ...)."""
    used, back = np.unique(f, return_inverse=True)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(used))
    me.vertices.foreach_set("co", p[used].astype(np.float32).ravel())
    me.loops.add(f.size)
    me.loops.foreach_set("vertex_index", back.ravel().astype(np.int32))
    me.polygons.add(len(f))
    me.polygons.foreach_set("loop_start", np.arange(0, f.size, 3, dtype=np.int32))
    me.materials.append(mat)
    if uv is not None:
        me.uv_layers.new().data.foreach_set("uv", uv.astype(np.float32).ravel())
    if colours is not None:
        full = np.concatenate([linear(colours.reshape(-1, 3)), np.ones((f.size, 1))], 1)
        me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER").data.foreach_set("color", full.astype(np.float32).ravel())
    me.update()
    if normals is not None:
        me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
        me.normals_split_custom_set(normals.reshape(-1, 3))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# Each land's stretch of the surface wears its own picture, with a margin to both sides.
MARGIN = 14  # columns
column = np.where(light < len(points), light % COLS, -1)
row = np.where(light < len(points), light // COLS, ROWS - 1)
mid_col = column.copy()
for q in range(3):  # the point belongs to whichever column its triangle hangs from
    mid_col[:, q] = np.where(column[:, q] < 0, column.max(1), column[:, q])
span = lambda v, to: (v - to + COLS // 2) % COLS - COLS // 2 + to
shapes = {}
LIP_ROWS = int((t.reshape(ROWS, COLS).mean(1) < 1.1).sum())
for i, key in enumerate(OUTER):
    mine = land_at == i
    middle = int(round(np.degrees(np.arctan2(way[mine, 1].mean(), way[mine, 0].mean())) % 360 / 360 * COLS))
    cs = span(np.nonzero(mine)[0], middle)
    lo, hi = cs.min() - MARGIN, cs.max() + 1 + MARGIN
    w, h = PICTURE[(hi - lo) > COLS * 0.12]
    x = lo + (np.arange(w) + 0.5) / w * (hi - lo)
    y = (np.arange(h) + 0.5) / h * (ROWS - 1)
    X, Y = np.meshgrid(x % COLS, y)
    im = np.stack([map_coordinates(np.concatenate([picture, picture[:, :2]], 1)[..., q], [Y, X], order=1) for q in range(3)], -1)
    path = PAINTED / f"cliff_{key}.png"
    Image.fromarray(np.uint8(np.rint(im * 255))).save(path, optimize=True)
    own = land_at[mid_col[:, 0]] == i
    f = light[own]
    u = (span(mid_col[own], middle) - lo) / (hi - lo)
    v = 1 - row[own] / (ROWS - 1)
    uv = np.stack([u, v], -1)
    # The lip rolls over the rim, so it shows from inside the island too; the wall under it does not
    # (game/world/island_sides.gd).
    top = row[own].min(1) < LIP_ROWS
    for part, some in (("lip", top), ("cliff", ~top)):
        put(f"{part}_{key}", point, f[some], material(f"cliff_{key}", path), uv[some], normals[own][some])
    shapes[key] = len(f)
say("triangles", shapes, sum(shapes.values()))

import hanging  # noqa: E402
hanging.dress(dict(grid=grid, normal=fine_n, height=height, lip=lip_deep, land=land_at, start=start_r, rows=ROWS, cols=COLS,
                   wall=WALL_ROWS, outer=OUTER, angle=angle, depth=depth), put, material, say)



# --- What spills over: flat ribbons down the middle of each run. --------------------------------
def spill(s, run):
    """The points down a spill's middle, top first: along its channel, over the lip and down, always
    clear of the rock behind it. Then its half width at each."""
    a = math.radians(s["at"])
    near = np.nonzero(np.abs((angle - s["at"] + 180) % 360 - 180) * math.pi / 180 * rim.RADIUS < s["wide"] * 0.42)[0]
    o = np.array([math.cos(a), math.sin(a)])
    out_ = np.einsum("rck,k->rc", grid[:, near, :2], o)
    high = grid[:, near, 2].mean(1)
    rock_at = lambda z: out_[np.abs(high - z) < 0.22].max() if (np.abs(high - z) < 0.22).any() else 0.0
    line, wide = [], []
    lift = {"water": 0.06, "sand": 0.035, "mist": 0.12}[s["kind"]]
    for x, y, z, w in run:
        line.append((np.array([x, y]), min(z + lift, line[-1][1] - 0.004) if line else z + lift))
        wide.append(w * 0.5)
    r0, z0 = float(line[-1][0] @ o), line[-1][1]
    speed = {"water": 0.9, "sand": 0.55, "mist": 0.5}[s["kind"]]
    gap = {"water": 0.1, "sand": 0.07, "mist": 0.3}[s["kind"]]
    more = {"water": 0.12, "sand": 0.2, "mist": 0.25}[s["kind"]]
    if s["kind"] == "mist":  # it only sinks
        far, way = r0, []
        for i in range(1, 19):
            down = s["fall"] * (i / 18) ** 1.5
            far = max(far + 0.002, r0 + speed * math.sqrt(2 * down / 0.7), rock_at(z0 - down) + gap if down < 9 else 0)
            way.append((far, z0 - down))
    else:
        known = {}
        rock = lambda z: known.setdefault(round(z, 1), rock_at(round(z, 1)) + gap) if 0.25 < z0 - z < 9 else 0.0
        way = falling.fall(r0, z0, speed, rock, bottom=z0 - s["fall"])[1:]
    for far, z in way:
        line.append((o * far, z))
        wide.append(s["wide"] * 0.5 * (1 + more * (z0 - z) / s["fall"]))
    middle = [np.array([*at, z]) for at, z in line]
    # Across the water: square to the way it runs on the ground, and to the cliff once it falls.
    across = []
    for i, m in enumerate(middle):
        way_ = middle[min(i + 1, len(middle) - 1)] - middle[max(i - 1, 0)]
        flat_ = np.hypot(way_[0], way_[1])
        n = np.array([-way_[1], way_[0], 0.0]) / flat_ if i < len(run) and flat_ > 0.12 else np.array([-o[1], o[0], 0.0])
        across.append(n)
    for _ in range(2):
        across = [sum(across[max(i - 1, 0):i + 2]) for i in range(len(across))]
        across = [n / np.linalg.norm(n) for n in across]
    return middle, across, wide


ribbons = {}
for s, run in zip(rim.SPILLS, data["runs"]):
    ribbons.setdefault((s["kind"], s["land"]), []).append(spill(s, run))
for (kind, key), runs in ribbons.items():
    p, f, uv = [], [], []
    for middle, across, wide in runs:
        first = len(p)
        for i, (m, side, w) in enumerate(zip(middle, across, wide)):
            p += [m - side * w, m + side * w]
            if i:
                b = first + 2 * i
                f += [(b - 2, b, b + 1), (b - 2, b + 1, b - 1)]
                v, v0 = i / (len(middle) - 1), (i - 1) / (len(middle) - 1)
                uv += [[(0, v0), (0, v), (1, v)], [(0, v0), (1, v), (1, v0)]]
    put(f"spill_{kind}_{key}", np.array(p), np.array(f), material("fall"), np.array(uv))

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=str(OUT / "island.glb"), export_format="GLB", export_yup=True, export_apply=True,
                          export_animations=False, export_cameras=False, export_lights=False, export_vertex_color="ACTIVE",
                          export_all_vertex_colors=False)
say("wrote island.glb")
