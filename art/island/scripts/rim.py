"""The island's rim, shared by the scripts that build it: where the ground ends all round, how far it
reaches out past the circle, and where something spills over it.

Angles are in degrees from east, turning north (Blender's axes: +X east, +Y north), so the rust wastes
lie round 180 and the jungle falls round 270.
"""
import math, random

RADIUS = 29.0  # the circle the lands are trimmed to (game/world/round_island.gd)
RAYS = 720
MOST_REACH = 0.7  # the ground reaches at most this far past the circle, in bays and noses

# What runs over the rim: its angle, how wide it is, how deep a channel it has worn into the rim, how
# far back from the rim it begins, and how far it falls before the air has it (all in metres). A spring
# comes out of the cliff itself, that far under the rim.
#   water  a stream; sand  off the dunes; mist  off the heath
# Water always comes from somewhere that can be seen (decision, 24 Dec):
#   source="land"  the land's own river or pond, which the channel is cut back to
#   source="crag"  water on top of the crag behind the cliff falls, `top` (in the board's metres,
#                  x east, y north, z up), whence it falls down the crag's back to the channel
#   source="ice"   out of a crack in the glacier and down over it, off its end
#   source="pool"  a pool among stones at the channel's head, `pool` metres in radius
# The snowy ridge's glacier (peaks.py) is where most of it begins: `path` is how its meltwater gets to
# the pool or the top (the board's metres; with no height it runs in a bed worn into the ground).
# A fall down the crag leaves the rim right below where it lands, so its `at` is its top's own angle.
SPILLS = [
    dict(land="rust_wastes", kind="sand", at=181.5, wide=2.4, deep=0.75, back=3.0, fall=13.0),
    dict(land="rust_wastes", kind="sand", at=172.6, wide=0.9, deep=0.5, back=2.0, fall=9.0),
    dict(land="rust_wastes", kind="sand", at=189.2, wide=0.65, deep=0.4, back=1.6, fall=8.0),
    dict(land="cliff_falls", kind="water", at=33.98, wide=1.0, deep=0.3, back=1.2, fall=15.0, source="crag",
         top=(22.55, 15.2, 4.34),
         path=[(15.2, 23.6, 7.38), (16.6, 23.35, 7.1), (17.9, 22.5, 6.75), (19.1, 21.45, 6.3), (20.2, 20.2, 5.8), (21.1, 18.8, 5.3),
               (21.85, 17.3, 4.8), (22.35, 16.1, 4.45)]),
    dict(land="cliff_falls", kind="water", at=58.28, wide=0.9, deep=0.3, back=1.0, fall=11.0, source="crag",
         top=(14.4, 23.3, 7.43),
         path=[(4.7, 24.75, 8.5), (5.5, 24.8, 8.2), (6.5, 24.75, 8.05), (7.6, 24.65, 7.95), (8.8, 24.6, 7.85), (10.2, 24.6, 7.75),
               (11.6, 24.55, 7.67), (12.9, 24.2, 7.58), (13.8, 23.6, 7.49)]),
    dict(land="pine_wood", kind="water", at=141.0, wide=0.7, deep=0.32, back=3.9, fall=10.0, source="pool", pool=0.75,
         path=[(-7.7, 22.3), (-9.2, 21.6), (-10.6, 21.5), (-12.3, 20.7), (-14.0, 20.3), (-15.8, 19.3), (-17.4, 18.9), (-18.7, 18.0),
               (-19.5, 17.1)]),
    dict(land="blossom_hills", kind="water", at=234.4, wide=0.8, deep=0.06, back=2.9, fall=11.0, source="land"),
    dict(land="jungle_falls", kind="water", at=277.5, wide=1.9, deep=0.4, back=11.3, fall=15.0, source="land"),
    dict(land="jungle_falls", kind="water", at=263.0, wide=0.7, deep=0.3, back=11.3, fall=10.0, source="land"),
    dict(land="snowy_ridge", kind="water", at=91.66, wide=0.7, deep=0.0, back=0.0, fall=13.0, source="ice",
         path=[(0.05, 25.9, 5.42), (-0.2, 26.35, 5.1), (-0.3, 26.7, 4.8), (-0.55, 27.1, 4.1), (-0.62, 27.5, 3.55), (-0.8, 28.0, 3.02),
               (-0.74, 28.5, 2.5), (-0.84, 29.0, 1.95), (-0.85, 29.3, 1.6)]),
    dict(land="standing_stones", kind="mist", at=297.0, wide=4.5, deep=0.25, back=1.4, fall=8.0),
    dict(land="standing_stones", kind="mist", at=316.0, wide=6.0, deep=0.3, back=1.4, fall=9.0),
    dict(land="standing_stones", kind="mist", at=335.0, wide=4.0, deep=0.25, back=1.4, fall=8.0),
]

