"""Make the jungle falls textures.

    python3 -I art/lands/jungle_falls/scripts/jungle_falls_textures.py   (needs Pillow and numpy)

Cut from pictures this project already painted: moss.png (the platforms' tops, from the blossom
hills' moss), rock.png (the mountain and the platforms' sides), crown.png (the trees' crowns, a
thicket of broad leaves), bark.png (roots and trunks), fall.png (from the cliff falls' Bright Fall)
and ground.png, the 12 m land seen from above: leafy moss banks and the river bed.
"""
import math, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

LAND = Path(__file__).resolve().parents[1]
OUT = LAND / "textures"
SRC = LAND / "paintings/pieces"  # the Z-Image-Turbo pieces, as saved from ComfyUI
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(88)
sys.path.insert(0, str(Path(__file__).resolve().parent))
from jungle_falls_land_layout import bank  # noqa: E402


def pic(name):
    found = SRC / f"{name}.png"
    return Image.open(found if found.exists() else SRC / f"{name}.jpg").convert("RGB")


def tile(im, size, blend=96):
    """Make a picture tile by cross-fading its edges with its own half-shifted copy."""
    a = np.asarray(im.resize((size, size), Image.LANCZOS)).astype(float)
    b = np.roll(np.roll(a, size // 2, 0), size // 2, 1)
    r = np.minimum(np.arange(size), np.arange(size)[::-1])
    w = np.clip(r / (blend * size / 1024), 0, 1)
    m = np.minimum(w[:, None], w[None, :])[..., None]
    return Image.fromarray((a * m + b * (1 - m)).astype(np.uint8))


def graded(im, tint, bright=1.0, contrast=1.0):
    """The picture pulled toward a colour, its light and dark kept."""
    im = ImageEnhance.Contrast(ImageEnhance.Brightness(im).enhance(bright)).enhance(contrast)
    a = np.asarray(im).astype(float) * np.array(tint)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


moss = Image.open(LAND.parent / "blossom_hills/textures/moss.png").convert("RGB")
moss = graded(moss, (1.12, 1.2, 0.72), 1.45, 0.85)
tile(moss, 512, 160).save(OUT / "moss.png")
# paler than painted: the land's script tints it, honey stone for the platforms, red-brown for the mountain
tile(graded(ImageEnhance.Color(pic("jf-piece-rock_s101")).enhance(0.55), (1.1, 1.06, 1.0), 1.65, 1.1), 512).save(OUT / "rock.png")
tile(graded(pic("jf-piece-leaves_s101"), (1.0, 1.08, 0.8), 1.4, 0.9), 512).save(OUT / "crown.png")
graded(pic("jf-piece-bark_s101").crop((300, 0, 760, 1024)), (1.08, 1.0, 0.9), 1.45).resize((256, 512), Image.LANCZOS).save(OUT / "bark.png")
Image.open(LAND.parent / "cliff_falls/textures/fall.png").convert("RGB").save(OUT / "fall.png")

# --- Ground: the 12 m land seen from above. Row 0 is the north edge.
S = 1024
floor = tile(pic("jf-piece-floor_s101"), 320)
green = tile(graded(moss, (0.72, 0.8, 0.8)), 256)
img, over = Image.new("RGB", (S, S)), Image.new("RGB", (S, S))
for x in range(0, S, 256):
    for y in range(0, S, 256):
        over.paste(green, (x, y))
for x in range(0, S, 320):
    for y in range(0, S, 320):
        img.paste(floor, (x, y))
patch, bed = Image.new("L", (S // 8, S // 8)), Image.new("L", (S // 8, S // 8))
for i in range(S // 8):
    for j in range(S // 8):
        x, y = i * 96 / S - 6, 6 - j * 96 / S
        patch.putpixel((i, j), int(255 * min(1, max(0, 0.62 + 0.5 * math.sin(x * 2.3 + math.sin(y * 1.7) * 2) * math.cos(y * 2.1 - x)))))
        bed.putpixel((i, j), int(255 * (1 - min(1, bank(x, y) * 1.6))))
img.paste(over, (0, 0), patch.resize((S, S), Image.BICUBIC))
img.paste(Image.new("RGB", (S, S), (46, 74, 58)), (0, 0), bed.resize((S, S), Image.BICUBIC))
dots = ImageDraw.Draw(img)
for _ in range(1500):  # fallen leaves and petals
    x, y = rng.uniform(0, S), rng.uniform(0, S)
    r = rng.uniform(1.5, 3.5)
    dots.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6),
                 fill=rng.choice(((168, 128, 58), (190, 150, 70), (120, 150, 62), (206, 78, 48))))
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
