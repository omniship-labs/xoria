"""Where things are in the jungle falls, shared by the land and texture scripts (no Blender needed).

Blender axes, metres from the land's centre: x east, y north, z up. The floating island's cliff
runs about 0.3 m past the board's outer edge, so nothing here stands past y -6.3: the south
border is that cliff.
"""
import math

# The platforms (fields): east, north, height of the top's middle, tilt east-west, tilt north-south,
# turn, in degrees. North-west of the grid, to leave the east strip for the river and the south-east
# corner for the mountain; each stays nearer its own grid spot than any other (docs/import-format.md).
# Down each north-south column the platforms step down toward the south, where the play view looks
# from, so no platform stands in front of a lower one and hides it.
HALF = 1.35
PLATFORMS = [(-4.5, 4.5, 0.9, 3, -2, 3), (-1.1, 4.5, 1.4, -2, 4, -3), (2.3, 4.5, 1.6, 4, 2, 4),
             (-4.5, 1.1, 0.6, -3, -4, -2), (-1.1, 1.1, 1.1, 2, 3, 3), (2.3, 1.1, 1.3, -4, -2, -4),
             (-4.5, -2.3, 0.4, 2, 5, 3), (-1.1, -2.3, 0.9, -5, -2, -3), (2.3, -2.3, 0.8, 3, -4, 2)]
LANES_X, LANES_Y = (-2.8, 0.6), (2.8, -0.6)
SOUTH_LANE = -4.6

# The slim mountain in the south-east corner, the pool at its north foot, and the river branch
# from the village green coming down the east strip into the pool.
MX, MY = 5.0, -4.95
PX, PY, PR = 4.95, -2.45, 0.8
RHALF = 0.32  # half the river's width, as the green's canal


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def river_x(y):
    """Down the east strip from the green's canal (x 5.68 at the north edge), bending into the pool."""
    if y > 0.5:
        return 5.68 - 0.1 * math.sin((6 - y) * 0.6)
    return 5.68 + (PX - 5.68) * smoothstep(0.5, PY + 0.4, y)


# The pool's overflow: round the mountain's west foot to the island's edge, and over it.
SPILL = [(4.35, -2.95), (3.95, -3.6), (3.82, -4.6), (3.78, -5.5), (3.75, -6.05)]
