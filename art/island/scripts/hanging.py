"""What grows on the island's cliffs and hangs from their lips: grass, ferns, roots, lianas, blossom,
icicles, and the rust wastes' broken pipe. island_cliffs.py calls dress() with the sculpted surface.

Two kinds per land, each one mesh: "green_<land>" bends in the wind (UV.x is how freely a corner
moves, UV.y a number of the plant's own), "solid_<land>" doesn't. Colours are on the corners.
"""
import math

import numpy as np

import rim
from rock import boulder, rgb


class Bag:
    """Triangles gathered into one mesh."""

    def __init__(self):
        self.p, self.f, self.c, self.uv, self.n = [], [], [], [], 0

    def add(self, points, faces, colours, free=0.0, own=0.0):
        """colours: one, or one per point. free: how far each point may sway, one or one per point."""
        points, faces = np.asarray(points, float), np.asarray(faces, int)
        colours = np.broadcast_to(np.asarray(colours, float), points.shape)
        uv = np.stack([np.broadcast_to(free, len(points)), np.full(len(points), own)], 1)
        self.p.append(points)
        self.f.append(faces + self.n)
        self.c.append(colours)
        self.uv.append(uv)
        self.n += len(points)

    def put(self, name, put, mat, angle=60.0):
        from rock import corner_normals
        if not self.p:
            return 0
        p, f = np.concatenate(self.p), np.concatenate(self.f)
        area = np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1)
        f = f[area > 1e-8]
        put(name, p, f, mat, np.concatenate(self.uv)[f], corner_normals(p, f, angle), np.clip(np.concatenate(self.c), 0, 1)[f])
        return len(f)


UP = np.array([0.0, 0.0, 1.0])


def unit(v):
    return v / max(np.linalg.norm(v), 1e-9)


def blade(bag, foot, tip, wide, low, high, sag, rng, free, own, steps=3, side=None):
    """A leaf or blade from foot to tip, `sag` metres below the straight line in its middle, folded along
    its rib. low and high: the colours at its foot and tip."""
    line = tip - foot
    side = unit(np.cross(line, UP + rng.normal(size=3) * 0.2)) if side is None else side
    t = np.linspace(0, 1, steps + 1)
    mid = foot + line * t[:, None] + UP * (sag * 4 * t * (1 - t))[:, None]
    w = wide * np.sin(np.pi * np.clip(t * 0.8 + 0.2, 0, 1)) ** 0.8
    w[-1] = 0
    left, right = mid - side * w[:, None] + UP * (0.25 * w)[:, None], mid + side * w[:, None] + UP * (0.25 * w)[:, None]
    pts, f = np.concatenate([left, mid, right]), []
    n = steps + 1
    for i in range(steps):
        f += [(i, i + 1, n + i), (i + 1, n + i + 1, n + i), (n + i, n + i + 1, 2 * n + i), (n + i + 1, 2 * n + i + 1, 2 * n + i)]
    if wide < 0.02:  # grass is flat: two triangles a step
        pts, f = np.concatenate([left, right]), [q for i in range(steps) for q in ((i, i + 1, n + i), (i + 1, n + i + 1, n + i))]
        c = np.tile(low + (high - low) * t[:, None], (2, 1))
        bag.add(pts, f, c, np.tile(free * t, 2), own)
        return
    c = np.tile(low + (high - low) * t[:, None], (3, 1))
    c[n:2 * n] *= 0.86
    bag.add(pts, f, c, np.tile(free * t, 3), own)


def tuft(bag, at, out, size, low, high, rng, blades=7, droop=0.5):
    own = rng.random()
    for _ in range(blades):
        a = rng.uniform(0, 2 * math.pi)
        lean = np.array([math.cos(a), math.sin(a), 0]) * rng.uniform(0.2, 0.8) + out * droop
        tip = at + size * rng.uniform(0.6, 1.15) * unit(lean + UP * rng.uniform(0.35, 1.1))
        k = rng.uniform(0.85, 1.15)
        blade(bag, at + 0.25 * size * np.array([math.cos(a), math.sin(a), 0]) * rng.random(), tip, 0.0135 + 0.05 * size * 0.1,
              low * k, high * k, 0.18 * size, rng, 0.25 * size, own, 2)


