"""Where things are in the jungle falls, shared by the land and texture scripts (no Blender needed).

Blender axes, metres from the land's centre: x east, y north, z up.
"""
import math

# The platforms (fields): east, north, height of the top's middle, tilt east-west, tilt north-south,
# turn, in degrees. Uneven on purpose (decision, 23 Dec): no two neighbours lie level. Down a
# column each may stand at most about 0.6 m over the one north of it, or it hides that one in the
# play view (tests/test_fields_in_view.gd). A little east of the grid, which leaves the
# west side for the mountain.
HALF = 1.38
PLATFORMS = [(-3.05, 2.85, 1.95, 6, -7, 5), (0.5, 3.0, 0.95, -5, 9, -6), (4.0, 2.9, 2.4, -8, 5, 7),
             (-2.95, -0.85, 0.85, -8, 7, -5), (0.4, -0.55, 1.5, 6, -5, 6), (4.05, -0.7, 0.7, 7, 9, -4),
             (-3.05, -4.2, 0.5, 8, 5, 5), (0.5, -4.15, 1.0, -6, 8, -7), (4.0, -4.2, 1.3, -7, -6, 4)]
LANES_X, LANES_Y = (-1.3, 2.25), (1.12, -2.42)

WATER_Z = -0.03  # as the village green's canals, just above the island's top

# The flat-topped mountain on the west side, in the gap between two rows, where the play view sees
# it and it stands beside the village green's view, not in it. Its fall faces that view, and lands
# in a small pool.
MX, MY, MR, MH = -5.62, 1.2, 0.95, 6.0
FALL_TURN = math.radians(-58)  # the side of the mountain the fall runs down
FALL_FOOT = (-4.88, 0.02)

# The kapoks: east, north, height. They stand in the gaps between rows, at the land's sides.
KAPOKS = [(-5.45, -2.6, 6.0), (5.72, -2.42, 5.4)]
# Smaller broad-leaved trees: east, north, height, which of the shapes, turn.
TREES = [(-5.45, 3.3, 3.0, 0, 0.3), (-5.5, -5.3, 2.8, 1, 1.7), (-1.35, 5.6, 2.0, 2, 4.0), (2.2, 5.6, 2.1, 3, 2.2),
         (5.75, 1.1, 3.2, 1, 5.1), (-5.2, 5.4, 3.4, 3, 0.9), (-5.75, -4.1, 2.2, 2, 3.0), (5.75, -5.95, 2.8, 0, 2.6),
         (5.8, -0.6, 2.3, 2, 1.1)]
RIVER_X, RHALF = 5.68, 0.32  # the village green's canal comes in here, at the north edge
# Mossy islets in the water where the lanes cross.
ISLETS = [(-1.3, 1.15, 0.5), (2.2, -2.4, 0.5), (2.3, 1.2, 0.34), (-1.35, -2.45, 0.36)]


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bank(x, y):
    """How far a spot is out of the water: 0 in the river, 1 on the leafy bank round it."""
    w = 0.16 * math.sin(x * 1.9 + 0.7) + 0.1 * math.sin(y * 2.7 + x)
    k = max(smoothstep(4.5, 5.0, -x + w), smoothstep(4.5, 4.95, y + w), smoothstep(5.5, 5.85, x + w * 0.5),
            smoothstep(5.6, 5.9, -y + w * 0.5))
    if y > 0:  # the canal's way in
        k *= smoothstep(RHALF * 0.75, RHALF + 0.3, abs(x - RIVER_X)) if y > 3.2 else 1.0
    k *= smoothstep(0.35, 0.75, math.hypot(x - FALL_FOOT[0], y - FALL_FOOT[1]))
    for ix, iy, r in ISLETS:
        k = max(k, 0.9 * (1 - smoothstep(r * 0.55, r * 1.25, math.hypot(x - ix, y - iy))))
    return k


def height(x, y):
    """The ground: the river bed, and low rolling banks that meet the neighbours at height 0."""
    edge = smoothstep(0, 0.5, 6 - x) * smoothstep(0, 0.5, 6 + x) * smoothstep(0, 0.5, 6 - y)
    roll = (0.24 + 0.07 * math.sin(x * 1.3 + 0.4) * math.cos(y * 1.1)) * edge
    return -0.3 + bank(x, y) * (0.3 + roll)
