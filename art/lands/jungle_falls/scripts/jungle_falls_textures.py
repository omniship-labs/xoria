"""Make the jungle falls textures.

    python3 -I art/lands/jungle_falls/scripts/jungle_falls_textures.py   (needs Pillow and numpy)

Cut from the piece pictures (Z-Image-Turbo, in ComfyUI's output folder, xoria/jungle_falls/):
stone.png (the platforms' mossy tops), wall.png (their sides: the rock picture with block joints
drawn on), floor.png (the jungle floor past the south edge), rock.png (the mountain), bark.png,
leaf.png, palm.png and fern.png (cut out of their white ground and stood upright, base at the
bottom, for the leaf cards), fall.png (cut from the picked concept, jf-concept-ruins_s103), and the
marks' pictures. ground.png is painted here: the 12 m land seen from above, jungle floor, lanes of
trodden earth round the platforms, the river bed, the pool and its overflow.
"""
import math, os, random, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(__file__).resolve().parents[1] / "paintings/pieces"  # the Z-Image-Turbo pieces, as saved from ComfyUI
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(88)
sys.path.insert(0, str(Path(__file__).resolve().parent))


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
    """A leaf on white: the white made clear, the leaf turned to stand upright, cropped and sized."""
    im = pic(name)
    a = np.asarray(im).astype(int)
    solid = (a.min(axis=2) < 225) | (a.max(axis=2) - a.min(axis=2) > 28)
    mask = Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    ys, xs = np.nonzero(np.asarray(mask))
    cx, cy = xs.mean(), ys.mean()
    cov = np.cov(np.stack([xs - cx, ys - cy]))
    vals, vecs = np.linalg.eigh(cov)
    major = vecs[:, 1]
    angle = math.degrees(math.atan2(major[1], major[0]))
    rgba = im.convert("RGBA")
    rgba.putalpha(mask)
    up = rgba.rotate(angle + 90, resample=Image.BICUBIC, expand=True)
    box = up.getbbox()
    up = up.crop(box)
    # base at the bottom: the end with less leaf (the stalk) goes down
    al = np.asarray(up)[..., 3] > 0
    half = al.shape[0] // 2
    if al[:half].sum() < al[half:].sum():
        up = up.transpose(Image.FLIP_TOP_BOTTOM)
    return up.resize((w, h), Image.LANCZOS)


# --- Plants: leaf, palm frond, fern.
for name, src in (("leaf", "jf-piece-leaf_s101"), ("palm", "jf-piece-palm_s101"), ("fern", "jf-piece-fern_s101")):
    cutout(src).save(OUT / f"{name}.png")

# --- Tiles: platform tops, jungle floor, lane earth, mountain rock, bark.
stone = tile(ImageEnhance.Brightness(ImageEnhance.Color(pic("jf-piece-stone_s101")).enhance(0.9)).enhance(0.8), 1024)
stone.save(OUT / "stone.png")
floor = tile(ImageEnhance.Brightness(pic("jf-piece-floor_s101")).enhance(0.95), 1024)
floor.save(OUT / "floor.png")
lane = tile(pic("jf-piece-lane_s101").crop((260, 260, 764, 764)), 1024)  # the middle, clear of the big root
rock = tile(pic("jf-piece-rock_s101"), 1024)
rock.save(OUT / "rock.png")
pic("jf-piece-bark_s101").crop((300, 0, 760, 1024)).resize((512, 1024)).save(OUT / "bark.png")

# --- Walls: the rock picture, paler and greyer, with courses of cut blocks drawn on.
wall = ImageEnhance.Color(rock).enhance(0.55).resize((1024, 1024))
wall = ImageEnhance.Brightness(wall).enhance(1.15)
d = ImageDraw.Draw(wall)
course = 1024 // 6
for k in range(7):
    y = k * course + rng.randint(-4, 4)
    d.line((0, y, 1024, y), fill=(58, 56, 50), width=7)
    off = (k % 2) * 110
    for x in range(off, 1024 + 220, 220):
        xx = x + rng.randint(-14, 14)
        d.line((xx, y, xx + rng.randint(-5, 5), y + course), fill=(62, 60, 54), width=6)
moss = Image.new("L", wall.size, 0)
md = ImageDraw.Draw(moss)
for _ in range(40):  # moss creeping down from the top and in the joints
    x, y = rng.uniform(0, 1024), rng.uniform(0, 1024) ** 1.3 / 1024 ** 0.3
    r = rng.uniform(20, 70)
    md.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=170)
