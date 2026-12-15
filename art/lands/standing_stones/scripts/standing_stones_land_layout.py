"""Where things are in the standing stones, shared by the land and texture scripts (no Blender needed).

Blender axes, metres from the land's centre: x east, y north, z up. The land is the bottom right
of the board: the pirate cove is north, the jungle falls west (its slim mountain stands just past
the west edge, at y -5), and the island's cliff runs along the east and south edges.
"""
import math

# The slabs (fields): east, north, height of the top's middle, tilt east-west, tilt north-south,
# turn, in degrees. A loose 3 by 3 pulled in from the grid spots, so the ring of stones fits round
# it; each stays nearer its own grid spot than any other (docs/import-format.md).
HALF = 1.25          # half a slab's side
CORNER = 0.42        # the radius of a slab's rounded corners
SLABS = [(-3.45, 3.4, 0.42, 2, -1, 4), (0.0, 3.55, 0.34, -1, 2, -3), (3.25, 3.35, 0.38, 2, 1, 2),
         (-3.5, 0.05, 0.36, -2, -2, -3), (-0.05, -0.05, 0.48, 1, 2, 2), (3.2, 0.1, 0.32, -2, 1, -4),
         (-3.4, -3.35, 0.3, 1, 2, 3), (0.05, -3.45, 0.36, -2, -1, -2), (3.15, -3.3, 0.28, 2, -2, 4)]
LANES_X = (-1.75, 1.6)   # the trodden paths between the columns and rows of slabs
LANES_Y = (1.8, -1.7)

# The great ring: stones round the slabs, never on one, kept off the drone's diagonal to the
# village green (the north-west corner). East, north, height, turn in degrees, lean in degrees,
# lean direction in degrees. The two at the south lip lean out over the drop and wake first.
STONES = [(-1.75, 5.45, 2.0, 10, 4, 80), (2.65, 5.5, 1.8, -15, 3, 100), (4.7, 5.25, 1.7, 40, 5, 30),
          (5.0, 1.75, 2.1, 80, 3, 0), (4.8, -1.65, 1.9, 95, 4, -20), (1.6, -5.35, 1.6, 5, 3, -90),
          (-1.75, -5.35, 1.75, -10, 4, -100), (-4.9, -5.45, 1.9, -40, 5, -140), (-5.35, -1.7, 2.0, 85, 3, 180),
          (-5.4, 1.75, 1.85, 100, 4, 170), (-5.4, 3.75, 1.65, 60, 5, 150)]
FALLEN = [(3.4, -5.55, 20.0)]                       # a stone lying in the heather by the tarn: east, north, turn
EDGE_STONES = [(-3.6, -5.8, 1.5, 15, 14, -90), (0.05, -5.9, 1.35, -10, 12, -90)]  # leaning out over the cliff

# The tarn in the south-east corner and the burn from it north up the east strip into the cove.
TX, TY, TR = 4.85, -4.75, 0.75
BHALF = 0.22  # half the burn's width
WATER_Z = 0.12   # above the game's play glow (0.07 m), as the heath
COVE_PATH_X = 0.6   # where the path off the cove's south bridge meets the north edge
# The jungle falls' slim mountain, just past the west edge (jungle_falls_land_layout.py: MX, MY
# there, 12 m to the west here). Its mossy mound reaches into this land; the two meet without a step.
MX, MY = -7.0, -4.95
MBASE = 1.2


def mound(x, y):
    """The same rise round the mountain's foot as the jungle falls has."""
    return 0.5 * (1 - smoothstep(MBASE, MBASE + 1.3, math.hypot(x - MX, y - MY))) * smoothstep(-6.4, -5.6, y)


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def burn_x(y):
    """From the tarn's north shore, north along the east strip, past the stones, to the north edge."""
    x = 5.6 + 0.12 * math.sin(y * 1.1)
    return x + (TX + 0.1 - x) * (1 - smoothstep(TY + 0.4, TY + 1.6, y))


def stone_order(k):
    """When each ring stone wakes at dusk: round the ring from the south lip, 0 to 1."""
    x, y = STONES[k][:2]
    a = (math.atan2(y, x) + math.pi / 2) % (2 * math.pi)
    return a / (2 * math.pi)
