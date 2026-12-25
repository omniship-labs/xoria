"""Where things lie in the blossom hills' garden: shared by the land and its ground picture.

Plain maths in metres, x east and y north from the land's middle. Decision (24 Dec): the nine
beds lie on one gentle slope, all leaning the same way, so the garden reads as raked ground and
not as cloth hung between raised corners. The stream winds down the wider lane between the left
and middle columns, its water almost level.
"""
import math

XS, YS = (-4.2, 0.1, 4.1), (4.0, 0.0, -4.0)
CENTRES = [(x, y) for y in YS for x in XS]
BED = 1.7            # half a bed
CORNER = 0.42        # how round its corners are
GRASS = {1, 5, 6}    # decision (15 Dec): a few beds of moss and grass among the gravel
LANE_X = 2.1         # the lane between the middle and right columns
LANES_Y = (2.0, -2.0)
STREAM = -2.05       # the stream's lane
SWING, WINDS, TURN = 0.2, 1.05, 0.6
HEAD = 4.35          # where the stream rises, clear of the rust wastes' almond tree at the seam
HALF = 0.36          # half the water's width
PX, PY = -2.6, -8.4  # the koi pond
PRX, PRY = 2.3, 1.35


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def stream_x(y):
    x = STREAM + SWING * math.sin(WINDS * y + TURN)
    south = smoothstep(-5.8, -7.4, y) if y < -5.8 else 0.0
    return x * (1 - south) + PX * south


def water_level(y):
    """Almost level: 11 cm down over the whole garden, then the pond's own level."""
    return -0.06 - 0.009 * (6 - max(y, -7.0))


POND_LEVEL = water_level(PY)
OUTLET = math.radians(234.4)  # the way from the island's middle over the pond: there it runs out over the rim


# An arm of the river comes in from the jungle falls next door and feeds the pond (decision, 24 Dec).
ARM = [(6.0, -5.55), (5.55, -5.95), (4.6, -6.3), (3.3, -6.55), (2.0, -7.15), (0.7, -7.45), (-0.6, -8.0)]
ARM_HALF = 0.27
ARM_FROM = -0.035  # the jungle's water


def arm(x, y):
    """How far (x, y) lies from the arm's middle, and how high its water is there."""
    best, along, whole = (9.0, 0.0), 0.0, sum(math.dist(p, q) for p, q in zip(ARM, ARM[1:]))
    for (x0, y0), (x1, y1) in zip(ARM, ARM[1:]):
        dx, dy = x1 - x0, y1 - y0
        long_ = math.hypot(dx, dy)
        t = min(1.0, max(0.0, ((x - x0) * dx + (y - y0) * dy) / long_ ** 2))
        off = math.hypot(x - x0 - dx * t, y - y0 - dy * t)
        if off < best[0]:
            best = (off, (along + long_ * t) / whole)
        along += long_
    return best[0], ARM_FROM + (POND_LEVEL - ARM_FROM) * best[1]


def outlet(x, y):
    """How far (x, y) lies past the pond's middle toward the rim, and how far beside the way out."""
    dx, dy = x - PX, y - PY
    return dx * math.cos(OUTLET) + dy * math.sin(OUTLET), abs(-dx * math.sin(OUTLET) + dy * math.cos(OUTLET))