wall.paste(Image.new("RGB", wall.size, (78, 110, 48)), (0, 0), moss.filter(ImageFilter.GaussianBlur(14)))
wall.filter(ImageFilter.SMOOTH).save(OUT / "wall.png")

# --- Fall: cut from the picked concept.
concept = Image.open(Path(__file__).resolve().parents[1] / "paintings/concepts/jf-concept-ruins_s103.jpg").convert("RGB")
fall = concept.crop((653, 160, 671, 440)).resize((128, 512), Image.LANCZOS)
ImageEnhance.Brightness(ImageEnhance.Color(fall).enhance(0.6)).enhance(1.25).save(OUT / "fall.png")

# --- Ground: the 12 m land seen from above. Row 0 is the north edge.
from jungle_falls_land_layout import LANES_X, LANES_Y, PR, PX, PY, RHALF, SOUTH_LANE, SPILL, river_x  # noqa: E402

S, PXM = 1536, 128


def m(v):
    return (v + 6) * PXM


def row(y):
    return (6 - y) * PXM


img = Image.new("RGB", (S, S))
for x in range(0, S, 512):
    for y in range(0, S, 512):
        img.paste(floor.resize((512, 512)), (x, y))
# lanes: trodden earth between the platforms, along the south and down the east bank
lanes = Image.new("L", (S, S), 0)
ld = ImageDraw.Draw(lanes)
W = int(0.62 * PXM)
for lx in LANES_X:
    ld.line((m(lx), 0, m(lx), row(SOUTH_LANE)), fill=255, width=W)
for ly in LANES_Y + (SOUTH_LANE,):
    ld.line((0, row(ly), m(3.7 if ly == SOUTH_LANE else 4.45), row(ly)), fill=255, width=W)
ld.line((m(4.45), 0, m(4.45), row(PY + PR)), fill=255, width=int(0.5 * PXM))
lane_layer = Image.new("RGB", (S, S))
for x in range(0, S, 512):
    for y in range(0, S, 512):
        lane_layer.paste(lane.resize((512, 512)), (x, y))
img.paste(lane_layer, (0, 0), lanes.filter(ImageFilter.GaussianBlur(10)))
# the river bed and the pool: dark wet stones and sand
bed = Image.new("L", (S, S), 0)
bd = ImageDraw.Draw(bed)
for k in range(S):
    y = 6 - k / PXM
    if y < PY:
        continue
    x = river_x(y)
    bd.line((m(x) - (RHALF + 0.2) * PXM, k, m(x) + (RHALF + 0.2) * PXM, k), fill=255)
bd.line([(m(x), row(y)) for x, y in SPILL], fill=255, width=int(0.5 * PXM))
bd.ellipse((m(PX - PR * 1.35), row(PY + PR * 1.2), m(PX + PR * 1.35), row(PY - PR * 1.2)), fill=255)
img.paste(Image.new("RGB", (S, S), (64, 74, 60)), (0, 0), bed.filter(ImageFilter.GaussianBlur(8)))
# fallen leaves and red petals scattered on the floor
dots = ImageDraw.Draw(img)
for _ in range(2500):
    x, y = rng.uniform(0, S), rng.uniform(0, S)
    r = rng.uniform(2, 5)
    c = rng.choice(((132, 104, 50), (160, 128, 60), (96, 120, 50), (190, 70, 46)))
    dots.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=c)
img.save(OUT / "ground.png")

# --- Marks: pictures for the cross and ring, straight from above, in three looks.
MARKS = os.environ.get("MARKS")  # e.g. "cross-columns,ring-stone", once the marks are picked
if MARKS:
    cross_src, ring_src = MARKS.split(",")
    for v, cs, rs, flip, shade in (("", "s103", "s101", False, 1.0), ("_b", "s101", "s103", False, 1.0),
                                   ("_c", "s103", "s101", True, 0.9)):
        for name, src in (("cross", f"jf-piece-{cross_src}_{cs}"), ("ring", f"jf-piece-{ring_src}_{rs}")):
            im = pic(src)
            if flip:
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            ImageEnhance.Brightness(im).enhance(shade).resize((1024, 1024)).save(OUT / f"{name}{v}.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