def fern(bag, at, out, size, rng, low=rgb(44, 66, 30), high=rgb(98, 128, 56), fronds=6):
    """Fronds arching out from the rock, each with leaflets to both sides."""
    own = rng.random()
    turn = np.cross(UP, out)
    for k in range(fronds):
        a = math.pi * (0.08 + 0.84 * (k + rng.uniform(0.2, 0.8)) / fronds)
        way = unit(turn * math.cos(a) + out * math.sin(a) + UP * rng.uniform(0.25, 0.8))
        long_ = size * rng.uniform(0.7, 1.1)
        t = np.linspace(0, 1, 9)
        spine = at + way * (long_ * t)[:, None] - UP * (0.75 * long_ * t ** 2.2)[:, None]
        side = unit(np.cross(way, UP))
        tone = rng.uniform(0.85, 1.15)
        for i in range(8):
            w = 0.24 * long_ * (1 - t[i]) ** 0.8 * min(1, 0.45 + 3 * t[i])
            step = spine[i + 1] - spine[i]
            c = (low + (high - low) * t[i]) * tone
            for s in (-1, 1):
                tip = spine[i] + side * s * w + step * 0.9 - UP * 0.18 * w
                bag.add([spine[i], spine[i] + step * 0.85, tip], [(0, 1, 2)], [c * 0.8, c * 0.9, c * 1.1],
                        [0.2 * t[i] * size, 0.2 * t[i + 1] * size, 0.25 * t[i + 1] * size], own)


def pipe(bag, line, radius, colour, sides=5, free=None, own=0.0, bump=0.0, rng=None):
    """A round, bending stem through the points of `line`, with a radius and a colour at each."""
    line = np.asarray(line, float)
    n = len(line)
    radius = np.broadcast_to(radius, n)
    colour = np.broadcast_to(np.asarray(colour, float), (n, 3))
    way = np.gradient(line, axis=0)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
    x = np.cross(way, np.array([0.31, 0.52, 0.17]))
    x /= np.maximum(np.linalg.norm(x, axis=1, keepdims=True), 1e-9)
    y = np.cross(way, x)
    a = np.arange(sides) * 2 * math.pi / sides
    ring = line[:, None] + (x[:, None] * np.cos(a)[None, :, None] + y[:, None] * np.sin(a)[None, :, None]) * radius[:, None, None]
    if bump:
        ring += (ring - line[:, None]) * rng.uniform(-bump, bump, (n, sides, 1))
    f = []
    for i in range(n - 1):
        for k in range(sides):
            a_, b_ = i * sides + k, i * sides + (k + 1) % sides
            f += [(a_, b_, b_ + sides), (a_, b_ + sides, a_ + sides)]
    bag.add(ring.reshape(-1, 3), f, np.repeat(colour, sides, 0), np.repeat(free, sides) if free is not None else 0.0, own)


