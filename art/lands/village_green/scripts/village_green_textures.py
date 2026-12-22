"""Make the village green textures.

    python3 -I art/lands/village_green/scripts/village_green_textures.py   (needs Pillow, numpy)

The tiles come from the texture pictures (Z-Image-Turbo, in ComfyUI's output folder,
xoria/village_green/vg-tex-*): wheat stubble, tilled rows, meadow, the mill yard's packed earth,
canal fieldstone and thatch. hay*.png (the cross) and reed*.png (the ring) are cut from the
approved mark pictures. ground.png is painted here from scratch: the bare ground of the whole 12 m
land seen from above, grass and turned soil only. No plant is ever painted on it: every crop is
modelled in village_green_land.py, so nothing lies flat (decision, 22 Dec).

GROUND_ONLY=1 paints just ground.png, which needs no pictures.
"""
import os, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))  # python3 -I leaves it out
import village_green_plan as plan  # noqa: E402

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


def tiles_and_marks():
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


def noise(cells, seed):
    """Soft clouds from -1 to 1, about `cells` across the land."""
    r = np.random.default_rng(seed)
    small = Image.fromarray((r.random((cells, cells)) * 255).astype("uint8"))
    big = np.asarray(small.resize((S, S), Image.BICUBIC), dtype=np.float32) / 127.5 - 1
    return big


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(img, colour, k):
    return img + (np.asarray(colour, dtype=np.float32) - img) * k[..., None]


def strokes(img, colours, count, length, width, where, seed, lean=None):
    """Short brush strokes, kept to where the mask is over a half."""
    r = random.Random(seed)
    pic_ = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))
    d = ImageDraw.Draw(pic_, "RGBA")
    done = 0
    while done < count:
        x, y = r.uniform(0, S - 1), r.uniform(0, S - 1)
        done += 1
        if where[int(y), int(x)] < 0.5:
            continue
        a = r.uniform(0, 3.1416) if lean is None else lean + r.gauss(0, 0.35)
        n = r.uniform(*length) / 2
        dx, dy = np.cos(a) * n, np.sin(a) * n
        d.line((x - dx, y - dy, x + dx, y + dy), fill=(*r.choice(colours), r.randrange(70, 150)), width=r.choice(width))
    return np.asarray(pic_, dtype=np.float32)


def ground():
    axis = (np.arange(S, dtype=np.float32) + 0.5) / PX - 6
    x, y = np.meshgrid(axis, -axis)
    broad, mid, fine, grit = noise(7, 1), noise(26, 2), noise(110, 3), noise(420, 4)

    # Grass everywhere first: broad warm and cool patches, then thousands of short strokes.
    img = np.empty((S, S, 3), dtype=np.float32)
    img[:] = (104, 128, 58)
    img = mix(img, (136, 146, 70), step(-0.1, 0.8, broad + 0.4 * mid) * 0.75)
    img = mix(img, (78, 108, 50), step(0.0, 0.9, -broad + 0.5 * mid) * 0.7)
    all_ = np.ones((S, S))
    img = strokes(img, [(84, 112, 48), (122, 142, 66), (146, 154, 82), (92, 122, 54), (70, 98, 44)], 60000, (6, 16), (1, 2, 2, 3), all_, 5)

    soil = {"wheat": (150, 118, 68), "barley": (160, 134, 88), "rows": (98, 70, 48), "carrots": (108, 74, 50),
            "pumpkin": (104, 80, 52), "berries": (112, 82, 54), "yard": (158, 130, 92)}
    for i, crop in enumerate(plan.CROPS):
        if crop not in soil:
            continue
        edge = plan.plot_edge(i, x, y)
        inside = 1 - step(-0.07, 0.07, edge + 0.05 * fine + 0.03 * grit)  # soil crumbles into the grass
        earth = np.empty_like(img)
        earth[:] = soil[crop]
        earth *= (1 + 0.10 * mid + 0.07 * fine + 0.10 * grit)[..., None]
        if crop in plan.PITCH and crop != "pumpkin":  # furrows, damp and dark between the rows
            across, _ = plan.to_rows(i, x, y)
            wave = np.cos(2 * np.pi * across / plan.PITCH[crop])  # 1 on a row
            deep = 0.10 if crop in ("wheat", "barley") else 0.2
            earth *= (1 + deep * wave + 0.05 * wave * fine)[..., None]
        if crop == "yard":  # trodden paler from the lane to the door, worn grass coming through
            earth = mix(earth, (182, 156, 114), step(-0.1, 0.7, mid + 0.3 * fine) * 0.5)
            earth = mix(earth, (120, 128, 66), step(0.25, 0.8, broad + mid + 0.4 * fine) * 0.55)
        img = img * (1 - inside[..., None]) + earth * inside[..., None]
        if crop in ("wheat", "barley"):  # cut straw lying about
            golds = [(206, 170, 96), (188, 150, 80), (222, 190, 120)] if crop == "wheat" else [(214, 196, 146), (196, 176, 124), (228, 214, 170)]
            img = strokes(img, golds, 60000, (5, 14), (1, 1, 2), inside, 20 + i, lean=-(np.pi / 2 + plan.TURN[i]))
        elif crop == "berries":  # straw tucked under the plants
            row = inside * (np.cos(2 * np.pi * across / plan.PITCH[crop]) > -0.2)
            img = strokes(img, [(196, 166, 102), (178, 146, 86), (208, 182, 122)], 60000, (5, 13), (1, 1, 2), row, 20 + i)
        elif crop == "yard":
            img = strokes(img, [(206, 178, 112), (136, 108, 74)], 9000, (4, 12), (1, 1, 2), inside, 20 + i)

    # The lanes along the west and south edges: two worn ruts with grass between.
    lane = np.maximum(1 - step(0.16, 0.3, abs(x + 5.78 + 0.05 * np.sin(1.4 * y))), 1 - step(0.16, 0.3, abs(y + 5.8 + 0.04 * np.sin(1.7 * x))))
    img = mix(img, (150, 122, 84), lane * step(-0.7, 0.3, mid + 0.6 * fine) * 0.8)

    # The canals: damp mud down the bank, then a bed that darkens away from the shore.
    c = plan.canal_dist(x, y) + 0.03 * fine
    img = mix(img, (92, 76, 52), (1 - step(plan.HW + 0.0, plan.HW + 0.13, c)) * 0.85)
    img = mix(img, (62, 78, 66), 1 - step(plan.HW - 0.12, plan.HW, c))
    out = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))
    out.save(OUT / "ground.png")


if not os.environ.get("GROUND_ONLY"):
    tiles_and_marks()
ground()
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
