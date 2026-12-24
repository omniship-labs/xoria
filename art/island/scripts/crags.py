"""The great slate crag behind the cliff falls: one solid mass of rock, built to be seen from all round.

It runs along the back of the top terrace, where the Bright Fall pours through a notch in it, rounds
the island's north-east corner and comes down along the stream on the east side. Its back steps down in
buttresses to the island's rim, where the cliffs go on, with no bare ground between (decision, 24 Dec).
Positions are in the land's own metres (x east, y north, its middle at 0), like cliff_falls_land.py.
"""
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

import rim
from rock import Cells, corner_normals, fbm, mix, noise, painted, rgb, simplify, smooth

# Down its middle: where, how high, how thick it is at the foot, and how free its top is to break up
# (0 where something lies on it: the high pass's bridge, the river's lip and the two tarns the
# thin falls run from).
LINE = [
    # x, y, high, thick, rough
    (-6.6, 11.15, 2.3, 1.0, 0.5), (-5.6, 11.15, 5.2, 1.5, 0.6), (-4.7, 11.15, 6.9, 1.7, 0.15), (-3.7, 11.15, 7.05, 1.7, 0.1),
    (-2.6, 11.15, 8.3, 1.8, 1), (-0.6, 11.15, 8.9, 1.9, 1), (0.9, 11.15, 8.5, 1.9, 0.8), (1.35, 11.25, 7.3, 1.9, 0.0),
    (2.4, 11.25, 7.3, 1.9, 0.0), (3.45, 11.25, 7.3, 1.9, 0.0), (3.9, 11.1, 8.7, 1.9, 0.8), (5.3, 10.85, 8.4, 1.8, 1),
    (6.9, 10.15, 7.2, 1.7, 1), (8.15, 9.05, 6.2, 1.6, 1), (9.1, 7.6, 5.6, 1.6, 1), (9.8, 5.9, 5.0, 1.6, 1), (10.15, 4.5, 4.4, 1.9, 0.3),
    (10.25, 3.9, 4.3, 2.3, 0), (10.3, 2.5, 4.3, 2.3, 0), (10.35, 1.8, 3.9, 1.7, 0.6), (10.35, 0.6, 3.8, 1.6, 1), (10.4, -0.9, 3.4, 1.8, 0.3),
    (10.4, -1.3, 3.3, 2.2, 0), (10.4, -2.4, 3.3, 2.2, 0), (10.4, -3.4, 2.7, 1.6, 0.8), (10.25, -5.4, 1.9, 1.3, 1), (10.0, -6.9, 0.9, 0.9, 0.6),
]
FOOT = -0.6
CENTRE = (12.0, 12.0)  # the land's middle from the board's
COLOURS = [(104, 113, 126), (118, 126, 136), (94, 103, 118), (130, 136, 142), (112, 119, 128)]
EDGE = 28.75  # how far from the board's middle its back comes down, where a ledge of grass is left
OVER = 0.22  # how far it stands out over the cliff below where the rim is bare
LIMIT = 29.75  # and never further out than this, so that no land hangs off the island
PICTURE = (1536, 1024)
# The pirate cove's headland, the same rock running down to the sea, in that land's own metres. Its fall
# runs from a pool on its flat top (pirate_cove_land.py).
HEADLAND = [
    (7.9, 5.2, 0.9, 1.0, 0.5), (8.5, 4.9, 2.1, 1.9, 0.5), (9.0, 4.55, 2.6, 2.7, 0), (9.4, 4.5, 2.6, 2.9, 0), (9.9, 4.5, 2.65, 2.9, 0),
    (10.5, 4.5, 3.3, 3.0, 0.8), (11.3, 4.55, 3.7, 3.0, 0.8), (12.0, 4.6, 3.5, 2.6, 0.7), (12.6, 4.75, 2.2, 1.6, 0.6),
]
HEADLAND_CENTRE = (12.0, 0.0)
HEADLAND_PICTURE = (1024, 512)
MOSS = rgb(92, 116, 54)
TURF = rgb(96, 124, 56)


