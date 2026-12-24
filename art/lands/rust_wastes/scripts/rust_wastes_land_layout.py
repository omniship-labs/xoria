"""Where everything in the rust wastes stands, shared by its build scripts. Plain Python.

Blender's axes: x east, y north, metres from the land's middle.
"""
import math

HALF = 1.7  # half a deck's width
# Each field is the top of a deck: x, y, height, lean east and north in degrees, turn in degrees,
# and its paint. The land steps down from
# the west and north, so no deck hides the one behind it.
DECKS = [
    (-4.02, 4.0, 1.58, -3.0, -4.5, 3.0, "teal"), (0.05, 4.05, 1.08, 2.0, -2.5, -4.0, "iron"), (4.0, 3.95, 0.62, 5.0, -3.0, 5.0, "cream"),
    (-4.0, 0.05, 0.9, 4.0, -3.0, -5.0, "ochre"), (0.0, -0.02, 0.58, -3.0, -4.0, 4.0, "teal"), (4.02, 0.0, 0.18, -4.0, -5.0, -3.0, "iron"),
    (-3.98, -4.0, 0.4, -4.5, -3.0, 4.0, "cream"), (0.0, -4.0, 0.12, 4.0, -4.0, -3.0, "ochre"), (4.0, -3.98, 0.0, 3.0, -3.0, 5.0, "teal"),
]
ROCK = (0, 1, 3, 4, 6)  # these stand on sandstone terraces; the rest are hulls sunk in the low ground
ENGINE = (-8.8, 2.35)  # the Old Engine's middle
PAD = 0.95            # how high the sand is round it
YAW = -14.0           # the way its nose points, degrees from east
BUGGY = (-8.9, -1.7)


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def crested(s):
    """One dune across, s in turns: a long windward slope up to a sharp crest, then a steep slip face."""
    s -= math.floor(s)
    p = s / 0.7 if s < 0.7 else (1 - s) / 0.3
    return p ** 1.35 if p > 0.12 else 0.472 * p


def deck_distance(x, y):
    """How far outside the nearest deck's square a point is (negative under it), and that deck."""
    best = (9.0, 0)
    for i, d in enumerate(DECKS):
        a = math.radians(-d[5])
        dx, dy = x - d[0], y - d[1]
        u, v = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
        best = min(best, (max(abs(u), abs(v)) - HALF, i))
    return best


# The dry riverbed: down from the pine wood, between the terraces, and out toward the south-east.
WASH = [(2.1, 6.2), (1.9, 4.6), (2.15, 3.1), (1.85, 2.0), (2.05, 0.6), (1.9, -0.9), (2.0, -2.0), (3.4, -2.1), (4.8, -1.95), (6.2, -2.1)]


def wash(x, y):
    """How far a point is from the middle of the dry riverbed."""
    best = 99.0
    for (ax, ay), (bx, by) in zip(WASH, WASH[1:]):
        dx, dy = bx - ax, by - ay
        t = min(1.0, max(0.0, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - ax - t * dx, y - ay - t * dy))
    return best


def height(x, y):
    """The sand. Low drifts in the lanes, heaped against the decks' west sides, falling to 0 at the
    borders with the pine wood (north), the village green (east) and the blossom hills (south).
    A dry riverbed cuts through from the north to the south-east. Past x = -6 crested dunes roll out
    to the island's rim, down to 0 again 8 m out."""
    edge = smoothstep(0.0, 1.0, 6 - y) * smoothstep(0.0, 1.0, 6 + y) * smoothstep(0.0, 1.0, 6 - x)
    warp = 0.35 * math.sin(y / 2.3 + 0.6) + 0.12 * math.sin(y * 1.3 + x * 0.4)
    h = -0.2 + 0.2 * crested(x / 2.9 + warp)
    out_of, i = deck_distance(x, y)
    top = DECKS[i][2]
    heap = max(0.0, 1 - max(0.0, out_of) / 0.75) ** 1.5
    lee = 0.5 + 0.5 * math.sin(math.atan2(y - DECKS[i][1], x - DECKS[i][0]) * 2 + i * 1.9)
    h += heap * lee * max(0.0, top - 0.3 - h) * 0.75
    # the ground itself climbs west and north, toward the buttes, and the riverbed cuts through it
    climb = smoothstep(3.5, -5.5, x - 0.35 * y)
    h += 0.62 * climb * (1 - smoothstep(-0.05, -0.4, out_of))
    if out_of < 0.05:
        h = min(h, top - 0.45)
    bed = 1 - smoothstep(0.3, 0.72, wash(x, y))
    h += (-0.42 - h) * bed
    h *= edge
    if x < -5.4:
        out = -5.4 - x
        w = smoothstep(0, 2.6, out) * smoothstep(0.0, 2.4, 6 - abs(y)) * smoothstep(0, 2.6, 8.6 - out)
        big = 1.45 * crested(out / 5.2 + 0.32 * math.sin(y / 2.0) + 0.1) + 0.35 * crested(y / 3.1 + out / 6.0)
        h += w * (0.25 + big)
        # the tinkers keep the sand dug out round the engine: a flat yard, open toward the decks
        yard = smoothstep(2.7, 1.5, math.hypot((x - ENGINE[0]) * 0.8, y - ENGINE[1] + 0.35))
        h += (PAD - h) * yard * smoothstep(-0.2, 0.8, out)
    return h
