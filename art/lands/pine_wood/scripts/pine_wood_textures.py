"""Make the pine wood's three small textures from MJ's approved pictures.

    python -I art/lands/pine_wood/scripts/pine_wood_textures.py ~/dev/ComfyUI/output/xoria/pine_wood
    (a Python with Pillow and numpy, such as mac-model-kit's trellis venv)

Writes art/lands/pine_wood/textures/. needles: the branch picture, cut out,
stem up. bark: the grain of the trunk picture, light so vertex colours tint it. clearing and
path: the two approved ground pictures.
"""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

pics = sys.argv[1]
repo = next(p for p in map(str, __import__("pathlib").Path(__file__).resolve().parents) if os.path.exists(os.path.join(p, "project.godot")))
out = os.path.join(repo, "art/lands/pine_wood/textures")


def picture(name):
    return Image.open(sorted(glob.glob(os.path.join(pics, name + "_0*.png")))[-1]).convert("RGB")


def cut(im, t=240):
    mask = im.convert("L").point(lambda v: 0 if v >= t else 255).filter(ImageFilter.MedianFilter(3))
    im = im.convert("RGBA")
    im.putalpha(mask)
    return im


# Needles: stem at the top (it points to the top right in the picture), cropped off just above.
b = cut(picture("pw-part-branch_s101"))
b = b.crop(b.getchannel("A").getbbox()).rotate(45, expand=True, resample=Image.BICUBIC)
b = b.crop(b.getchannel("A").getbbox())
b = b.crop((0, int(b.height * 0.14), b.width, b.height))
side = max(b.size)
sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
sq.paste(b, ((side - b.width) // 2, 0))
sq = sq.resize((512, 512), Image.LANCZOS)
alpha = sq.getchannel("A").point(lambda v: 255 if v > 140 else 0)
# Needle green under the clear parts, so no white bleeds into the edges when the texture shrinks.
needles = Image.new("RGB", sq.size, (58, 84, 38))
needles.paste(sq.convert("RGB"), (0, 0), alpha)
needles.putalpha(alpha)
needles.save(os.path.join(out, "needles.png"))

# Bark: a column of the trunk picture, mirrored so it wraps.
t = picture("pw-part-trunk_s102")
a = np.asarray(t.convert("L")) < 240
h, w = a.shape
y0, y1 = int(h * 0.70), int(h * 0.86)
solid = a[y0:y1].all(axis=0)
runs, start = [], None
for x, on in enumerate(list(solid) + [False]):
    if on and start is None:
        start = x
    elif not on and start is not None:
        runs.append((x - start, start, x))
        start = None
_, x0, x1 = max(runs)
g = np.asarray(ImageOps.grayscale(t.crop((x0, y0, x1, y1))), float)
g = np.clip(205 + (g - g.mean()) * 1.4, 60, 255).astype(np.uint8)
g = Image.fromarray(g)
bark = Image.new("L", (g.width * 2, g.height))
bark.paste(g, (0, 0))
bark.paste(ImageOps.mirror(g), (g.width, 0))
bark.convert("RGB").resize((256, 256), Image.LANCZOS).save(os.path.join(out, "bark.png"))

# Ground: 1024 px = 12 m, north up. Fields every 4 m, lanes on the lines at +-2 and +-6 m.
S = 1024
ppm = S / 12


# The land: the two approved ground pictures, kept sharp and in their own colours.
# clearing: one whole field (4 m). path: one stretch of path, needle litter cut ragged at both sides.
picture("pw-tex-clearing_s103").resize((1024, 1024), Image.LANCZOS).save(os.path.join(out, "clearing.png"))
path = np.asarray(picture("pw-tex-path_s103").resize((512, 512), Image.LANCZOS), float)
u = np.linspace(0, 1, 512)[None, :].repeat(512, 0)
wob = np.asarray(Image.fromarray((np.random.default_rng(5).random((34, 34)) * 255).astype(np.uint8)).resize((544, 544), Image.BICUBIC), float)[:512, :512] / 255 - 0.5
side = np.minimum(u, 1 - u) + wob * 0.12
needle = (path[..., 0] - path[..., 2] > 75) & (path[..., 0] > 140)  # the orange needles
solid = (side > 0.11 + wob * 0.22) | (needle & (side > 0.008))
trail = Image.fromarray(np.where(solid[..., None], path, (158, 120, 92)).astype(np.uint8)).convert("RGBA")
trail.putalpha(Image.fromarray(np.where(solid, 255, 0).astype(np.uint8)))
trail.save(os.path.join(out, "path.png"))

# The grid the other way round: dirt fields ringed with fallen needles, mossy ways between.
u = np.linspace(0, 1, 1024)
gx, gy = np.meshgrid(u, u)
ground = picture("pw-tex-path_s103")
w, h = ground.size
dirt = ground.crop((int(w * 0.34), int(h * 0.36), int(w * 0.72), int(h * 0.74))).resize((512, 512), Image.LANCZOS)
field = Image.new("RGB", (1024, 1024))
for x, y, flip in ((0, 0, None), (512, 0, Image.FLIP_LEFT_RIGHT), (0, 512, Image.FLIP_TOP_BOTTOM), (512, 512, Image.ROTATE_180)):
    field.paste(dirt if flip is None else dirt.transpose(flip), (x, y))
litter = ground.crop((0, 0, int(w * 0.24), h)).resize((180, 1024), Image.LANCZOS)  # the needles at one side
band = np.asarray(litter, float)
needles_ = (band[..., 0] - band[..., 2] > 70) & (band[..., 0] > 130)
mask = Image.fromarray(np.where(needles_, 255, 0).astype(np.uint8))
for turn in (0, 90, 180, 270):
    layer, alpha = Image.new("RGB", (1024, 1024)), Image.new("L", (1024, 1024), 0)
    layer.paste(litter, (95, 0))
    alpha.paste(mask, (95, 0))
    field.paste(layer.rotate(turn), (0, 0), alpha.rotate(turn))
field.save(os.path.join(out, "dirtfield.png"))
moss = np.asarray(picture("pw-tex-clearing_s103").resize((1024, 1024), Image.LANCZOS).crop((256, 256, 768, 768)), float)
u = np.linspace(0, 1, 512)[None, :].repeat(512, 0)
side = np.minimum(u, 1 - u) + wob * 0.22
way = Image.fromarray(moss.astype(np.uint8)).convert("RGBA")
way.putalpha(Image.fromarray(np.where(side > 0.13, 255, 0).astype(np.uint8)))
way.save(os.path.join(out, "mossway.png"))

# Fern frond: stem at the bottom of the picture, leaflets getting smaller towards the tip.
F = 4  # drawn large and shrunk, for clean edges
fr = Image.new("RGBA", (256 * F, 512 * F), (86, 128, 48, 0))
d = ImageDraw.Draw(fr)
r = np.random.default_rng(5)
for i in range(17):
    t = i / 17
    y = (500 - 470 * t) * F
    length = (118 * (1 - t) ** 0.8 + 10) * F
    for side in (-1, 1):
        green = np.array([74, 122, 44]) + (np.array([172, 200, 84]) - np.array([74, 122, 44])) * (0.25 + 0.75 * t) * r.uniform(0.75, 1.15)
        col = tuple(int(c) for c in np.clip(green, 0, 255)) + (255,)
        x0, x1, rise = 128 * F, 128 * F + side * length, 34 * F * (1 - t * 0.5)
        d.polygon([(x0, y), (x0 + side * length * 0.45, y - rise - 13 * F), (x1, y - rise), (x0 + side * length * 0.5, y - rise * 0.25 + 6 * F)], fill=col)
d.line([(128 * F, 510 * F), (128 * F, 24 * F)], fill=(98, 108, 46, 255), width=5 * F)
fr.resize((256, 512), Image.LANCZOS).save(os.path.join(out, "fern.png"))
# The logs: bark (with its moss and lichen) and the cut end, straight from the approved log picture.
log = picture("pw-piece-log_s101")
w, h = log.size
box = lambda l, t, r, b: log.crop((int(l * w / 1200), int(t * h / 1200), int(r * w / 1200), int(b * h / 1200)))
side = box(455, 165, 765, 735).resize((384, 512), Image.LANCZOS)
atlas = Image.new("RGB", (1024, 512), (150, 84, 48))
atlas.paste(side, (0, 0))
atlas.paste(ImageOps.mirror(side), (384, 0))  # mirrored, so it wraps round without a join
atlas.paste(box(372, 791, 786, 1108).resize((256, 256), Image.LANCZOS), (768, 0))
atlas.save(os.path.join(out, "log.png"))
# The pine tree itself, from the approved tree picture: four needle fans and the trunk's bark.
tree = picture("pw-piece-pine_s101")
w, h = tree.size
at = lambda x, y: (x * w / 914, y * h / 1200)  # positions measured on a 914 x 1200 view of it
atlas = Image.new("RGBA", (512, 512), (62, 86, 40, 0))
r = np.random.default_rng(11)
yy, xx = (np.mgrid[0:256, 0:256] + 0.5) / 128 - 1
angle, far = np.arctan2(yy, xx), np.hypot(xx, yy)
for i, (cx, cy) in enumerate(((282, 718), (366, 488), (596, 598), (440, 232))):
    crop = tree.crop((*map(int, at(cx - 70, cy - 70)), *map(int, at(cx + 70, cy + 70)))).resize((256, 256), Image.LANCZOS)
    rgb = np.asarray(crop, float)
    solid = (rgb.min(axis=2) < 205)  # not the white paper
    spikes = np.where(np.arange(90) % 2, r.uniform(0.85, 1.0, 90), r.uniform(0.45, 0.65, 90))  # needle tips
    edge = np.interp(angle, np.linspace(-np.pi, np.pi, 91), np.r_[spikes, spikes[0]])
    alpha = np.where(solid & (far < edge), 255, 0).astype(np.uint8)
    colour = np.where(alpha[..., None] > 0, np.minimum(rgb * (1.2, 1.28, 1.12), 255), (80, 112, 50)).astype(np.uint8)
    fan = Image.fromarray(colour).convert("RGBA")
    fan.putalpha(Image.fromarray(alpha))
    atlas.paste(fan, ((i % 2) * 256, (i // 2) * 256))
atlas.save(os.path.join(out, "tufts.png"))
# Trunk: each row of the bare trunk stretched to one width, grey and knotty below, orange above.
trunk = np.asarray(tree.crop((*map(int, at(410, 855)), *map(int, at(520, 1092)))), float)
rows = []
for row in trunk:
    on = np.flatnonzero(row.min(axis=1) < 215)
    mid = row.shape[1] // 2
    runs = np.split(on, np.flatnonzero(np.diff(on) > 2) + 1)
    run = max(runs, key=len) if len(on) else np.arange(mid - 10, mid + 10)
    lo, hi = run[0] + len(run) // 10, run[-1] - len(run) // 10
    rows.append(np.stack([np.interp(np.linspace(lo, hi, 128), np.arange(row.shape[0]), row[:, c]) for c in range(3)], 1))
Image.fromarray(np.array(rows).astype(np.uint8)).resize((128, 512), Image.LANCZOS).save(os.path.join(out, "pinetrunk.png"))
# The ring's rounds, from the approved round picture: its sides unrolled flat, and its cut top.
stump = np.asarray(picture("pw-piece-round_s102"), float)
k = stump.shape[1] / 1200  # positions measured on a 1200 x 1200 view of it
theta = np.linspace(-1.25, 1.25, 384)[None, :]
down = np.linspace(0, 1, 512)[:, None]
x = (600 + (330 + 20 * down ** 3) * np.sin(theta)) * k  # the foot flares a little
y = (356 + 172 * np.cos(theta) + 505 * down) * k
side = Image.fromarray(stump[np.clip(y, 0, stump.shape[0] - 1).astype(int), np.clip(x, 0, stump.shape[1] - 1).astype(int)].astype(np.uint8))
atlas = Image.new("RGB", (1024, 512), (150, 84, 48))
atlas.paste(side, (0, 0))
atlas.paste(ImageOps.mirror(side), (384, 0))
top = Image.fromarray(stump.astype(np.uint8)).crop((int(262 * k), int(180 * k), int(938 * k), int(520 * k)))
atlas.paste(top.resize((256, 256), Image.LANCZOS), (768, 0))  # the tilted top, made round again
atlas.save(os.path.join(out, "round.png"))
print("textures written to", out)
