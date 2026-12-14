"""Make the cliff falls textures.

    python -I art/lands/cliff_falls/scripts/cliff_falls_textures.py   (needs Pillow)

slate.png and wall.png are cut from the approved piece pictures (Z-Image-Turbo, in ComfyUI's
output folder, xoria/cliff_falls/). ground.png is painted here from scratch: nine fields of short
turf between slate-slab paths, one picture for the whole 12 m land.
"""
import math, os, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/cliff_falls"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(28)

# --- Slate: the face of one slab, and its layered split edge -------------------
cross = Image.open(SRC / "cf-piece-cross_s102_00001_.png").convert("RGB").rotate(-45, resample=Image.BICUBIC)
face = cross.crop((448, 40, 612, 984)).rotate(90, expand=True).resize((1024, 192))
edge = cross.crop((70, 570, 400, 598)).resize((1024, 64))
slate = Image.new("RGB", (1024, 256))
slate.paste(face, (0, 0))
slate.paste(edge, (0, 192))
slate.save(OUT / "slate.png")

# Two more looks for the marks: the other approved cross picture, and a darker, wetter slate.
other = Image.open(SRC / "cf-piece-cross_s103_00001_.png").convert("RGB").rotate(-45, resample=Image.BICUBIC)
slate_b = Image.new("RGB", (1024, 256))
slate_b.paste(other.crop((458, 60, 545, 940)).rotate(90, expand=True).resize((1024, 192)), (0, 0))
slate_b.paste(edge, (0, 192))
slate_b.save(OUT / "slate_b.png")
ImageEnhance.Brightness(ImageEnhance.Color(slate.transpose(Image.FLIP_LEFT_RIGHT)).enhance(1.4)).enhance(0.8).save(OUT / "slate_c.png")

# --- Wall: a run of stacked slate with moss and ferns in the joints -------------
wall = Image.open(SRC / "cf-piece-wall_s101_00001_.png").convert("RGB").crop((0, 478, 820, 850))
wall.resize((1024, 512)).save(OUT / "wall.png")

# --- Cliff and fall: cut from the approved concept painting (E) ---------------------
concept = Image.open(SRC / "cf-concept-slant_s103_00002_.png").convert("RGB")
cliff = Image.new("RGB", (1024, 512))
cliff.paste(concept.crop((714, 120, 830, 250)).resize((512, 512)), (0, 0))
cliff.paste(concept.crop((952, 114, 1075, 224)).resize((512, 512)), (512, 0))
cliff.save(OUT / "cliff.png")
concept.crop((858, 130, 912, 300)).resize((128, 512)).save(OUT / "fall.png")

# --- Ground ------------------------------------------------------------------
S, PX = 1536, 128  # pixels, pixels per metre


def m(x):
    return (x + 6) * PX


def blobs(img, colours, count, size, blur, alpha, box=None):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = box or (0, 0, *img.size)
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        rx, ry = rng.uniform(*size), rng.uniform(*size) * 0.7
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=(*rng.choice(colours), alpha))
    return Image.alpha_composite(img, layer.filter(ImageFilter.GaussianBlur(blur)))


# Slate slabs everywhere first: the paths. Each slab a soft-cornered grey patch.
img = Image.new("RGBA", (S, S), (70, 78, 74, 255))
d = ImageDraw.Draw(img)
y = 0
while y < S:
    h = rng.randint(34, 62)
    x = rng.randint(-40, 0)
    while x < S:
        w = rng.randint(50, 120)
        g = rng.randint(104, 138)
        tint = (g - rng.randint(0, 8), g + rng.randint(0, 6), g + rng.randint(4, 14))
        d.rounded_rectangle((x + 3, y + 3, x + w - 3, y + h - 3), radius=7, fill=tint)
        x += w
    y += h
img = blobs(img, [(98, 120, 70), (76, 104, 58)], 700, (6, 16), 3, 150)  # moss in the cracks

# Nine fields of short turf, each a soft square, kept clear in the middle.
for row in range(3):
    for col in range(3):
        cx, cy = m(-4 + 4 * col), m(-4 + 4 * row)
        half = 1.56 * PX
        box = (cx - half, cy - half, cx + half, cy + half)
        turf = Image.new("RGBA", (S, S), (112, 146, 64, 255))
        turf = blobs(turf, [(128, 162, 72), (98, 132, 58), (142, 170, 84), (90, 124, 62)], 140, (24, 90), 16, 150, box)
        turf = blobs(turf, [(172, 190, 104), (80, 112, 52)], 260, (3, 8), 1.5, 140, box)  # tufts and light
        dt = ImageDraw.Draw(turf)
        for _ in range(26):  # a few daisies and clover
            x, yy = rng.uniform(*box[0::2]), rng.uniform(*box[1::2])
            dt.ellipse((x - 2.5, yy - 2.5, x + 2.5, yy + 2.5), fill=rng.choice([(236, 236, 224), (214, 220, 150)]))
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle(box, radius=22, fill=255)
        img.paste(turf, (0, 0), mask.filter(ImageFilter.GaussianBlur(3)))

# Wet dark slate and spray on the north side, under the falls.
wet = Image.new("L", (S, S), 0)
for i in range(18):
    x, yy = rng.uniform(m(0), m(6)), rng.uniform(0, m(-4.6))
    r = rng.uniform(60, 160)
    ImageDraw.Draw(wet).ellipse((x - r, yy - r * 0.6, x + r, yy + r * 0.6), fill=90)
img.paste(Image.new("RGBA", (S, S), (46, 58, 62, 255)), (0, 0), wet.filter(ImageFilter.GaussianBlur(40)))

img = ImageEnhance.Contrast(img.convert("RGB")).enhance(1.04)
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
