"""Paint the rust wastes' two pictures for the land (the marks' come from rust_wastes_textures.py).

    python3 -I art/lands/rust_wastes/scripts/rust_wastes_paint.py   (needs Pillow and numpy)

metal.png: four squares of worn, painted plate (teal, cream, ochre, red), each a deck's top with
its rivets, chips and rust, one of bare iron, and one of plain rust with a white patch in a corner. dune.png: rippled red sand that tiles.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
rng = np.random.default_rng(85)


def noise(n, cells, octaves=4, tile=True):
    """Soft tiling noise, 0 to 1."""
    out, amp, total = np.zeros((n, n)), 1.0, 0.0
    for k in range(octaves):
        c = cells * 2 ** k
        g = rng.random((c, c))
        g = np.pad(g, 2, mode="wrap")
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((round(n * (c + 4) / c),) * 2, Image.BICUBIC)
        o = round(2 * n / c)
        out += amp * np.asarray(im, float)[o:o + n, o:o + n] / 255
        total += amp
        amp *= 0.5
    out /= total
    return (out - out.min()) / (out.max() - out.min())


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return (t * t * (3 - 2 * t))[..., None]


def over(base, colour, mask):
    return base * (1 - mask) + np.asarray(colour, float) * mask


def rusty(n):
    a, b = noise(n, 5), noise(n, 14, 3)
    img = over(np.full((n, n, 3), (128.0, 68, 44)), (166, 84, 46), step(0.35, 0.8, a))
    img = over(img, (94, 54, 42), step(0.55, 0.75, b))
    return over(img, (198, 114, 60), step(0.68, 0.82, noise(n, 9, 3)) * 0.7)


def plate(n, paint, deep, light, seed):
    """One deck's top: painted plate, worn to rust at the edges and seams, bare metal round the chips."""
    y, x = np.mgrid[0:n, 0:n] / n
    edge = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y))
    big, small = noise(n, 4, 5), noise(n, 12, 4)
    img = over(np.full((n, n, 3), paint, float), deep, step(0.45, 0.85, big) * 0.55)
    img = over(img, light, step(0.55, 0.9, noise(n, 3, 5)) * 0.5)
    brush = np.asarray(Image.fromarray((rng.random((n, n // 40 + 1)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), float) / 255
    img *= (0.95 + 0.1 * brush)[..., None]
    seams = np.full((n, n), 1.0)  # the plate is welded from uneven sheets
    cut = [(0, 0.36 + 0.06 * (seed % 3)), (1, 0.6 - 0.05 * (seed % 2))]
    seams = np.minimum(seams, np.abs(y - cut[0][1]))
    seams = np.minimum(seams, np.where(y > cut[0][1], np.abs(x - cut[1][1]), 1.0))
    wear = small * 0.75 + big * 0.35 - np.clip(edge, 0, 0.16) * 2.6 + 0.16 * np.exp(-(seams / 0.02) ** 2)
    img = over(img, light, step(0.55, 0.58, wear))       # a pale lip where the paint has chipped
    img = over(img, rusty(n), step(0.59, 0.62, wear))
    img = over(img, (62, 40, 36), step(0.0065, 0.0035, seams) * 0.85)
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    spots = [(t, e) for t in np.linspace(0.06, 0.94, 9) for e in (0.055, 0.945)]
    spots += [(b, a) for a, b in spots]
    spots += [(t, cut[0][1] - 0.028) for t in np.linspace(0.13, 0.87, 9)]
    for u, v in spots:
        r = n * 0.0125
        u, v = u * n, v * n
        d.ellipse((u - r * 1.25, v - r * 0.9, u + r * 1.35, v + r * 1.6), fill=(66, 42, 36))
        d.ellipse((u - r, v - r, u + r, v + r), fill=tuple(int(c * 0.86) for c in deep))
        d.ellipse((u - r * 0.7, v - r * 0.8, u + r * 0.3, v + r * 0.1), fill=tuple(int(c) for c in light))
    return im.filter(ImageFilter.GaussianBlur(0.6))


N = 512
sheet = Image.new("RGB", (1024, 1536))
for k, (paint, deep, light) in enumerate((
        ((104, 168, 156), (66, 124, 122), (170, 210, 194)), ((226, 204, 158), (194, 162, 116), (246, 232, 198)),
        ((214, 160, 80), (178, 118, 58), (238, 200, 130)), ((176, 78, 60), (130, 56, 50), (212, 124, 96)))):
    sheet.paste(plate(N, paint, deep, light, k), (k % 2 * N, k // 2 * N))
sheet.paste(plate(N, (152, 128, 114), (112, 86, 76), (196, 174, 154), 5), (0, 1024))
sheet.paste(Image.fromarray(np.clip(rusty(N), 0, 255).astype(np.uint8)), (N, 1024))
sheet.paste((255, 255, 255), (880, 1040, 1008, 1168))  # a white patch: plain coloured parts show it, so all share one picture
sheet.save(OUT / "metal.png")

# The sand: soft wavy ripples lit from the west, tiling.
n = 512
y, x = np.mgrid[0:n, 0:n] / n
swell, grain = noise(n, 3, 4), noise(n, 40, 2)
phase = x * 13 + 1.5 * (swell - 0.5) + 0.45 * np.sin(2 * np.pi * (y * 2 + 0.2)) + 0.2 * np.sin(2 * np.pi * (y * 5 + x))
s = phase - np.floor(phase)
lit = np.where(s < 0.68, s / 0.68, (1 - s) / 0.32)
strong = 0.35 + 0.65 * noise(n, 4, 3)
img = over(np.full((n, n, 3), (218.0, 122, 80)), (236, 154, 106), (lit * strong)[..., None] * 0.75)
img = over(img, (180, 88, 64), (np.where(s > 0.72, 1.0, 0.0) * strong)[..., None] * 0.55)
img = over(img, (244, 178, 128), step(0.6, 0.95, swell) * 0.35)
img *= (0.97 + 0.06 * grain)[..., None]
Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)).save(OUT / "dune.png")
print("wrote metal.png and dune.png")
