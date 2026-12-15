"""Make the standing stones textures.

    python3 -I art/lands/standing_stones/scripts/standing_stones_textures.py   (needs Pillow and numpy)

Cut from the piece pictures (Z-Image-Turbo, saved in paintings/pieces/): limestone.png (the slabs'
tops, with a few big cracks drawn on), stone.png (the standing stones), heather.png and gorse.png
(cut out of their white ground and stood upright, base at the bottom, for the bush cards).
runes.png is drawn here: pale carved signs on a clear ground, two strips one above the other.
ground.png is painted here: the 12 m land seen from above, heath, trodden peat paths, the burn's
bed and the tarn's, and the cove's sand blowing in along the north edge.
"""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "textures"
SRC = HERE.parent / "paintings/pieces"
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(89)
sys.path.insert(0, str(HERE))
from standing_stones_land_layout import (BHALF, COVE_PATH_X, LANES_X, LANES_Y, TR, TX, TY,  # noqa: E402
                                         burn_x)


def pic(name):
    found = SRC / f"{name}.png"
    return Image.open(found if found.exists() else SRC / f"{name}.jpg").convert("RGB")


def tile(im, size, blend=96):
    """Make a picture tile by cross-fading its edges with its own half-shifted copy."""
    im = im.resize((size, size), Image.LANCZOS)
    a = np.asarray(im).astype(float)
    b = np.roll(np.roll(a, size // 2, 0), size // 2, 1)
    r = np.minimum(np.arange(size), np.arange(size)[::-1])
    w = np.clip(r / blend, 0, 1)
    m = np.minimum(w[:, None], w[None, :])[..., None]
    return Image.fromarray((a * m + b * (1 - m)).astype(np.uint8))


def cutout(name, w=256, h=512):
    """A sprig on white: the white made clear, the sprig turned to stand upright, cropped and sized."""
    im = pic(name)
    a = np.asarray(im).astype(int)
    solid = (a.min(axis=2) < 225) | (a.max(axis=2) - a.min(axis=2) > 28)
    mask = Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    ys, xs = np.nonzero(np.asarray(mask))
    cx, cy = xs.mean(), ys.mean()
    vals, vecs = np.linalg.eigh(np.cov(np.stack([xs - cx, ys - cy])))
    major = vecs[:, 1]
    angle = math.degrees(math.atan2(major[1], major[0]))
    rgba = im.convert("RGBA")
    rgba.putalpha(mask)
    up = rgba.rotate(angle + 90, resample=Image.BICUBIC, expand=True)
    up = up.crop(up.getbbox())
    al = np.asarray(up)[..., 3] > 0
    half = al.shape[0] // 2
    if al[:half].sum() > al[half:].sum():  # the bushy end goes up, the stalk down
        up = up.transpose(Image.FLIP_TOP_BOTTOM)
    return up.resize((w, h), Image.LANCZOS)


# --- Bush cards: heather and gorse sprigs.
for name in ("heather", "gorse"):
    cutout(f"ss-piece-{name}_s103").save(OUT / f"{name}.png")

# --- Slab tops: the limestone, with a few big cracks running across, as in the picked picture.
lime = tile(ImageEnhance.Brightness(pic("ss-piece-limestone_s103").crop((170, 170, 854, 854))).enhance(0.86), 1024)  # inside the drawn slab's rim
d = ImageDraw.Draw(lime)
for k in range(3):
    x, y = rng.uniform(150, 870), 0 if k % 2 else rng.uniform(150, 870)
    pts = [(x, y)]
    a = rng.uniform(0.6, 1.2) if k % 2 else rng.uniform(-0.3, 0.3)
    for _ in range(10):
        a += rng.uniform(-0.45, 0.45)
        x, y = x + math.sin(a) * 70, y + math.cos(a) * 70
        pts.append((x, y))
    d.line(pts, fill=(84, 82, 78), width=7, joint="curve")
    d.line([(px + 2, py + 2) for px, py in pts], fill=(190, 188, 180), width=2)
lichen = Image.new("L", lime.size, 0)  # soft pale-gold and grey-green lichen, mostly toward the rim
ld_ = ImageDraw.Draw(lichen)
for _ in range(26):
    x, y = rng.choice((rng.uniform(0, 200), rng.uniform(824, 1024), rng.uniform(0, 1024))), rng.uniform(0, 1024)
    r = rng.uniform(18, 60)
    ld_.ellipse((x - r, y - r * 0.8, x + r, y + r * 0.8), fill=rng.randint(90, 160))
lime.paste(Image.new("RGB", lime.size, (176, 172, 124)), (0, 0), lichen.filter(ImageFilter.GaussianBlur(10)))
lime.filter(ImageFilter.SMOOTH).save(OUT / "limestone.png")

# --- Standing stones.
tile(pic("ss-piece-stone_s103").crop((260, 260, 764, 764)), 1024).save(OUT / "stone.png")

# --- Runes: carved signs, two strips of three, pale on clear.
runes = Image.new("RGBA", (128, 256), (0, 0, 0, 0))
rd = ImageDraw.Draw(runes)
for strip in range(2):
    for k in range(3):
        cx, cy = 64, strip * 128 + 22 + k * 40
        stroke = [(cx, cy - 17), (cx, cy + 17)]
        rd.line(stroke, fill=(255, 255, 255, 255), width=12)
        for _ in range(rng.randint(1, 3)):
            sy = cy + rng.uniform(-14, 10)
            side = rng.choice((-1, 1))
            rd.line([(cx, sy), (cx + side * rng.uniform(14, 22), sy + rng.uniform(-14, 14))], fill=(255, 255, 255, 255), width=11)
        if rng.random() < 0.4:
            rd.ellipse((cx + 10, cy - 6, cx + 22, cy + 6), outline=(255, 255, 255, 255), width=9)
runes.save(OUT / "runes.png")

# mark_runes.png: the same kind of signs in one line, upright, for the top of the stone cross's stones.
mr = Image.new("RGBA", (1024, 128), (0, 0, 0, 0))
md = ImageDraw.Draw(mr)
W = (255, 255, 255, 255)
for k in range(9):
    cx, cy = 57 + k * 114, 64
    kind = rng.randrange(5)
    md.line([(cx, cy - 44), (cx, cy + 44)], fill=W, width=13)  # every sign has its upright
    if kind == 0:   # a twig
        md.line([(cx, cy - 10), (cx - 30, cy - 40)], fill=W, width=12); md.line([(cx, cy - 10), (cx + 30, cy - 40)], fill=W, width=12)
    elif kind == 1:  # a flag
        md.line([(cx, cy - 44), (cx + 32, cy - 22)], fill=W, width=12); md.line([(cx + 32, cy - 22), (cx, cy)], fill=W, width=12)
    elif kind == 2:  # two crossbars
        md.line([(cx - 28, cy - 30), (cx + 28, cy - 12)], fill=W, width=12); md.line([(cx - 28, cy + 8), (cx + 28, cy + 26)], fill=W, width=12)
    elif kind == 3:  # an eye
        md.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), outline=W, width=11)
    else:            # an arrow
        md.line([(cx, cy - 44), (cx - 26, cy - 16)], fill=W, width=12); md.line([(cx, cy - 44), (cx + 26, cy - 16)], fill=W, width=12)
