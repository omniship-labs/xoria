"""Make the blossom hills textures.

    python3 -I art/lands/blossom_hills/scripts/blossom_hills_textures.py   (needs Pillow and numpy)

Cut from the piece pictures (Z-Image-Turbo, in ComfyUI's output folder, xoria/blossom_hills/):
wreath*.png and almond.png (the marks), gravel.png, blossom.png (a sakura spray, cut out of its green ground and paled so each tree's vertex colour
tints it pink, white or red), bark.png, moss.png (the hills past the edges). The ground is painted by
blossom_hills_ground.py, which needs only moss.png.
"""
import os, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/blossom_hills"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(87)


def pic(name):
    return Image.open(SRC / f"{name}_00001_.png").convert("RGB")


def almond_flowers(first, second):
    """Two flowers from 1024 px pictures, on a clear ground: the petals and the coloured heart inside an oval."""
    sheet = Image.new("RGBA", (512, 256), (246, 242, 238, 0))
    for k, (src, cx, cy, rx, ry) in enumerate(((first, 329, 330, 64, 64), (second, 255, 197, 56, 52))):
        box = (cx - 66, cy - 66, cx + 66, cy + 66)
        cut = src.crop(box).resize((256, 256), Image.LANCZOS)
        px = np.asarray(cut).astype(int)
        lo, hi = px.min(-1), px.max(-1)
        petal = (lo > 214) & (hi - lo < 26)
        yy, xx = np.mgrid[0:256, 0:256]
        far = ((xx - 128) / (rx * 256 / 132)) ** 2 + ((yy - 128) / (ry * 256 / 132)) ** 2
        heart = far < 0.3
        mask = Image.fromarray((((petal & (far < 1)) | heart) * 255).astype(np.uint8))
        mask = mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1))
        clear = Image.new("RGB", (256, 256), (246, 242, 238))
        clear.paste(cut, (0, 0), mask)  # pale under the clear part, so no dark rim shows from far away
        clear.putalpha(mask)
        sheet.paste(clear, (k * 256, 0))
    return sheet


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

gravel = pic("bh-piece-gravel_s103").resize((1024, 1024))
PINKS = [(244, 196, 210), (238, 178, 198), (250, 220, 228), (236, 168, 190)]

# --- Marks: the wreath seen from straight above, in three looks, and two open almond flowers cut out
# of the crossed-branches pictures for the boughs of the cross (left and right half of almond.png).
for v, ring_seed, flip, shade in (("", "s103", False, 1.0), ("_b", "s101", False, 1.0), ("_c", "s103", True, 0.9)):
    im = pic(f"bh-piece-ring_{ring_seed}")
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    ImageEnhance.Brightness(im).enhance(shade).resize((1024, 1024)).save(OUT / f"wreath{v}.png")
almond_flowers(pic("bh-piece-cross_s101"), pic("bh-piece-cross_s103")).save(OUT / "almond.png")
gravel.save(OUT / "gravel.png")
# petals.png: fallen petals, for the strip under each mark (its seam)
pt = Image.new("RGBA", (256, 256), (236, 200, 206, 255))
pdr = ImageDraw.Draw(pt)
for _ in range(500):
    x, y, r = rng.uniform(0, 256), rng.uniform(0, 256), rng.uniform(3, 7)
    pdr.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=(*rng.choice(PINKS), 255))
pt.convert("RGB").save(OUT / "petals.png")

print("wrote", sorted(p.name for p in OUT.glob("*.png")))