def dress(rock, put, material, say):
    rng = np.random.default_rng(1197)
    grid, normal, height, lip, land = (rock[k] for k in ("grid", "normal", "height", "lip", "land"))
    ROWS, COLS, WALL, OUTER, angle, depth = (rock[k] for k in ("rows", "cols", "wall", "outer", "angle", "depth"))
    metre = COLS / (2 * math.pi * rim.RADIUS)  # columns to a metre
    out_at = np.stack([np.cos(np.radians(angle)), np.sin(np.radians(angle)), np.zeros(COLS)], 1)
    busy = np.zeros(COLS, bool)  # where something spills over
    for s in rim.SPILLS:
        busy |= np.abs((angle - s["at"] + 180) % 360 - 180) * math.pi / 180 * rim.RADIUS < s["wide"] * 0.6 * (s["kind"] != "mist")

    def row_at(c, down):
        """The row `down` metres under the rim at a column."""
        return int(np.clip(np.searchsorted(depth[:, c], down), 2, ROWS - 4))

    def spots(i, every):
        """Columns of a land about `every` metres apart, clear of the spills."""
        cs = np.nonzero(land == i)[0]
        cs = np.sort(cs[(cs[0] + 0) * 0:]) if len(cs) else cs
        count = int(len(cs) / metre / every)
        return [c for c in rng.choice(cs, count, replace=False) if not busy[c]]

    def ledges(i, count, top=1.0, low=6.0):
        """Places on a land's wall flat enough to grow on."""
        cs = np.nonzero(land == i)[0]
        up = normal[..., 2]
        got = []
        for _ in range(count * 40):
            c, r = rng.choice(cs), 0
            r = rng.integers(row_at(c, top), row_at(c, low))
            if up[r, c] > 0.55 and depth[r, c] > lip[c] * 1.3 and not busy[c]:
                got.append((grid[r, c], out_at[c]))
                if len(got) == count:
                    break
        return got

    def drape(c, long_, off=0.05, sway_out=0.0, wander=0.25, steps=10):
        """A line hanging from the lip down over the rock: it rests on whatever juts out most."""
        r0 = row_at(c, 0.06)
        start = grid[r0, c] + normal[r0, c] * 0.02
        line, cc = [start], float(c)
        for k in range(1, steps + 1):
            cc += rng.normal() * wander * metre * long_ / steps
            down = 0.06 + long_ * k / steps
            r = row_at(int(cc) % COLS, down)
            here = grid[r, int(cc) % COLS]
            o = out_at[int(cc) % COLS]
            # Never further in than the lip lets it hang, and always clear of the rock.
            reach = max((here @ o) + off, (line[-1] @ o) - long_ / steps * 0.7)
            p = here + o * (reach - here @ o)
            p[2] = start[2] - long_ * k / steps
            line.append(p)
        return np.array(line)

    def fringe(i, every, size, low, high, droop=0.6, blades=7):
        bag = green[i]
        for c in spots(i, every):
            r = row_at(c, rng.uniform(0.0, 0.14))
            tuft(bag, grid[r, c] - out_at[c] * 0.02 - UP * 0.02, out_at[c], size * rng.uniform(0.6, 1.3), low, high, rng, blades, droop)

    green = {i: Bag() for i in range(8)}
    solid = {i: Bag() for i in range(8)}
    I = {k: i for i, k in enumerate(OUTER)}

    # --- Pine wood: roots out of the dark earth, ferns, rough grass.
    i = I["pine_wood"]
    fringe(i, 0.2, 0.2, rgb(46, 62, 32), rgb(98, 116, 60))
    for c in spots(i, 0.75):
        long_ = rng.uniform(0.8, 3.0) * (1.4 if rng.random() < 0.15 else 1)
        fat = rng.uniform(0.022, 0.07)
        line = drape(c, long_, fat + 0.02, wander=0.5, steps=9)
        line[0] -= out_at[c] * 0.25
        line[0, 2] -= 0.25
        t = np.linspace(0, 1, len(line))
        bark = rgb(136, 104, 78) * rng.uniform(0.75, 1.15)
        pipe(solid[i], line, fat * (1 - t) ** 0.7 + 0.004, bark * (0.85 + 0.3 * t[:, None]), 5, bump=0.15, rng=rng)
        for _ in range(rng.integers(1, 4)):  # side roots
            k = rng.integers(2, len(line) - 1)
            way = unit(np.cross(UP, out_at[c]) * rng.choice([-1, 1]) + out_at[c] * rng.uniform(0, 0.5) - UP * rng.uniform(0.4, 1.4))
            far = rng.uniform(0.3, 0.9)
            u = np.linspace(0, 1, 5)
            twig = line[k] + way * (far * u)[:, None] - UP * (0.25 * far * u ** 2)[:, None] + rng.normal(size=(5, 3)) * 0.02 * u[:, None]
            pipe(solid[i], twig, fat * 0.5 * (1 - u) + 0.003, bark, 4)
    for at, o in ledges(i, 26):
        fern(green[i], at, o, rng.uniform(0.3, 0.55), rng)
    for c in spots(i, 2.2):
        r = row_at(c, rng.uniform(0.25, 0.8))
        fern(green[i], grid[r, c], out_at[c], rng.uniform(0.35, 0.65), rng)

    # --- Snowy ridge: icicles off the cornice and the brows below it.
    i = I["snowy_ridge"]
    for c in spots(i, 0.085):
        r = row_at(c, lip[c] * rng.uniform(0.86, 0.99) if rng.random() < 0.75 else rng.uniform(1.4, 4.5))
        if normal[r, c, 2] > 0.35:
            continue
        long_ = rng.uniform(0.12, 0.45) * (2.6 if rng.random() < 0.16 else 1)
        fat = 0.02 + 0.055 * long_
        u = np.array([-0.12, 0.0, 0.3, 0.62, 0.86, 1.0])
        w = np.array([1.3, 1.0, 0.72, 0.42, 0.2, 0.03]) * fat
        line = grid[r, c] - UP * (long_ * u)[:, None] - out_at[c] * 0.03
        c0 = np.array([rgb(190, 208, 222), rgb(166, 200, 220), rgb(146, 190, 216), rgb(150, 196, 220), rgb(176, 212, 230), rgb(206, 230, 240)])
        pipe(solid[i], line, w, c0, 6, bump=0.12, rng=rng)

    # --- Cliff falls: grass on every ledge, ferns in the damp.
    i = I["cliff_falls"]
    low, high = rgb(52, 72, 36), rgb(110, 134, 66)
    fringe(i, 0.2, 0.2, low, high)
    for at, o in ledges(i, 150, 0.5, 6.5):
        tuft(green[i], at, o, rng.uniform(0.1, 0.24), low, high, rng, 6, 0.4)
    for at, o in ledges(i, 34, 0.6, 5.5):
        fern(green[i], at, o, rng.uniform(0.25, 0.5), rng)

    # --- Rust wastes: dry grass, and an old pipe the sand has filled and burst.
    i = I["rust_wastes"]
    fringe(i, 0.8, 0.22, rgb(128, 92, 52), rgb(196, 160, 96), 0.4, 6)
    for at, o in ledges(i, 14, 0.8, 5.0):
        tuft(green[i], at, o, rng.uniform(0.12, 0.22), rgb(128, 92, 52), rgb(190, 152, 92), rng, 6, 0.4)
    _old_pipe(solid[i], 177.0, 2.1, grid, angle, row_at, out_at, rng)
    _old_pipe(solid[i], 186.0, 3.3, grid, angle, row_at, out_at, rng, 0.17)

    # --- Pirate cove: weed on the wet rock to both sides of the falls.
    i = I["pirate_cove"]
    for c in spots(i, 0.3):
        line = drape(c, rng.uniform(0.3, 1.1), 0.03, steps=4)
        weed = rgb(58, 82, 52) * rng.uniform(0.7, 1.25)
        for _ in range(3):
            far = rng.normal(size=3) * 0.07 * (1, 1, 0)
            blade(green[i], line[0] + far * 0.4, line[-1] + far + out_at[c] * 0.05, 0.03, weed * 0.8, weed * 1.2, 0.03, rng, 0.06, rng.random(), 3)

    # --- Blossom hills: soft grass and strands of leaves and pink flowers trailing down.
    i = I["blossom_hills"]
    fringe(i, 0.2, 0.2, rgb(58, 82, 34), rgb(126, 150, 68))
    pinks = [rgb(232, 158, 184), rgb(240, 188, 206), rgb(214, 128, 164), rgb(244, 214, 222)]
    for c in spots(i, 0.7):
        long_ = rng.uniform(0.6, 2.2) * (1.5 if rng.random() < 0.2 else 1)
        line = drape(c, long_, 0.06, wander=0.18, steps=max(5, int(long_ * 5)))
        t = np.linspace(0, 1, len(line))
        own = rng.random()
        pipe(green[i], line, 0.012 * (1 - 0.7 * t), rgb(84, 92, 46), 3, 0.09 * t * min(long_, 2), own)
        for k in range(1, len(line) - 1):
            for _ in range(4):
                u = rng.random()
                at = line[k] * (1 - u) + line[k + 1] * u
                way = unit(np.cross(UP, out_at[c]) * rng.uniform(-1, 1) + out_at[c] * rng.uniform(0.3, 1) - UP * rng.uniform(0.2, 0.9))
                g = rgb(92, 122, 50) * rng.uniform(0.75, 1.2)
                blade(green[i], at, at + way * rng.uniform(0.07, 0.13), 0.026, g * 0.8, g * 1.15, -0.01, rng, 0.09 * t[k] * min(long_, 2), own, 2)
            if rng.random() < 0.85:
                for _ in range(rng.integers(1, 4)):
                    at = line[k] + out_at[c] * rng.uniform(0.03, 0.08) + rng.normal(size=3) * 0.05
                    _flower(green[i], at, unit(out_at[c] + rng.normal(size=3) * 0.45), rng.uniform(0.045, 0.075),
                            pinks[rng.integers(4)], rng, 0.09 * t[k] * min(long_, 2), own)
    for at, o in ledges(i, 30, 0.6, 4.5):
        fern(green[i], at, o, rng.uniform(0.2, 0.4), rng, rgb(54, 80, 34), rgb(112, 146, 64))

    # --- Jungle falls: lianas, broad leaves, ferns everywhere.
    i = I["jungle_falls"]
    low, high = rgb(44, 74, 26), rgb(108, 146, 54)
    fringe(i, 0.22, 0.26, low, high)
    for c in spots(i, 0.42):
        long_ = rng.uniform(1.0, 4.2)
        line = drape(c, long_, 0.09, wander=0.3, steps=max(6, int(long_ * 3.5)))
        t = np.linspace(0, 1, len(line))
        own = rng.random()
        pipe(green[i], line, 0.026 * (1 - 0.6 * t), rgb(96, 88, 50), 4, 0.12 * t * min(long_, 2), own)
        for k in range(1, len(line)):
            for _ in range(3):
                way = unit(np.cross(UP, out_at[c]) * rng.uniform(-1, 1) + out_at[c] * rng.uniform(0.3, 1.0) - UP * rng.uniform(0.3, 1.0))
                g = (low + (high - low) * rng.random()) * rng.uniform(0.85, 1.15)
                blade(green[i], line[k], line[k] + way * rng.uniform(0.13, 0.26), 0.055, g * 0.8, g * 1.15, 0.02, rng, 0.12 * t[k] * min(long_, 2), own, 2)
    for c in spots(i, 0.8):  # big leaves leaning out over the drop
        r = row_at(c, rng.uniform(0.02, 0.4))
        own = rng.random()
        for k in range(6):
            a = math.pi * (k + rng.random()) / 6
            way = unit(np.cross(UP, out_at[c]) * math.cos(a) + out_at[c] * math.sin(a) * 1.2 + UP * rng.uniform(0.0, 0.7))
            g = (low + (high - low) * rng.random()) * rng.uniform(0.9, 1.15)
            blade(green[i], grid[r, c], grid[r, c] + way * rng.uniform(0.35, 0.7) - UP * 0.12, 0.1, g * 0.75, g * 1.1, 0.12, rng, 0.08, own, 4)
    for at, o in ledges(i, 34, 0.7, 6.0):
        fern(green[i], at, o, rng.uniform(0.35, 0.7), rng, low, high)

    # --- Standing stones: heath grass on the lip and on the turfed drums.
    i = I["standing_stones"]
    low, high = rgb(66, 76, 42), rgb(134, 138, 80)
    fringe(i, 0.2, 0.22, low, high)
    for at, o in ledges(i, 90, 0.6, 6.5):
        tuft(green[i], at, o, rng.uniform(0.12, 0.26), low, high, rng, 7, 0.35)

    greens, solids = material("cliff_green"), material("cliff_solid")
    say("hung", {k: (green[n].put(f"green_{k}", put, greens), solid[n].put(f"solid_{k}", put, solids)) for n, k in enumerate(OUTER)})