_grad = {}


def _g(i):
    if i not in _grad:
        _grad[i] = random.Random(i * 7919 + 13).uniform(-1, 1)
    return _grad[i]


def _wave(a, count, seed):
    """Smooth noise round the rim, `count` swells to the circle, in -1..1."""
    u = (a % 360.0) / 360.0 * count
    i = math.floor(u)
    f = u - i
    f = f * f * (3 - 2 * f)
    return _g(i % count + seed * 1009) * (1 - f) + _g((i + 1) % count + seed * 1009) * f


def turn(a, b):
    """The angle from b to a, in -180..180."""
    return (a - b + 180.0) % 360.0 - 180.0


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def reach(a, sea=False):
    """How far past the circle the ground runs at this angle. The sea keeps to the circle."""
    out = 0.36 + 0.42 * _wave(a, 46, 1) + 0.16 * _wave(a, 140, 2)
    for s in SPILLS:  # what spills over has worn its lip back
        if s["deep"] > 0:
            off = abs(turn(a, s["at"])) * math.pi / 180 * RADIUS
            out *= smoothstep((off - s["wide"] * 0.35) / 1.2)
    return 0.03 if sea else max(0.03, min(MOST_REACH, out))


def bare(a):
    """How bare the cliff falls' rim is at this angle, 0..1: where the crag stands right on it, so that its rock
    runs on into the cliff below. Between lie pockets of grass, and the channels of what spills over."""
    out = smoothstep((_wave(a, 84, 5) + 0.6 * _wave(a, 230, 6) + 0.48) / 0.2)
    out *= smoothstep((72.0 - a % 360) / 3.0) * smoothstep((a % 360 - 14.0) / 3.0)  # not beside the ice or the sea
    for s in SPILLS:
        if s["land"] == "cliff_falls":
            off = abs(turn(a, s["at"])) * math.pi / 180 * RADIUS
            out *= smoothstep((off - s["wide"] * 0.5 - 0.3) / 0.6)
    return out


BED = 0.32  # half the width of a meltwater stream's bed


def to_path(x, y, path):
    """How far (x, y) lies from a path, seen from above."""
    best = 1e9
    for (x0, y0, *_), (x1, y1, *_) in zip(path, path[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = max(0.0, min(1.0, ((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - x0 - dx * t, y - y0 - dy * t))
    return best


def on_ground(s):
    return "path" in s and len(s["path"][0]) == 2


def channel(a, inland):
    """How far the ground is worn down at this angle, `inland` metres in from the rim."""
    most = 0.0
    r = RADIUS + reach(a) - inland
    x, y = r * math.cos(math.radians(a)), r * math.sin(math.radians(a))
    for s in SPILLS:
        if on_ground(s) and abs(turn(a, s["at"])) < 60:
            most = max(most, 0.24 * (1 - smoothstep((to_path(x, y, s["path"]) - BED * 0.7) / 0.35)))
    for s in SPILLS:
        if s["deep"] <= 0 or inland > s["back"]:
            continue
        off = abs(turn(a, s["at"])) * math.pi / 180 * RADIUS
        across = 1 - smoothstep((off - s["wide"] * 0.3) / (s["wide"] * 0.45 + 0.25))
        along = smoothstep((s["back"] - inland) / min(2.0, s["back"] * 0.75))
        most = max(most, s["deep"] * across * along)
        if "pool" in s:
            far = math.hypot(off, inland - s["back"] + s["pool"] + 0.2)
            most = max(most, 0.34 * (1 - smoothstep((far - s["pool"] * 0.75) / 0.4)))
    return most


def in_channel(a, inland, room):
    """Whether a prop here would stand in the way of something that spills over."""
    r = RADIUS - inland
    x, y = r * math.cos(math.radians(a)), r * math.sin(math.radians(a))
    if any(on_ground(s) and to_path(x, y, s["path"]) < BED + room for s in SPILLS):
        return True
    return any(s["back"] > 0 and inland < s["back"] + room and abs(turn(a, s["at"])) * math.pi / 180 * RADIUS < s["wide"] * 0.5 + room
               for s in SPILLS)
