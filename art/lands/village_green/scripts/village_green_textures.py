"""Make the village green textures.

    python3 -I art/lands/village_green/scripts/village_green_textures.py   (needs Pillow)

The tiles come from the texture pictures (Z-Image-Turbo, in ComfyUI's output folder,
xoria/village_green/vg-tex-*): wheat stubble, tilled rows, meadow, the mill yard's packed earth,
canal fieldstone and thatch. hay*.png (the cross) and reed*.png (the ring) are cut from the
approved mark pictures. ground.png is painted here: the whole 12 m land seen from above, each
plot its own crop, stone-edged canals between them, as in the picked concept (vg-farm-free s101).
"""
import os, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/village_green"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(27)


def pic(name, fallback):
    p = SRC / f"{name}_00001_.png"
    if p.exists():
        return Image.open(p).convert("RGB")
    print("missing", p.name, "- using a flat colour")
    return Image.new("RGB", (1024, 1024), fallback)


stubble = pic("vg-tex-stubble_s101", (196, 168, 96))
soil = pic("vg-tex-soil_s101", (92, 66, 44))
meadow = pic("vg-tex-meadow_s101", (98, 140, 62))
yard = pic("vg-tex-yard_s101", (168, 140, 100))
stone = pic("vg-tex-stone_s101", (166, 156, 136))
thatch = pic("vg-tex-thatch_s101", (200, 160, 84))

ImageEnhance.Brightness(stone).enhance(0.95).resize((1024, 512)).save(OUT / "stone.png")
thatch.resize((1024, 1024)).save(OUT / "thatch.png")

# --- Marks: the hay bundle's side (u along the bundle, v round it) from the cross picture, and
# the reed wreath's top from the picture taken from straight above.
# Straw stalks running along u, in the golds of the approved cross picture (vg-piece-cross s101):
# its colours are sampled, the stalks are drawn, so the bundle never reads as wood grain.
cross = pic("vg-piece-cross_s101", (210, 170, 90)).rotate(-1.8, resample=Image.BICUBIC).crop((95, 390, 285, 440))
golds = [c for _, c in sorted(cross.resize((40, 12)).getcolors(4096), reverse=True)[:24]]
hay = Image.new("RGB", (1024, 512), (150, 112, 52))
d = ImageDraw.Draw(hay)
for _ in range(2600):
    y = rng.uniform(0, 512)
    x = rng.uniform(-200, 1024)
    length, w = rng.uniform(120, 420), rng.uniform(2.0, 5.5)
    c = rng.choice(golds)
    k = rng.uniform(0.85, 1.12)
    d.line((x, y, x + length, y + rng.uniform(-3, 3)), fill=tuple(min(255, int(v * k)) for v in c), width=round(w))
for x0 in (0, 1024):  # wrap the strokes that ran off the right edge
    pass
hay = hay.filter(ImageFilter.GaussianBlur(0.6))
hay.save(OUT / "hay.png")
ImageEnhance.Color(ImageEnhance.Brightness(hay).enhance(0.92)).enhance(0.85).save(OUT / "hay_b.png")  # older, paler straw
Image.blend(hay, Image.new("RGB", hay.size, (150, 140, 80)), 0.2).save(OUT / "hay_c.png")  # greener reeds
ring = pic("vg-piece-ring-top_s101", (200, 160, 84)).resize((1024, 1024))
ring.save(OUT / "reed.png")
ImageEnhance.Color(ImageEnhance.Brightness(ring).enhance(0.92)).enhance(0.85).save(OUT / "reed_b.png")
Image.blend(ring, Image.new("RGB", ring.size, (150, 140, 80)), 0.2).save(OUT / "reed_c.png")

# --- Ground: the 12 m land seen from above, north at the top of the picture.
S, PX = 1536, 128
HW = 0.32


def m(x):
    return (x + 6) * PX


def my(y):
    return (6 - y) * PX


def tile(img, size=512):
    t = img.resize((size, size))
    out = Image.new("RGB", (S, S))
    for x in range(0, S, size):
        for y in range(0, S, size):
            out.paste(t, (x, y))
    return out


def blobs(img, colours, count, size, blur, alpha, box=None):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = box or (0, 0, *img.size)
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        rx, ry = rng.uniform(*size), rng.uniform(*size) * 0.7
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=(*rng.choice(colours), alpha))
    return Image.alpha_composite(img, layer.filter(ImageFilter.GaussianBlur(blur)))