def edge_at(x, y):
    """How far from the board's middle its back comes down on the way to (x, y)."""
    a = np.degrees(np.arctan2(y, x)) % 360
    ring = np.arange(0, 361, 0.25)
    most = [EDGE + (rim.RADIUS + rim.reach(k) + OVER - EDGE) * rim.bare(k) for k in ring]
    return np.interp(a, ring, most)


def headland():
    return build(HEADLAND, HEADLAND_CENTRE, HEADLAND_PICTURE, seed=57, to_rim=False)


def build(points=LINE, centre=CENTRE, size=PICTURE, seed=28, error=0.07, step=0.045, to_rim=True):
    """Points, triangles, a normal and a place in the picture for each corner of each triangle, and the
    picture, painted on the full shape so that it keeps what the light one leaves out."""
    line = np.array(points, float)
    # A smooth curve through the points, evenly walked.
    t = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line[:, :2], axis=0), axis=1))])
    s = np.arange(0, t[-1], step)
    at = np.stack([np.interp(s, t, line[:, k]) for k in range(5)], 1)
    soft = np.ones(17) / 17
    for k in (0, 1, 3, 4):
        at[:, k] = np.convolve(np.pad(at[:, k], 8, mode="edge"), soft, "valid")
    along = np.gradient(at[:, :2], axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    out = np.stack([-along[:, 1], along[:, 0]], 1)  # to the left of the walk, away from the land
    high, thick, rough = at[:, 2], at[:, 3], at[:, 4]
    ring = np.stack([at[:, 0], at[:, 1], np.zeros(len(at))], 1)
    # The top breaks up in broad steps.
    steps = Cells(ring, (1.1, 1.1, 9), seed + 1)
    high = high + rough * (0.9 * (steps.pick() - 0.5) + 0.25 * noise(ring, 0.5, seed)) * np.minimum(1, high / 5)
    # Round the outside of a slice: up the front, over the top, down the back.
    up = int((high.max() - FOOT) / 0.045)
    down = up * 2 if to_rim else up
    over = 30
    front, top, back = np.linspace(0, 1, up), np.linspace(0, 1, over + 2)[1:-1], np.linspace(1, 0, down)
    side = np.concatenate([-np.ones(up), -1 + 2 * top, np.ones(down)])
    rise = np.concatenate([front, np.ones(over), back])
    rows = len(side)
    z = FOOT + (high[None] - FOOT) * rise[:, None]
    lean = 1 - 0.32 * np.clip((z - FOOT) / 9.5, 0, 1)  # wider at the foot
    wide = thick[None] * 0.5 * lean
    # The ends close in on themselves.
    end = np.minimum(s, s[-1] - s)
    wide = wide * np.sqrt(np.clip(end / 0.5, 0.0004, 1))[None]
    if to_rim:
        # From the middle out to the rim, less what the crag is thick anyway.
        mid = at[:, :2] + centre
        ahead = (mid * out).sum(1)
        to_edge = lambda edge: np.sqrt(np.maximum(ahead ** 2 - (mid ** 2).sum(1) + edge ** 2, 0)) - ahead
        ends_ = mid + out * to_edge(EDGE)[:, None]
        room = np.maximum(to_edge(edge_at(*ends_.T)) - thick * 0.5, 0)
        # Steep faces with ledges between them, each buttress with ledges of its own.
        butt = Cells(ring, (2.1, 2.1, 9), seed + 21)
        ledges = np.maximum(np.round(high / 1.7), 1)
        t = np.repeat(rise[:, None], len(s), 1) ** (1.1 + 0.9 * butt.pick())[None]
        u = t * ledges + (0.7 * butt.pick(1))[None] * np.sin(np.pi * t)
        stepped = np.clip((np.floor(u) + smooth(0.62, 1.0, u - np.floor(u))) / ledges, 0, 1)
        jut = 1 - 0.22 * butt.pick(2) * np.sin(np.pi * np.clip(t, 0, 1))
        wide = wide + (side == 1)[:, None] * room * (1 - stepped) * jut * np.sqrt(np.clip(end / 0.5, 0.0004, 1))[None]
    p = np.zeros((rows, len(s), 3))
    p[..., :2] = at[None, :, :2] + out[None] * (side[:, None] * wide)[..., None]
    p[..., 2] = z
    way = np.zeros_like(p)
    way[..., :2] = out[None] * np.sign(side)[:, None, None]
    flat_top = (np.arange(rows) >= up) & (np.arange(rows) < up + over)
    way[flat_top] = (0, 0, 1)

    P, W = p.reshape(-1, 3), way.reshape(-1, 3)
    S = np.tile(s, rows)
    q = P + (0, 0, 40)
    # Layers of uneven thickness, each broken off in its own place (the same slate as the cliff below).
    level = q[:, 2] + 0.3 * noise(q, (6, 6, 60), seed + 2) + 0.09 * noise(q, 1.3, seed + 3) + 0.03 * noise(q, 0.4, seed + 19)
    edges = 38 + np.cumsum(np.random.default_rng(seed).choice([0.14, 0.2, 0.28, 0.4, 0.6, 0.85], 60, p=[.1, .2, .25, .2, .15, .1]))
    k = np.clip(np.searchsorted(edges, level), 1, 59)
    seam = np.minimum(level - edges[k - 1], edges[k] - level)
    deep = edges[k] - edges[k - 1]
    flat = np.stack([q[:, 0] + 0.3 * noise(q, 0.9, seed + 4), q[:, 1] + 0.3 * noise(q, 0.9, seed + 5), k * 50.0], 1)
    blocks = Cells(flat, (1.2, 1.2, 50), seed + 6, 1.0)
    blocks.away[:, 2] = 0
    bays = Cells(q + 0.3 * np.stack([noise(q, 1.6, seed + 7 + a) for a in range(3)], 1), (1.9, 1.9, 3.2), seed + 10)
    calm = np.tile(np.clip(0.35 + 0.65 * rough, 0, 1), rows)
    d = 0.42 * np.clip(deep / 0.4, 0.5, 1) * (blocks.pick() - 0.5) + 0.75 * (bays.pick() - 0.5) + 0.3 * bays.tilt()
    d = d * calm + 0.1 * blocks.tilt() - 0.06 * (1 - smooth(0, 0.035, seam)) - 0.12 * (1 - smooth(0, 0.06, blocks.edge))
    on_top = np.repeat(flat_top, len(s))
    d = np.where(on_top, (0.1 * noise(q, 0.6, seed + 12) + 0.05 * noise(q, 0.2, seed + 13)) * calm, d)
    d = d * np.clip(np.tile(end, rows) / 0.6, 0, 1)
    P = P + W * d[:, None]
    # It stands on the island's rim, and hangs over it only a little.
    x, y = P[:, 0] + centre[0], P[:, 1] + centre[1]
    r = np.hypot(x, y)
    edge = edge_at(x, y) if to_rim else EDGE
    keep = np.where(r > edge, edge + (r - edge) * 0.35, r) / r
    if to_rim:  # its foot runs back into the cliff below, so that it ends in the rock's own steps
        keep = keep - 0.45 * smooth(-0.15, FOOT, P[:, 2] + 0.2 * noise(q, 0.5, seed + 22)) * (r * keep > EDGE + 0.05) / r
        far = np.maximum(r * keep - LIMIT + 0.4, 0)
        keep = keep - (far - 0.36 * np.tanh(far / 0.36)) / r
    P[:, 0], P[:, 1] = x * keep - centre[0], y * keep - centre[1]
    if to_rim:  # the glacier's meltwater has worn a bed along the back to the first pool, and on to the next
        for path in [np.array(s_["path"]) - (*centre, 0) for s_ in rim.SPILLS if s_["land"] == "cliff_falls"]:
            near, level = np.full(len(P), 1e9), np.zeros(len(P))
            for a, b in zip(path, path[1:]):
                way_ = b - a
                t = np.clip(((P[:, :2] - a[:2]) @ way_[:2]) / (way_[:2] @ way_[:2]), 0, 1)
                far = np.linalg.norm(P[:, :2] - a[:2] - t[:, None] * way_[:2], axis=1)
                closer = far < near
                near, level = np.where(closer, far, near), np.where(closer, a[2] + way_[2] * t, level)
            over_ = P[:, 2] - level
            bed = smooth(0.75, 0.38, near) * np.where(over_ > 0, smooth(3.0, 2.4, over_), smooth(1.4, 0.8, -over_))
            P[:, 2] = P[:, 2] * (1 - bed) + (level - 0.08) * bed

    cols = len(s)
    r, c = np.meshgrid(np.arange(rows - 1), np.arange(cols - 1), indexing="ij")
    a = (r * cols + c).reshape(-1)
    faces = np.concatenate([np.stack([a, a + cols, a + cols + 1], 1), np.stack([a, a + cols + 1, a + 1], 1)])
    kept = simplify(P, faces, error)
    area = np.linalg.norm(np.cross(P[kept[:, 1]] - P[kept[:, 0]], P[kept[:, 2]] - P[kept[:, 0]]), axis=1)
    kept = kept[area > 1e-7]
    # Its outside must face out.
    mid = P[kept].mean(1)
    n = np.cross(P[kept[:, 1]] - P[kept[:, 0]], P[kept[:, 2]] - P[kept[:, 0]])
    if (n * W[kept[:, 0]]).sum() < 0:
        kept = kept[:, ::-1]
    normals = corner_normals(P, kept)
    D = d.reshape(rows, cols)
    grid = P.reshape(rows, cols, 3)
    fine = np.cross(np.gradient(grid, axis=0), np.gradient(grid, axis=1))
    fine /= np.maximum(np.linalg.norm(fine, axis=2, keepdims=True), 1e-9)
    fine *= np.sign((fine * way).sum())
    face_up = gaussian_filter(fine[..., 2], 1.0).reshape(-1)
    hollow = (np.clip((gaussian_filter(D, 9) - D) * 2.2, 0, 1) * 0.55 + np.clip((gaussian_filter(D, 3) - D) * 7, 0, 1) * 0.45).reshape(-1)
    worn = np.clip((D - gaussian_filter(D, 2.2)) * 14, 0, 1).reshape(-1)
    tone = np.array(COLOURS)[(np.clip(0.6 * blocks.pick(1) + 0.4 * bays.pick(1), 0, 0.999) * len(COLOURS)).astype(int)] / 255
    crack = np.maximum(1 - smooth(0, 0.035, seam), 1 - smooth(0, 0.05, blocks.edge)) * ~on_top
    foot = smooth(1.2, 0.0, P[:, 2]) * (0.15 if to_rim else 0.35)
    colour = painted(tone, worn, face_up, crack * 0.9, np.maximum(foot, hollow), seed, q)
    ledge = smooth(0.4, 0.62, face_up + 0.25 * noise(q, 0.35, seed + 14))
    runs = smooth(0.25, 0.6, noise(q, (0.45, 0.45, 3.0), seed + 15)) * 0.55  # green runs down where the wet comes over
    colour = mix(colour, MOSS * (0.9 + 0.22 * noise(q, 0.13, seed + 16))[:, None], np.maximum(ledge, runs))
    colour = mix(colour, TURF * (0.88 + 0.2 * noise(q, 0.15, seed + 17) + 0.12 * noise(q, 1.2, seed + 18))[:, None], on_top * 1.0)
    if to_rim:  # snow from the ridge next door lies on its ledges, thinner the further off
        snow = smooth(0.0, -4.6, P[:, 0] + 1.6 * noise(q, 1.1, seed + 23)) * np.maximum(ledge, 0.6 * smooth(0.1, 0.5, noise(q, 0.5, seed + 24)))
        colour = mix(colour, np.broadcast_to(rgb(226, 234, 244), colour.shape), snow)
    # The picture: one point of the shape to a spot, all round and along.
    w, h = size
    X, Y = np.meshgrid((np.arange(w) + 0.5) / w * (cols - 1), (np.arange(h) + 0.5) / h * (rows - 1))
    colour = np.clip(colour, 0, 1).reshape(rows, cols, 3)
    picture = np.stack([map_coordinates(colour[..., k], [Y, X], order=1) for k in range(3)], -1)
    uv = np.stack([kept % cols / (cols - 1), 1 - kept // cols / (rows - 1)], -1)
    return P, kept, normals, uv, picture

