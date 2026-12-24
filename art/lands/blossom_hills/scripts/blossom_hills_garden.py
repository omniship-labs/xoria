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
