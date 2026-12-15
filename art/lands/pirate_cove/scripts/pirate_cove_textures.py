"""Make the pirate cove textures.

    python3 -I art/lands/pirate_cove/scripts/pirate_cove_textures.py   (needs Pillow)

wood*.png (rafts, walkways, ships, the plank cross) are cut from the approved plank cross
picture and rope*.png (lashings, rails, the rope ring) from the approved rope ring picture
(Z-Image-Turbo, in ComfyUI's output folder, xoria/pirate_cove/). sand.png is painted here:
pale beach sand with ripples, shells and a little wrack.
"""
import os, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/pirate_cove"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(86)


def pic(name):
    return Image.open(SRC / f"{name}_00001_.png").convert("RGB")


def tile_x(img):
    """Blend the right end into the left so a plank strip repeats along its length."""
    w, h = img.size
    k = w // 8
    out = img.copy()
    for x in range(k):
        a = x / k
        col = Image.blend(img.crop((w - k + x, 0, w - k + x + 1, h)), img.crop((x, 0, x + 1, h)), a)
        out.paste(col, (w - k + x, 0))
    return out


# --- Wood: one weathered plank along u (along the plank), across v.
cross = pic("pc-piece-cross_s103").rotate(45, resample=Image.BICUBIC)
plank = cross.crop((20, 492, 420, 586)).resize((1024, 256), Image.BICUBIC)
plank = tile_x(plank)
# The picture is lit like a studio shot: tone it down and warm it so it sits in the sun.
plank = Image.blend(ImageEnhance.Brightness(plank).enhance(0.78), Image.new("RGB", plank.size, (150, 128, 100)), 0.2)
plank.save(OUT / "wood.png")
# Two more looks: sun-bleached, and dark tarred ship's timber.
ImageEnhance.Brightness(Image.blend(plank, Image.new("RGB", plank.size, (196, 188, 170)), 0.25)).enhance(1.05).save(OUT / "wood_b.png")
Image.blend(ImageEnhance.Brightness(plank).enhance(0.6), Image.new("RGB", plank.size, (78, 56, 38)), 0.45).save(OUT / "wood_c.png")

# --- Rope: a run of tarred rope along u.
ring = pic("pc-piece-ring_s103")
rope = ring.crop((430, 112, 594, 236)).resize((1024, 256), Image.BICUBIC)
rope = tile_x(rope)
rope.save(OUT / "rope.png")
ImageEnhance.Brightness(Image.blend(rope, Image.new("RGB", rope.size, (150, 128, 96)), 0.3)).enhance(1.15).save(OUT / "rope_b.png")
ImageEnhance.Brightness(rope).enhance(0.75).save(OUT / "rope_c.png")

# --- Sand: pale beach sand, wind ripples, shells and a few strands of wrack.
S = 1024
sand = Image.new("RGB", (S, S), (226, 208, 168))
px = sand.load()
noise = Image.effect_noise((S, S), 22).filter(ImageFilter.GaussianBlur(1.2))
sand = Image.blend(sand, Image.merge("RGB", [noise] * 3).point(lambda v: v * 0.95), 0.18)
sand = ImageEnhance.Color(Image.blend(sand, Image.new("RGB", (S, S), (232, 212, 170)), 0.5)).enhance(1.1)
d = ImageDraw.Draw(sand, "RGBA")
for k in range(60):  # ripples, curved and slanted
    y0 = rng.uniform(0, S)
    pts = [(x, y0 + 9 * __import__("math").sin(x / 70 + k) + x * 0.08) for x in range(0, S + 20, 20)]
    d.line(pts, fill=(196, 176, 136, 70), width=3)
for k in range(70):  # shells and pebbles
    x, y, r = rng.uniform(0, S), rng.uniform(0, S), rng.uniform(2, 6)
    d.ellipse((x - r, y - r * 0.7, x + r, y + r * 0.7), fill=rng.choice([(246, 236, 222, 255), (210, 180, 160, 255), (150, 140, 128, 255)]))
for k in range(8):  # wrack
    x, y = rng.uniform(0, S), rng.uniform(0, S)
    d.line([(x, y), (x + rng.uniform(-40, 40), y + rng.uniform(-15, 15)), (x + rng.uniform(-70, 70), y + rng.uniform(-20, 20))],
           fill=(96, 92, 60, 180), width=3)
sand.filter(ImageFilter.GaussianBlur(0.6)).save(OUT / "sand.png")
print("wrote", sorted(p.name for p in OUT.iterdir()))
