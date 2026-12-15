"""Make the blossom hills textures.

    python3 -I art/lands/blossom_hills/scripts/blossom_hills_textures.py   (needs Pillow and numpy)

Cut from the piece pictures (Z-Image-Turbo, in ComfyUI's output folder, xoria/blossom_hills/):
wreath*.png and branch*.png (the marks), gravel.png, blossom.png (a sakura spray, cut out of its green ground and paled so each tree's vertex colour
tints it pink, white or red), bark.png, moss.png (the hills past the edges). ground.png is painted
here: the 12 m land seen from above, with raked gravel fields, three moss and grass fields, moss
lanes between them, the stream bed, dark wet earth along the north edge, and petals everywhere.
"""
import math, os, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/blossom_hills"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(87)


def pic(name):
    return Image.open(SRC / f"{name}_00001_.png").convert("RGB")


# --- Blossom: the spray cut out of its flat green ground.
b = pic("bh-piece-blossom_s103")
a = np.asarray(b).astype(int)
green = (a[..., 1] > a[..., 0] + 12) & (a[..., 1] > a[..., 2]) & (a[..., 0] < 150)
alpha = Image.fromarray(np.where(green, 0, 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))
# paler and less pink, so the tree's own colour decides pink, white or red
grey = ImageEnhance.Color(b).enhance(0.35)
pale = Image.blend(grey, Image.new("RGB", b.size, (255, 250, 248)), 0.25)
pale = ImageEnhance.Contrast(pale).enhance(1.25)
pale.putalpha(alpha)
pale.resize((512, 512), Image.LANCZOS).save(OUT / "blossom.png")

# --- Bark: the middle of the trunk picture, as a strip.
bark = pic("bh-piece-bark_s103").crop((300, 0, 760, 1024)).resize((512, 1024))
bark.save(OUT / "bark.png")

# --- Moss: a tile for the hills past the edges.
moss = ImageEnhance.Brightness(ImageEnhance.Color(pic("bh-piece-moss_s101")).enhance(0.75)).enhance(0.92).resize((1024, 1024))
moss.save(OUT / "moss.png")

# --- Ground: the 12 m land seen from above. Row 0 is the north edge.
S, PX = 1536, 128


def m(v):
    return (v + 6) * PX


def row(y):
    return (6 - y) * PX


img = Image.new("RGB", (S, S))
for x in range(0, S, 512):
    for y in range(0, S, 512):
        img.paste(moss.resize((512, 512)), (x, y))
img = img.convert("RGBA")

gravel = pic("bh-piece-gravel_s103").resize((1024, 1024))
GRASS_FIELDS = {1, 5, 6}  # decision (15 Dec): a few fields of moss and grass among the gravel
centres = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
for i, (cx, cy) in enumerate(centres):
    half = 1.78 * PX
    box = (m(cx) - half, row(cy) - half, m(cx) + half, row(cy) + half)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=34, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(6))
    if i in GRASS_FIELDS:
        f = ImageEnhance.Brightness(moss).enhance(1.08).resize((int(2 * half), int(2 * half)))
    else:
        # raked lines run across the field, a different way on each, as a gardener would rake them
        g = gravel.rotate((0, 90)[i % 2], resample=Image.BICUBIC)
        f = ImageEnhance.Brightness(g).enhance(1.05).resize((int(2 * half), int(2 * half)))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    layer.paste(f.convert("RGBA"), (int(box[0]), int(box[1])))
    img.paste(layer, (0, 0), mask)

# The stream bed: dark wet stone and mud along the lane between the left and middle columns.
d = ImageDraw.Draw(img)
for k in range(S):
    y = 6 - k / PX
    x = -2.0 + 0.08 * math.sin(y * 0.9)
    w = 0.5 * PX
    d.line((m(x) - w, k, m(x) + w, k), fill=(70, 78, 66, 255))
# North edge: the wastes' leaking pipeline waters the garden, so dark wet earth in patches.
wet = Image.new("L", (S, S), 0)
for _ in range(14):
    x, yy = rng.uniform(0, S), rng.uniform(0, 0.7 * PX)
    r = rng.uniform(40, 110)
    ImageDraw.Draw(wet).ellipse((x - r, yy - r * 0.5, x + r, yy + r * 0.5), fill=140)
img.paste(Image.new("RGBA", (S, S), (82, 62, 46, 255)), (0, 0), wet.filter(ImageFilter.GaussianBlur(24)))

# Petals: littered over everything, thicker in drifts along the lanes (decision, 15 Dec).
petals = Image.new("RGBA", (S, S), (0, 0, 0, 0))
pd = ImageDraw.Draw(petals)
PINKS = [(244, 196, 210), (238, 178, 198), (250, 220, 228), (236, 168, 190)]


def petal(x, y):
    r = rng.uniform(2.5, 5.0)
    t = rng.uniform(0, math.pi)
    dx, dy = math.cos(t) * r, math.sin(t) * r
    pd.ellipse((x - abs(dx) - 1.5, y - abs(dy) - 1.5, x + abs(dx) + 1.5, y + abs(dy) + 1.5), fill=(*rng.choice(PINKS), 235))


for _ in range(4500):
    petal(rng.uniform(0, S), rng.uniform(0, S))
for line in (-6, -2, 2, 6):  # drifts along the lanes
    for _ in range(2600):
        t = rng.uniform(0, S)
        off = rng.gauss(0, 0.3 * PX)
        if rng.random() < 0.5:
            petal(m(line) + off, t)
        else:
            petal(t, row(line) + off)
img = Image.alpha_composite(img, petals)


# --- Marks: the approved-to-be wreath and crossed branches, seen from straight above, in three looks.
for v, ring_seed, cross_seed, flip, shade in (("", "s103", "s101", False, 1.0), ("_b", "s101", "s103", False, 1.0),
                                              ("_c", "s103", "s101", True, 0.9)):
    for name, src in (("wreath", f"bh-piece-ring_{ring_seed}"), ("branch", f"bh-piece-cross_{cross_seed}")):
        im = pic(src)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        ImageEnhance.Brightness(im).enhance(shade).resize((1024, 1024)).save(OUT / f"{name}{v}.png")
gravel.save(OUT / "gravel.png")
# petals.png: fallen petals, for the strip under each mark (its seam)
pt = Image.new("RGBA", (256, 256), (236, 200, 206, 255))
pdr = ImageDraw.Draw(pt)
for _ in range(500):
    x, y, r = rng.uniform(0, 256), rng.uniform(0, 256), rng.uniform(3, 7)
    pdr.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=(*rng.choice(PINKS), 255))
pt.convert("RGB").save(OUT / "petals.png")

img = ImageEnhance.Contrast(img.convert("RGB")).enhance(1.03)
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
