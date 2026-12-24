"""Soft painted mountains for a land's rim, shared by every land with peaks.

    from rim import mountain_range
    mountain_range(shape.face, PEAKS, land="snowy_ridge", bounds=(-9, 9, 8.5, 14.5), material=PLAIN)

PEAKS is a list of (x, y, height, radius, seed): each a rounded cone with a few ridges
running down it, all joined into one height field with saddles between, so the rim reads
as one range instead of separate faceted cones. Snow lies above a wavy line on all but the
steepest slopes; rock below takes the light from the south-west. Colours come from the
shared palette (palette.py). `face(points, material, colours)` adds one quad with a colour
per corner, as the land scripts' Shape.face does.
"""
import math

import palette


def height(x, y, peaks, squash=0.62):
    """The range's height at (x, y)."""
    top = 0.0
    for px, py, h, rr, seed in peaks:
        dx, dy = x - px, (y - py) / squash
        d = math.hypot(dx, dy) / (rr * 1.25)
        if d >= 1:
            continue
        a = math.atan2(dy, dx)
        ridge = 0.16 * math.cos(3 * a + seed) + 0.1 * math.cos(5 * a + 2 * seed)
        top = max(top, h * (1 - d) ** (1.25 - ridge))
    lumps = 0.35 * math.sin(x * 0.9 + 1.3) * math.cos(y * 1.1) + 0.2 * math.sin(x * 2.3 + y * 1.7)
    return max(0.0, top + lumps * min(1.0, top / 2))


def mountain_range(face, peaks, land, bounds, material, step=0.36, snowline=5.0, steep=0.22,
                   foot="needle_deep", sink=0.05, shape=None):
    """Add the range's quads through face(). bounds: (x0, x1, y0, y1) in metres.
    shape(x, y, h) -> h, if given, reshapes the range (to keep a hall or a fall in view)."""
    x0, x1, y0, y1 = bounds
    nx, ny = int(round((x1 - x0) / step)), int(round((y1 - y0) / step))
    reshape = shape or (lambda x, y, h: h)
    hts = [[max(0.0, reshape(x0 + i * step, y0 + j * step, height(x0 + i * step, y0 + j * step, peaks)))
            for i in range(nx + 1)] for j in range(ny + 1)]
    snow, shade = palette.colour("snow", land), palette.colour("snow_shade", land)
    rock, dark, lit_rock = (palette.colour(k, land) for k in ("rock", "rock_shade", "rock_lit"))
    low = palette.colour(foot, land)

    def tone(i, j):
        x, y, z = x0 + i * step, y0 + j * step, hts[j][i]
        gx = (hts[j][min(i + 1, nx)] - hts[j][max(i - 1, 0)]) / (2 * step)
        gy = (hts[min(j + 1, ny)][i] - hts[max(j - 1, 0)][i]) / (2 * step)
        up = 1 / math.sqrt(1 + gx * gx + gy * gy)  # 1 on the flat, small on cliffs
        line = snowline + 0.6 * math.sin(x * 1.9) + 0.5 * math.sin(y * 2.7 + x)
        lit = max(0.0, min(1.0, 0.5 - 0.35 * gx + 0.25 * gy))  # light from the south-west
        if z > line and up > steep:
            return palette.mix(shade, snow, lit)
        if z < 0.4:
            return low
        return palette.mix(dark, lit_rock if z > 3 else rock, lit)

    for j in range(ny):
        for i in range(nx):
            quad = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            face([(x0 + a * step, y0 + b * step, hts[b][a] - sink) for a, b in quad], material,
                 [tone(a, b) for a, b in quad])
    return max(max(r) for r in hts)
