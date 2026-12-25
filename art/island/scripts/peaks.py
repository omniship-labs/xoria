"""The snowy ridge's peaks: one mass of slate and snow from behind the Ice Hall out to the island's rim,
where its slopes run down into the ice cliffs (decision, 24 Dec), built to be seen from all round.

Between them a glacier comes down from its icefield, cracked right across, and breaks off at the rim over
the iceberg the land rides on (island_cliffs.py). Its meltwater feeds the lands to both sides (decision,
24 Dec): off the tallest peak's shoulder to the pool on the cliff falls' crag, and west into the pine wood.

Positions are in the land's own metres (x east, y north, its middle at 0), like snowy_ridge_land.py.
"""
import math

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

from rim import RADIUS, SPILLS, reach
from rock import Cells, corner_normals, mix, noise, painted, rgb, simplify, smooth

# Each peak: where, how high, how wide to the sides and toward the land. Rising toward the cliff falls,
# so the north rim climbs west to east; the low one on the east end sits under the rope bridge that
# leaves the tallest one's shoulder.
PEAKS = [(-5.4, 11.0, 6.8, 2.9, 2.0), (-3.2, 11.9, 8.8, 3.0, 2.3),
         (3.6, 11.9, 11.0, 3.2, 2.2), (5.9, 11.0, 5.0, 2.1, 1.5)]
# The glacier, from its icefield to the rim: y, its middle's x, half its width, and how high it lies.
GLACIER = [(11.4, 0.3, 2.4, 7.0), (12.2, 0.3, 2.6, 7.2), (13.0, 0.3, 2.3, 6.5), (13.8, 0.1, 2.0, 5.5), (14.6, -0.35, 2.1, 4.8),
           (15.4, -0.75, 2.4, 3.5), (16.3, -0.8, 2.8, 2.6), (17.6, -0.7, 3.1, 1.2)]
MELT = next(s["path"] for s in SPILLS if s["land"] == "cliff_falls" and s["at"] > 45)  # east, to the crag's pool
OVER_ICE = next(s["path"] for s in SPILLS if s.get("source") == "ice")
# Where the frozen fall comes down the front (its ribbon in snowy_ridge_land.py): y and height, top first.
FALL_X = 1.3
FALL = [(12.4, 7.1), (11.75, 6.9), (11.4, 5.2), (11.0, 3.5), (10.35, 2.7), (9.95, 1.5), (9.75, 0.5), (9.45, 0.0), (8.0, -0.4)]
BRIDGE = (4.35, 11.15, 6.72)  # the ledge at its snowy end
CENTRE_Y = 12.0  # the land's middle from the board's
EAST, WEST, FRONT = 7.9, -8.6, 8.3
FOOT = -0.5
PICTURE = (1536, 768)
SLATE_PATCH = (1040, 1460, 400, 670)  # where the picture is mostly slate: left, right, top, bottom
SLATE = [(100, 107, 118), (114, 120, 130), (88, 96, 110), (124, 128, 134)]
SNOW, SHADE = rgb(240, 245, 252), rgb(188, 206, 234)
ICE, DEEP_ICE = rgb(190, 197, 198), rgb(66, 112, 138)


# How far the ground reaches past the circle along the back.
REACH_X = np.arange(-9.0, 8.5, 0.1)
REACH = [reach(math.degrees(math.acos(x / RADIUS))) for x in REACH_X]


