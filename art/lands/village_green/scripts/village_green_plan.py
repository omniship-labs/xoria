"""Where the village green's plots, canals and crop rows lie, shared by the ground picture
(village_green_textures.py) and the model (village_green_land.py), so paint and shape agree.

Metres, Blender axes (north is +Y), the land from -6 to 6. Plain maths that works on numbers and
on numpy arrays alike.
"""
import math

try:
    import numpy as np
except ImportError:  # the maths below only needs these few
    np = math

HW = 0.32  # half the width of a canal
CENTRES = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
# The Bell Mill stands on field 2's outer corner, so that field sits a little south-west of its
# grid spot and its mark stays clear of the mill's walls.
MILL_SHIFT = -0.22
FIELDS = [(x + MILL_SHIFT, y + MILL_SHIFT) if i == 2 else (x, y) for i, (x, y) in enumerate(CENTRES)]
# Decision (15 Dec): every plot a different crop.
CROPS = ["wheat", "rows", "pumpkin", "yard", "meadow", "carrots", "berries", "flowers", "barley"]
# Each plot is ploughed its own way: degrees its rows turn from running north to south.
TURN = [math.radians(a) for a in (7, -4, 0, 0, 0, 86, 93, 0, -8)]
PITCH = {"rows": 0.42, "carrots": 0.36, "berries": 0.46, "wheat": 0.24, "barley": 0.24, "pumpkin": 0.8}
HALF = 1.56  # half a plot's tilled part, before its edge wanders


def fade(t):
    """1 inside the land, 0 at its edges, where the canals meet the neighbours' water."""
    return np.minimum(1.0, np.maximum(0.0, (5.8 - abs(t)) / 0.9))


def bend(line, t, upright):
    """How far a canal's middle strays from its grid line at t along it: dug by hand, not ruled."""
    k = 1.7 * line + (2.3 if upright else 0.4)
    stray = 0.045 * np.sin(0.95 * t + k) + 0.025 * np.sin(2.3 * t + 2.1 * k)
    if line == 2.0:  # room for field 2's mark
        stray = stray * 0.4 - 0.07 * np.exp(-((t - 3.8) / 1.3) ** 2)
    return stray * fade(t)


def canal_dist(x, y):
    """Distance to the middle of the nearest canal. The canals: two each way on the grid lines
    (the east-west ones start at a sluice by the west lane), the river along the north edge and
    the south branch along the east edge."""
    d = 99.0
    for line in (-2.0, 2.0):
        d = np.minimum(d, abs(x - line - bend(line, y, True)))
        d = np.minimum(d, abs(y - line - bend(line, x, False)) + np.maximum(0.0, -5.3 - x))
    d = np.minimum(d, abs(y - (6.0 - HW)) + np.maximum(0.0, -2.0 - x))
    return np.minimum(d, abs(x - (6.0 - HW)))


def plot_edge(i, x, y):
    """Below 0 inside plot i's tilled part: a squarish shape with worn corners."""
    cx, cy = FIELDS[i]
    dx, dy = abs(x - cx) - (HALF - 0.45), abs(y - cy) - (HALF - 0.45)
    out = np.sqrt(np.maximum(dx, 0.0) ** 2 + np.maximum(dy, 0.0) ** 2) + np.minimum(np.maximum(dx, dy), 0.0) - 0.45
    return out + 0.05 * np.sin(3.1 * x + 1.3 * i) * np.cos(2.7 * y + i) + 0.02 * np.sin(9 * x + 7 * y + i)


def to_rows(i, x, y):
    """(across, along) the rows of plot i, from its middle. Rows waver a little."""
    cx, cy = FIELDS[i]
    c, s = math.cos(TURN[i]), math.sin(TURN[i])
    dx, dy = x - cx, y - cy
    along = -s * dx + c * dy
    return c * dx + s * dy + 0.03 * np.sin(2.1 * along + i), along


def from_rows(i, u, v):
    cx, cy = FIELDS[i]
    c, s = math.cos(TURN[i]), math.sin(TURN[i])
    u = u - 0.03 * math.sin(2.1 * v + i)
    return cx + c * u - s * v, cy + s * u + c * v