mr.save(OUT / "mark_runes.png")

# --- Ground: the 12 m land seen from above. Row 0 is the north edge.
S, PXM = 1536, 128


def m(v):
    return (v + 6) * PXM


def row(y):
    return (6 - y) * PXM


heath = tile(pic("ss-piece-heath_s103"), 512)
path = tile(pic("ss-piece-path_s103").crop((200, 200, 824, 824)), 512)
img = Image.new("RGB", (S, S))
path_layer = Image.new("RGB", (S, S))
for x in range(0, S, 512):
    for y in range(0, S, 512):
        img.paste(heath, (x, y))
        path_layer.paste(path, (x, y))
# a softer, greener turf in big patches, so the heath is not one flat colour
turf = Image.new("L", (S, S), 0)
td = ImageDraw.Draw(turf)
for _ in range(60):
    x, y, r = rng.uniform(0, S), rng.uniform(0, S), rng.uniform(40, 140)
    td.ellipse((x - r, y - r * 0.7, x + r, y + r * 0.7), fill=120)
img.paste(Image.new("RGB", (S, S), (110, 126, 74)), (0, 0), turf.filter(ImageFilter.GaussianBlur(40)))
# trodden paths
lanes = Image.new("L", (S, S), 0)
ld = ImageDraw.Draw(lanes)
W = int(0.5 * PXM)
for lx in LANES_X:
    ld.line((m(lx), row(5.4), m(lx), row(-5.4)), fill=255, width=W)
for ly in LANES_Y:
    ld.line((m(-5.0), row(ly), m(4.6), row(ly)), fill=255, width=W)
ld.line([(m(COVE_PATH_X), row(6.1)), (m(0.9), row(5.3)), (m(1.4), row(4.9)), (m(LANES_X[1]), row(4.5))], fill=255, width=W,
        joint="curve")
img.paste(path_layer, (0, 0), lanes.filter(ImageFilter.GaussianBlur(9)))
# the burn's bed and the tarn's peaty shore
bed = Image.new("L", (S, S), 0)
bd = ImageDraw.Draw(bed)
for k in range(S):
    y = 6 - k / PXM
    if y < TY:
        continue
    x = burn_x(y)
    bd.line((m(x) - (BHALF + 0.15) * PXM, k, m(x) + (BHALF + 0.15) * PXM, k), fill=255)
bd.ellipse((m(TX - TR * 1.4), row(TY + TR * 1.3), m(TX + TR * 1.4), row(TY - TR * 1.3)), fill=255)
img.paste(Image.new("RGB", (S, S), (58, 46, 38)), (0, 0), bed.filter(ImageFilter.GaussianBlur(10)))
# the cove's sand blowing in along the north edge, with marram grass
sand = Image.new("L", (S, S), 0)
sd = ImageDraw.Draw(sand)
for k in range(int(0.9 * PXM)):
    sd.line((0, k, S, k), fill=int(255 * (1 - k / (0.9 * PXM)) ** 1.5))
img.paste(Image.new("RGB", (S, S), (214, 196, 150)), (0, 0), sand.filter(ImageFilter.GaussianBlur(6)))
dots = ImageDraw.Draw(img)
for _ in range(1800):  # heather flowers and pale lichen flecks
    x, y = rng.uniform(0, S), rng.uniform(int(0.6 * PXM), S)
    r = rng.uniform(1.5, 3.5)
    dots.ellipse((x - r, y - r, x + r, y + r), fill=rng.choice(((168, 112, 176), (150, 96, 160), (206, 196, 150))))
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