def height(x, y):
    """The peaks' height before their rock is broken up."""
    p = np.stack([x, y, np.zeros_like(x)], 1)
    # Nearly as far as the ground goes; the drifts on the cliffs' lip (island_cliffs.py) cover its foot.
    out = RADIUS - 0.12 + np.interp(x, REACH_X, REACH)
    rim = np.sqrt(np.maximum(out ** 2 - x ** 2, 1.0)) - CENTRE_Y
    # Toward the crag its face draws back into the rock, so that they meet in a ragged line.
    rim = rim - 1.1 * smooth(5.6, 7.7, x + 0.35 * noise(p, 0.6, 71))
    best = np.full(len(x), -9.0)
    for n, (px, py, high, wide, front) in enumerate(PEAKS):
        dx, dy = x - px, y - py
        back = np.maximum(rim + 0.6 - py, 1.0)  # its foot lies on the rim
        a = np.arctan2(dy, dx)
        round_ = np.stack([np.cos(a) * 2, np.sin(a) * 2, np.full(len(x), n * 7.0)], 1)
        reach = np.where(dy > 0, back, front)
        far = np.sqrt((dx / wide) ** 2 + (dy / reach) ** 2)
        ribs = 1 + (0.2 * noise(round_, 0.8, 40 + n) + 0.1 * noise(round_, 0.35, 50 + n)) * smooth(0.05, 0.4, far) * np.where(dy > 0, smooth(1.0, 0.75, far), 1)
        # Behind, it stands steep to the last, with no bare snow before the edge.
        best = np.maximum(best, high * (1 - (far * ribs) ** np.where(dy > 0, 1.7, 0.88)))
    # Low spurs join them, so that no gap shows the sky at their feet.
    ridge = np.interp(x, [WEST, -7.4, -4, -1, 2, 5, 6.8, EAST], [-0.5, 1.2, 3.4, 4.2, 4.6, 3.6, 1.6, -0.5])
    middle = np.interp(x, [-8, 8], [11.6, 11.8])
    side = np.where(y > middle, (y - middle) / np.maximum(rim + 0.5 - middle, 1), (middle - y) / 1.9)
    best = np.maximum(best, ridge * (1 - np.abs(side) ** np.where(y > middle, 2.4, 1.1)) + 0.5 * noise(p, 0.9, 61) * (np.abs(side) < 1))
    # A ledge for the rope bridge to the crag (cliff_falls_land.py) to be hung from.
    best = np.maximum(best, BRIDGE[2] - 2.6 * np.maximum(np.hypot(x - BRIDGE[0], y - BRIDGE[1]) - 0.55, 0))
    # A shoulder of the tallest peak carries the meltwater over to the crag.
    away, level = along(MELT, x, y)
    return np.maximum(best, level + 0.25 - 2.2 * np.maximum(away - 0.55, 0)), rim


def along(way, x, y):
    """How far each point lies from the meltwater's way, and how high the water is there."""
    path = np.array(way) - (0, CENTRE_Y, 0)
    away, level = np.full(len(x), 1e9), np.zeros(len(x))
    for a, b in zip(path, path[1:]):
        d = b - a
        t = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / (d[0] ** 2 + d[1] ** 2), 0, 1)
        far = np.hypot(x - a[0] - d[0] * t, y - a[1] - d[1] * t)
        near = far < away
        away, level = np.where(near, far, away), np.where(near, a[2] + d[2] * t, level)
    return away, level


