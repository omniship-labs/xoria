"""Make the cliff falls textures.

    python3 -I art/lands/cliff_falls/scripts/cliff_falls_textures.py   (needs Pillow, numpy)

slate.png and wall.png are cut from the approved piece pictures (Z-Image-Turbo, in ComfyUI's
output folder, xoria/cliff_falls/). ground.png is painted here from scratch, one picture for the
whole 12 m land: thin turf, bare earth and slate on the nine stack tops, slate slabs between them.
No plant is painted on it: the grass, flowers and stones are modelled in cliff_falls_land.py, so
nothing lies flat (decision, 22 Dec).

GROUND_ONLY=1 paints just ground.png, which needs no pictures.
"""
import os, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))  # python3 -I leaves it out
import cliff_falls_plan as plan  # noqa: E402

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/cliff_falls"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(28)

def tiles():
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


# --- Ground: the 12 m land seen from above, north at the top of the picture. -----------------
S, PX = 1536, 128  # pixels, pixels per metre


def m(x):
    return (x + 6) * PX


def noise(cells, seed):
    """Soft clouds from -1 to 1, about `cells` across the land."""
    small = Image.fromarray((np.random.default_rng(seed).random((cells, cells)) * 255).astype("uint8"))
    return np.asarray(small.resize((S, S), Image.BICUBIC), dtype=np.float32) / 127.5 - 1


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(img, colour, k):
    return img + (np.asarray(colour, dtype=np.float32) - img) * k[..., None]


def slabs():
    """Slate slabs with moss in their cracks: the chasm floors between the stacks."""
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
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(700):
        x, y = rng.uniform(0, S), rng.uniform(0, S)
        rx, ry = rng.uniform(6, 16), rng.uniform(6, 16) * 0.7
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=(*rng.choice([(98, 120, 70), (76, 104, 58)]), 150))
    img = Image.alpha_composite(img, layer.filter(ImageFilter.GaussianBlur(3)))
    # Wet dark slate and spray on the north side, under the falls.
    wet = Image.new("L", (S, S), 0)
    for _ in range(18):
        x, y = rng.uniform(m(0), m(6)), rng.uniform(0, m(-4.6))
        r = rng.uniform(60, 160)
        ImageDraw.Draw(wet).ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=90)
    img.paste(Image.new("RGBA", (S, S), (46, 58, 62, 255)), (0, 0), wet.filter(ImageFilter.GaussianBlur(40)))
    return img.convert("RGB")


def ground():
    floor = slabs()
    axis = (np.arange(S, dtype=np.float32) + 0.5) / PX - 6
    x, y = np.meshgrid(axis, -axis)
    broad, mid, fine, grit = noise(17, 1), noise(40, 2), noise(130, 3), noise(460, 4)
    img = np.asarray(floor, dtype=np.float32)
    worn_at = np.vectorize(plan.trodden, otypes=[np.float32])
    for i, field in enumerate(plan.FIELDS):
        cx, cy = plan.CENTRES[i]
        # The turf runs a little past the rim, so the model's edge never shows the slabs.
        shape = Image.new("L", (S, S), 0)
        ImageDraw.Draw(shape).polygon([((cx + a * 1.04 + 6) * PX, (6 - cy - b * 1.04) * PX) for a, b in plan.rim(i)], fill=255)
        inside = np.asarray(shape) > 127
        turf = np.empty_like(img)
        turf[:] = field["turf"]
        r, g, b = field["turf"]
        turf = mix(turf, (r + 24, g + 16, b + 12), step(0.0, 0.8, broad + 0.4 * mid) * 0.8)  # dry
        turf = mix(turf, (r - 26, g - 16, b - 18), step(0.0, 0.8, -broad + 0.5 * mid) * 0.8)  # lush
        earth = (128, 106, 78) if i != 8 else (176, 154, 112)
        turf = mix(turf, earth, step(0.45, 0.8, mid + 0.35 * fine) * 0.6)  # bare patches
        # Thin soil at the rim, where the slate comes through.
        box = np.maximum(abs(x - cx), abs(y - cy))
        turf = mix(turf, (134, 134, 126), step(1.45, 1.8, box + 0.16 * mid + 0.08 * fine) * 0.75)
        turf *= (1 + 0.07 * mid + 0.09 * fine + 0.10 * grit)[..., None]
        near = inside & (box < 2.0)
        worn = np.zeros((S, S), dtype=np.float32)
        worn[near] = worn_at(i, x[near] - cx, y[near] - cy)
        path = np.empty_like(img)
        path[:] = tuple((a + b) / 2 for a, b in zip(earth, (150, 142, 124)))
        path *= (1 + 0.08 * fine + 0.12 * grit)[..., None]
        k = step(0.3, 0.75, worn + 0.18 * mid + 0.12 * fine)[..., None] * 0.85
        turf = turf * (1 - k) + path * k
        img = np.where(inside[..., None], turf, img)
    Image.fromarray(np.clip(img, 0, 255).astype("uint8")).save(OUT / "ground.png")


if not os.environ.get("GROUND_ONLY"):
    tiles()
ground()
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