# A grass base everywhere (lanes, banks, corners), then each plot on top.
img = tile(meadow, 384).convert("RGBA")
img = blobs(img, [(86, 120, 52), (118, 150, 70)], 120, (40, 120), 30, 70)
CROPS = ["wheat", "rows", "pumpkin", "yard", "meadow", "carrots", "berries", "flowers", "barley"]
CENTRES = [(x, y) for y in (4, 0, -4) for x in (-4, 0, 4)]
looks = {"wheat": tile(stubble), "rows": tile(soil), "meadow": tile(meadow, 448), "yard": tile(yard),
         "pumpkin": tile(pic("vg-tex-pumpkin_s101", (84, 110, 52))), "carrots": tile(pic("vg-tex-carrots_s101", (110, 84, 56))),
         "berries": tile(pic("vg-tex-berries_s101", (96, 120, 60))), "flowers": tile(pic("vg-tex-flowers_s101", (120, 150, 70)), 448),
         "barley": tile(pic("vg-tex-barley_s101", (214, 196, 140)))}
# The mown middle of each wheat plot is greener stubble, so the straw marks stand out on it.
looks["wheat"] = Image.blend(looks["wheat"], Image.new("RGB", (S, S), (120, 132, 64)), 0.28)
for i, (cx, cy) in enumerate(CENTRES):
    half = 2.0 - HW - 0.12
    box = (m(cx - half), my(cy + half), m(cx + half), my(cy - half))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=18, fill=255)
    img.paste(looks[CROPS[i]].convert("RGBA"), (0, 0), mask.filter(ImageFilter.GaussianBlur(3)))
    if CROPS[i] in ("wheat", "barley"):  # the standing grain's foot, golden round the plot's edge
        ring_ = Image.new("L", (S, S), 0)
        d = ImageDraw.Draw(ring_)
        d.rounded_rectangle(box, radius=18, fill=200)
        r = 1.85 * PX
        d.ellipse((m(cx) - r, my(cy) - r, m(cx) + r, my(cy) + r), fill=0)
        img.paste(Image.new("RGBA", (S, S), (204, 162, 74, 255) if CROPS[i] == "wheat" else (214, 198, 146, 255)), (0, 0), ring_.filter(ImageFilter.GaussianBlur(8)))

# The canals: fieldstone lips either side, and the dark bed (the water mesh sits over it).
stone_tile = tile(stone, 256).convert("RGBA")
lips = Image.new("L", (S, S), 0)
bed = Image.new("L", (S, S), 0)
dl, db = ImageDraw.Draw(lips), ImageDraw.Draw(bed)
segments = []
for line in (-2.0, 2.0):
    segments += [(line, -6.0, line, 6.0), (-5.3, line, 6.0, line)]
segments += [(-2.0, 6.0 - HW, 6.0, 6.0 - HW), (6.0 - HW, 6.0, 6.0 - HW, -6.0)]
for x0, y0, x1, y1 in segments:
    for draw, w in ((dl, HW + 0.16), (db, HW - 0.02)):
        if x0 == x1:
            draw.rectangle((m(x0 - w), my(max(y0, y1)), m(x0 + w), my(min(y0, y1))), fill=255)
        else:
            draw.rectangle((m(min(x0, x1)), my(y0 + w), m(max(x0, x1)), my(y0 - w)), fill=255)
img.paste(stone_tile, (0, 0), lips)
img.paste(Image.new("RGBA", (S, S), (58, 64, 58, 255)), (0, 0), bed.filter(ImageFilter.GaussianBlur(2)))

# The west and south lanes: worn earth with grass in the middle.
lane = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(lane)
d.rectangle((0, 0, m(-5.62), S), fill=150)
d.rectangle((0, my(-5.62), m(5.6), S), fill=150)
img.paste(Image.new("RGBA", (S, S), (150, 120, 82, 255)), (0, 0), lane.filter(ImageFilter.GaussianBlur(10)))
img = blobs(img, [(96, 128, 58), (110, 140, 66)], 90, (6, 18), 4, 150, (0, my(-5.62), S, S))

img = ImageEnhance.Contrast(img.convert("RGB")).enhance(1.04)
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