def build(seed=91, error=0.06, step=0.055):
    """Points, triangles, a normal and a place in the picture for each corner, and the picture."""
    xs, ys = np.arange(WEST, EAST + step, step), np.arange(FRONT, 17.85, step)
    X, Y = np.meshgrid(xs, ys)
    x, y = X.reshape(-1), Y.reshape(-1)
    z, rim = height(x, y)
    q = np.stack([x, y, z + 40], 1)
    much = smooth(0.0, 1.5, z)
    # Broken along slanting planes, like the slate below, in big faces and small ones.
    q2 = q + 0.25 * np.stack([noise(q, 1.1, seed + a) for a in range(3)], 1)
    big, small = Cells(q2, (1.5, 1.2, 2.2), seed + 4), Cells(q2, (0.55, 0.5, 0.8), seed + 5)
    d = 0.75 * big.tilt() + 0.7 * (big.pick() - 0.5) + 0.4 * small.tilt() + 0.22 * (small.pick() - 0.5)
    d += 0.12 * noise(q, 0.3, seed + 6)
    z = z + d * much
    # The frozen fall lies against the rock.
    ys_, zs_ = np.array(FALL)[::-1].T
    bed = np.interp(y, ys_, zs_) - 0.1
    near = smooth(0.95, 0.45, np.abs(x - FALL_X - (11 - y) * 0.2)) * smooth(12.6, 11.4, y)
    z = z * (1 - near) + bed * near
    # The glacier: cracked across in arcs, for its middle runs ahead of its sides, and broken into
    # blocks where it comes over a step.
    gy_, gx_, gw_, gz_ = np.array(GLACIER).T
    dx, half, top = x - np.interp(y, gy_, gx_), np.interp(y, gy_, gw_), np.interp(y, gy_, gz_)
    steep = smooth(1.1, 1.7, -np.interp(y, (gy_[1:] + gy_[:-1]) / 2, np.diff(gz_) / np.diff(gy_)))
    # Cracks are thin, taper out toward the sides and lie in arcs, never in a grid.
    bow = y + 0.55 * (dx / half) ** 2 + 0.16 * noise(q, 1.1, seed + 20) + 0.05 * noise(q, 0.35, seed + 30)
    turn_ = bow / 0.62 + 0.35 * noise(q * (0.25, 1, 0), 0.9, seed + 21)
    near_ = np.abs(turn_ - np.rint(turn_)) * 0.62
    open_ = smooth(-0.15, 0.35, noise(np.stack([dx, np.rint(turn_) * 3.7, 0 * x], 1), (0.9, 1, 1), seed + 22) + 0.35 * steep + 0.1)
    cleft = (1 - smooth(0.03, 0.11, near_)) * open_ * smooth(0.98, 0.7, np.abs(dx) / half)
    blocks = Cells(np.stack([dx, bow, 0 * x], 1), (0.75, 0.55, 9), seed + 29)
    glacier = top + 0.16 * (1 - (dx / half) ** 2) + 0.12 * noise(q, 1.0, seed + 31) + 0.035 * noise(q, 0.25, seed + 32)
    glacier += steep * (0.3 * (blocks.pick() - 0.5) + 0.2 * blocks.tilt() - 0.25 * (1 - smooth(0.0, 0.1, blocks.edge))) - 0.4 * cleft
    # Its sides lie up against the rock in a slope of snow.
    on_ice = smooth(1.15, -0.25, np.abs(dx) - half + 0.35 * noise(q, 0.9, seed + 23)) * smooth(11.15, 11.8, y)
    z = z * (1 - on_ice) + glacier * on_ice
    # And the meltwater's beds: east, and down over the ice.
    beds = np.zeros(len(x))
    for way in (MELT, OVER_ICE):
        away, level = along(way, x, y)
        bed_ = smooth(0.55, 0.3, away)
        z = z * (1 - bed_) + (level - 0.07) * bed_
        beds = np.maximum(beds, bed_)
    z = np.maximum(z, FOOT)
    # Nothing past the rim: the last of it goes down behind the cliffs' snowy lip.
    edge = rim
    # The glacier ends in a sheer front of ice there; everything else comes down to it.
    ends = np.maximum(smooth(-0.15, 0.4, edge - y), on_ice * smooth(0.0, 0.28, edge - y))
    z = np.where(y > edge, np.minimum(z, FOOT), z * ends)
    # Toward the crag it ends in a rock face down to the ground, closed all the way: the rope bridge and the
    # meltwater cross the cleft between the two, and from up there one looks right down into it. Only the
    # meltwater's bed runs on to where the crag takes it over.
    face_ = np.maximum(smooth(0.0, 0.55, EAST - x - 0.2 * (1 + noise(q, 0.6, seed + 36))), beds)
    z = FOOT + (z - FOOT) * np.where((x > xs[-1] - step / 2) | (x < xs[0] + step / 2) | (y < ys[0] + step / 2), 0, face_)
    # That face is broken into blocks like the rest of the rock, each standing out or drawn in, so that it is
    # no flat wall. Only inward: the rock still ends where it did.
    wall = smooth(EAST - 1.5, EAST - 0.5, x) * (1 - beds) * smooth(FOOT, FOOT + 0.7, z)
    on_wall = np.stack([0 * x, y, z], 1) + 0.3 * np.stack([noise(np.stack([x, y, z], 1), 0.9, seed + 37 + a) for a in range(3)], 1)
    slabs, chips = Cells(on_wall, (9, 1.3, 1.6), seed + 40), Cells(on_wall, (9, 0.5, 0.6), seed + 41)
    x = x - wall * np.clip(0.45 + 0.8 * (slabs.pick() - 0.5) + 0.5 * slabs.tilt() + 0.3 * (chips.pick() - 0.5), 0, 1.1)
    P = np.stack([x, y, z], 1)
    rows, cols = X.shape
    r, c = np.meshgrid(np.arange(rows - 1), np.arange(cols - 1), indexing="ij")
    a = (r * cols + c).reshape(-1)
    faces = np.concatenate([np.stack([a, a + 1, a + cols + 1], 1), np.stack([a, a + cols + 1, a + cols], 1)])
    faces = faces[z[faces].max(1) > FOOT + 0.01]
    kept = simplify(P, faces, error)
    area = np.linalg.norm(np.cross(P[kept[:, 1]] - P[kept[:, 0]], P[kept[:, 2]] - P[kept[:, 0]]), axis=1)
    kept = kept[area > 1e-7]
    normals = corner_normals(P, kept, 34)

    Z = z.reshape(rows, cols)
    gy, gx = np.gradient(Z, step)
    up = (1 / np.sqrt(1 + gx ** 2 + gy ** 2))
    broad = 1 / np.sqrt(1 + gaussian_filter(gx, 2.5) ** 2 + gaussian_filter(gy, 2.5) ** 2)
    hollow = np.clip((gaussian_filter(Z, 7) - Z) * 0.9, 0, 1).reshape(-1)
    worn = np.clip((Z - gaussian_filter(Z, 2.0)) * 5, 0, 1).reshape(-1)
    tone = np.array(SLATE)[(np.clip(0.55 * small.pick(1) + 0.45 * big.pick(1), 0, 0.999) * len(SLATE)).astype(int)] / 255
    crack = (1 - smooth(0, 0.05, big.edge)) * 0.8
    colour = painted(tone, worn, up.reshape(-1), np.maximum(crack, (1 - smooth(0, 0.025, small.edge)) * 0.5), hollow * 0.6, seed, q)
    # Snow lies wherever it is not too steep, thicker toward the tops, and streaks the gullies.
    lies = broad.reshape(-1) + 0.07 * noise(q, 0.45, seed + 7) + 0.12 * noise(q, (0.13, 0.13, 0.9), seed + 8) + 0.022 * np.clip(z, 0, 9)
    lies += 0.35 * (up.reshape(-1) - broad.reshape(-1))
    lies += 0.35 * smooth(0.02, 0.22, hollow) + 0.4 * smooth(1.0, 0.1, z)
    tip = np.max([smooth(0.74, 0.86, z / h + 0.1 * noise(q, 0.4, seed + 9)) * (np.hypot(x - px, y - py) < 1.6) for px, py, h, _, _ in PEAKS], 0)
    snow = np.maximum(smooth(0.56, 0.72, lies), tip)
    white = mix(np.broadcast_to(SNOW, (len(x), 3)), np.broadcast_to(SHADE, (len(x), 3)),
                np.clip(0.75 * hollow + 0.3 * smooth(0.1, 0.6, noise(q, 0.8, seed + 10)), 0, 1))
    colour = mix(colour, white, snow)
    # Bare ice: the glacier under its dusting of snow, blue in its clefts and its broken front, and all
    # along the foot, where the peaks stand on the ice.
    foot = smooth(0.9, 0.4, z + 0.4 * noise(q, 0.8, seed + 24)) * smooth(1.4, 0.7, edge - y)
    wall_ = smooth(0.8, 0.45, up.reshape(-1))
    blue = mix(np.broadcast_to(ICE, (len(x), 3)), np.broadcast_to(DEEP_ICE, (len(x), 3)),
               np.clip(0.9 * cleft + 0.4 * wall_ + 0.12 * noise(q, 0.4, seed + 25), 0, 1))
    dusted = smooth(-0.35, 0.15, noise(q, 0.9, seed + 26) + 0.25 * noise(q, 0.25, seed + 33)) * (1 - cleft) * (1 - 0.75 * wall_)
    on_top = smooth(0.35, 0.65, on_ice + 0.12 * noise(q, 0.3, seed + 34))
    colour = mix(colour, mix(blue, white, dusted * 0.88), np.maximum(on_top, foot))
    # Rubble it has scraped off the peaks: a dirty band along each side, and one down the middle, where the
    # ice from the two peaks meets, all carried along by the ice.
    grit = smooth(-0.25, 0.3, noise(q, 0.12, seed + 28) + 0.6 * noise(q * (1, 0.3, 0), 0.4, seed + 35))
    band = lambda at, w: smooth(w, w * 0.3, np.abs(dx - at * half + 0.12 * noise(q, 0.8, seed + 27)))
    side_ = np.max([band(-0.86, 0.32), band(0.86, 0.32), 0.85 * band(0.16, 0.17)], 0) * on_top * smooth(12.0, 13.4, y)
    colour = mix(colour, tone * 0.8 + 0.06, side_ * grit * 0.95)
    colour = np.clip(colour, 0, 1).reshape(rows, cols, 3)
    w, h = PICTURE
    U, V = np.meshgrid((np.arange(w) + 0.5) / w * (cols - 1), (np.arange(h) + 0.5) / h * (rows - 1))
    picture = np.stack([map_coordinates(colour[..., k], [V, U], order=1) for k in range(3)], -1)
    uv = np.stack([kept % cols / (cols - 1), 1 - kept // cols / (rows - 1)], -1)
    # The face is too steep for a picture laid from above, which would run down it in streaks: it borrows a
    # stretch of the slate and snow instead, laid on from the side.
    c = P[kept]
    flat = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])
    steep = (c[..., 0].min(1) > EAST - 2.0) & (np.abs(flat[:, 2]) < 0.6 * np.linalg.norm(flat, axis=1))
    left, right, top, bottom = SLATE_PATCH
    along_ = (c[..., 1] - FRONT) / (17.85 - FRONT)
    up_ = (c[..., 2] - FOOT) / (BRIDGE[2] + 1.5 - FOOT)
    side = np.stack([(left + (right - left) * along_) / w, 1 - (bottom + (top - bottom) * np.clip(up_, 0, 1)) / h], -1)
    uv[steep] = side[steep]
    return P, kept, normals, uv, picture
