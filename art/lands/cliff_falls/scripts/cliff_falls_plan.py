"""Where the cliff falls' nine fields lie and what grows on each, shared by the ground picture
(cliff_falls_textures.py) and the model (cliff_falls_land.py), so paint and shape agree.

Metres, Blender axes (north is +Y), the land from -6 to 6. No bpy here.
"""
import math

CENTRES = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
HALF = 1.8  # half a stack's top at the middle of a side, so a mark's 3.4 m clear circle fits
SEGMENTS = 8  # straight pieces along each side of a stack's rim
MARK = 1.5  # the mark's reach from the field's middle

# Decision (22 Dec): every stack carries its own cliff-top meadow, by where it stands.
# turf: the painted ground under it. grass: blades (sRGB). flowers: (colour, how many).
# tall: how high the grass round the edge grows, in metres. slate, cushions, ferns: how many.
FIELDS = [
    # Snowy north-west corner: short, cool turf with the most bare slate.
    dict(turf=(116, 128, 84), grass=[(146, 162, 104), (124, 146, 92), (166, 172, 122)], tall=0.17, slate=9,
         flowers=[((244, 244, 238), 60)], cushions=[((112, 134, 78), 7)], ferns=2),
    # The highest stack: wind-cropped, with cowslips.
    dict(turf=(122, 132, 66), grass=[(156, 172, 84), (134, 156, 74), (178, 180, 100)], tall=0.2, slate=6,
         flowers=[((240, 206, 72), 80)], cushions=[((126, 142, 66), 5)], ferns=2),
    # In the fall's spray: deep green, mossy and ferny.
    dict(turf=(84, 112, 62), grass=[(104, 146, 74), (88, 130, 68), (126, 162, 84)], tall=0.24, slate=6,
         flowers=[((246, 208, 70), 26)], cushions=[((96, 138, 58), 14), ((74, 116, 56), 9)], ferns=9),
    # Out in the wind: olive turf and cushions of pink thrift.
    dict(turf=(124, 126, 74), grass=[(158, 162, 94), (140, 150, 84), (176, 172, 110)], tall=0.18, slate=7,
         flowers=[((232, 142, 172), 90)], cushions=[((116, 132, 74), 13)], ferns=2),
    # The middle: clover and daisies.
    dict(turf=(106, 128, 64), grass=[(134, 162, 80), (116, 146, 72), (154, 174, 92)], tall=0.2, slate=5,
         flowers=[((246, 244, 236), 70), ((184, 142, 206), 40)], cushions=[((102, 136, 66), 6)], ferns=3),
    # East, by the crags' thin falls: damp, with rushes at the rim.
    dict(turf=(92, 114, 62), grass=[(112, 148, 78), (98, 134, 70), (138, 164, 88)], tall=0.36, slate=6,
         flowers=[((236, 230, 240), 26), ((150, 128, 206), 30)], cushions=[((90, 128, 62), 9)], ferns=5),
    # South-west: bracken turning russet.
    dict(turf=(118, 126, 64), grass=[(160, 164, 84), (138, 152, 74), (186, 170, 98)], tall=0.24, slate=5,
         flowers=[((240, 238, 222), 24)], cushions=[((130, 130, 66), 6)], ferns=9),
    # Longest grass, gone gold.
    dict(turf=(124, 134, 68), grass=[(186, 184, 98), (158, 168, 84), (206, 192, 116)], tall=0.36, slate=4,
         flowers=[((214, 74, 58), 34), ((246, 240, 224), 24)], cushions=[((136, 138, 72), 4)], ferns=2),
    # Lowest, nearest the cove: thin sandy turf and sea thrift.
    dict(turf=(136, 138, 86), grass=[(168, 168, 104), (150, 158, 94), (188, 180, 124)], tall=0.2, slate=6,
         flowers=[((236, 150, 178), 60), ((246, 246, 240), 40)], cushions=[((132, 142, 84), 10)], ferns=2),
]


def rim_point(i, s, t):
    """Where the rim of stack i's top runs, for (s, t) on the edge of the square from -1 to 1:
    a square worn round at its corners, nibbled in and out by the weather."""
    x, y = s * HALF, t * HALF
    n = (7.0, 5.5, 8.0, 6.0, 9.0, 5.0, 7.5, 6.5, 5.5)[i]
    k = (abs(s) ** n + abs(t) ** n) ** (-1 / n)
    a = math.atan2(t, s)
    k *= 1.012 + 0.022 * math.sin(3 * a + 1.7 * i) + 0.016 * math.sin(7 * a + 2.9 * i) + 0.012 * math.sin(13 * a + i)
    return x * k, y * k


def rim(i):
    """Stack i's rim as points round its middle, anticlockwise from its south-west corner."""
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    out = []
    for k in range(4):
        (ax, ay), (bx, by) = corners[k], corners[(k + 1) % 4]
        for c in range(SEGMENTS):
            t = c / SEGMENTS
            out.append(rim_point(i, ax + (bx - ax) * t, ay + (by - ay) * t))
    return out


def bridged(i):
    """The sides of stack i a rope bridge lands on, as (east, north) steps."""
    row, col = divmod(i, 3)
    return [step for step, there in (((-1, 0), col > 0), ((1, 0), col < 2), ((0, 1), row > 0), ((0, -1), row < 2)) if there]


def trodden(i, dx, dy):
    """How worn the turf is at (dx, dy) from field i's middle, 0 to 1: the rope-walkers' feet
    fan out from each bridge and fade before the middle."""
    worn = 0.0
    for ex, ey in bridged(i):
        along = dx * ex + dy * ey
        across = dx * -ey + dy * ex
        across = across - 0.1 * math.sin(2.6 * along + i) * (HALF - along)
        if 0.75 < along < HALF + 0.1:
            wide = 0.16 + 0.12 * (HALF - along)
            k = min(1.0, (along - 0.75) / 0.6)
            worn = max(worn, k * math.exp(-(across / wide) ** 2))
    return worn
