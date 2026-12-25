"""How water and sand fall: thrown out by the speed they leave a lip with, pulled down, held back by the air,
landing on what juts out below and leaving it again. Seen from the side: `r` metres out, `z` metres up.

The people of the lands stand 1 m tall where a real one stands 1.7, so the pull and the fastest a fall gets
are the real ones at that scale. waterfall.gd uses the same two.
"""
import math

PULL = 5.8  # m/s2
TOP_SPEED = 5.5  # m/s, where the air holds falling water as hard as it is pulled


def fall(r, z, speed, rock, floor=None, bottom=None, pull=PULL, top=TOP_SPEED):
    """The way down from (r, z), leaving outwards at `speed`, as points. `rock(z)`: how far out the rock behind
    stands at a height. It ends on `floor(r)`, or at `bottom` in the open air."""
    dt, held = 0.01, pull / top ** 2
    out, down = speed, 0.0
    way = [(r, z)]
    for _ in range(4000):
        fast = math.hypot(out, down)
        out -= held * fast * out * dt
        down += (pull - held * fast * down) * dt
        r1, z1 = r + out * dt, z - down * dt
        there = rock(z1)
        if there - r1 > 0.07:  # a ledge: it lands, spreads out over it and leaves again with what is left
            way += [(r, z), (there + 0.03, z - 0.02 - 0.03 * (there - r))]
            r, z = way[-1]
            out, down = 0.45 + 0.12 * down, 0.15
            continue
        if r1 < there:  # it brushes the rock, which turns it outwards and slows it a little
            out = min(max(out, (there - r1) / dt), 0.35 + 0.1 * down)
            down *= 0.99
            r1 = there
        r, z = r1, z1
        way.append((r, z))
        if floor and z <= floor(r) or bottom is not None and z <= bottom:
            break
    return thin(way, 0.018)


def thin(way, error):
    """Fewer points along the same line, never more than `error` metres off it, nor too long apart."""
    keep, stack = {0, len(way) - 1}, [(0, len(way) - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        (x0, y0), (x1, y1) = way[a], way[b]
        long_ = math.hypot(x1 - x0, y1 - y0) or 1e-9
        off = [abs((x1 - x0) * (y - y0) - (y1 - y0) * (x - x0)) / long_ for x, y in way[a + 1:b]]
        worst = max(range(len(off)), key=off.__getitem__)
        if off[worst] > error or long_ > 1.6:
            m = a + 1 + worst if off[worst] > error else (a + b) // 2
            keep.add(m)
            stack += [(a, m), (m, b)]
    return [way[i] for i in sorted(keep)]