def _flower(bag, at, face, size, colour, rng, free, own):
    x = unit(np.cross(face, UP + rng.normal(size=3) * 0.3))
    y = np.cross(face, x)
    pts, f = [at + face * size * 0.12], []
    colours = [colour * rgb(228, 190, 150)]
    for k in range(5):
        for off, far in ((-0.44, 0.95), (0.44, 0.95)):  # one triangle a petal: they are a few centimetres wide
            a = (k + off) * 2 * math.pi / 5
            pts.append(at + (x * math.cos(a) + y * math.sin(a)) * size * far + face * size * 0.35 * far)
            colours.append(colour)
        f.append((0, 1 + 2 * k, 2 + 2 * k))
    bag.add(pts, f, colours, free, own)


def _old_pipe(bag, at, down, grid, angle, row_at, out_at, rng, fat=0.26):
    """The end of an old riveted pipe standing out of the cliff, hollow, its mouth torn."""
    c = int(at / 360 * len(angle))
    r = row_at(c, down)
    o = out_at[c]
    way = unit(o + np.cross(UP, o) * rng.uniform(-0.3, 0.3) - UP * 0.28)
    n, sides = 7, 14
    start, long_ = grid[r, c] - way * 1.1, 1.1 + rng.uniform(0.7, 1.0)
    u = np.linspace(0, 1, n)
    line = start + way * (long_ * u)[:, None]
    x = unit(np.cross(way, UP))
    y = np.cross(way, x)
    a = np.arange(sides) * 2 * math.pi / sides
    circle = x[None] * np.cos(a)[:, None] + y[None] * np.sin(a)[:, None]
    torn = rng.uniform(-0.12, 0.1, sides)
    rust = [rgb(172, 98, 62), rgb(146, 84, 58), rgb(190, 116, 66), rgb(128, 90, 74)]
    for inside in (0, 1):
        rad = fat * (0.9 if inside else 1.0)
        pts = line[:, None] + circle[None] * rad
        pts[-1] += way * torn[:, None]
        f = []
        for i in range(n - 1):
            for k in range(sides):
                p, q = i * sides + k, i * sides + (k + 1) % sides
                tri = [(p, q, q + sides), (p, q + sides, p + sides)]
                f += [t[::-1] for t in tri] if inside else tri
        tone = np.array([rust[rng.integers(4)] for _ in range(n * sides)]) * (0.45 if inside else 0.9)
        if inside:  # sand lies in it
            pts = np.where((np.sin(a)[None, :, None] > 0.2), pts - y * fat * 0.35, pts)
            tone[np.tile(np.sin(a) > 0.2, n)] = rgb(196, 118, 72)
        bag.add(pts.reshape(-1, 3), f, tone)
    edge = [line[-1] + circle[k] * fat * s + way * torn[k] for s in (1.0, 0.9) for k in range(sides)]
    bag.add(edge, [t for k in range(sides) for t in ((k, (k + 1) % sides, sides + (k + 1) % sides), (k, sides + (k + 1) % sides, sides + k))], rust[1])
    for ring in (0.62, 0.86):  # bands with rivets
        mid = start + way * long_ * ring
        pts = np.concatenate([mid + way * s + circle * fat * w for s, w in ((-0.045, 1.0), (-0.04, 1.1), (0.04, 1.1), (0.045, 1.0))])
        bag.add(pts, [t for j in range(3) for k in range(sides) for p, q in (((j * sides + k), (j * sides + (k + 1) % sides)),)
                      for t in ((p, q, q + sides), (p, q + sides, p + sides))], rust[1] * 0.9)
        for k in range(0, sides, 2):
            v, f = boulder((0.02, 0.02, 0.02), k + 1, rust[2], detail=1, blocks=0, error=0.001)[:2]
            bag.add(v + mid + circle[k] * fat * 1.09 - UP * 0.015, f, rust[2])
