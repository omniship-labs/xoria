"""Paint the blossom hills' ground: the 12 m garden seen from above, textures/ground.png.

    python3 art/lands/blossom_hills/scripts/blossom_hills_ground.py   (needs Pillow, numpy and scipy)

Needs only textures/moss.png (from blossom_hills_textures.py); the rest is painted here. Beds of
pale grey gravel raked in fine lines, some round their edge and some across; a few beds of short
grass; moss between them, matching the hills past the edges; the stream's pebbly bank; and fallen
petals, thicker along the lanes. Where things lie comes from blossom_hills_garden.py.
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from blossom_hills_garden import BED, CENTRES, CORNER, GRASS, HALF, HEAD, LANE_X, LANES_Y, stream_x  # noqa: E402

TEX = Path(__file__).resolve().parents[1] / "textures"
S, PX = 1536, 128
rng = np.random.default_rng(87)
x = (np.arange(S, dtype=np.float32) + 0.5) / PX - 6
X, Y = np.meshgrid(x, -x)  # row 0 is the north edge


def soft(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(size):
    n = gaussian_filter(rng.standard_normal((S, S)).astype(np.float32), size)
    return n / n.std()


def over(img, colour, k):
    return img + (np.asarray(colour, np.float32) - img) * k[..., None]


# Moss, laid just as the hills past the edges wear it (2.5 m a tile), so no line shows between them.
moss = np.asarray(Image.open(TEX / "moss.png").convert("RGB"), np.float32)
n = moss.shape[0]
img = moss[((-Y / 2.5) % 1 * n).astype(int) % n, ((X / 2.5) % 1 * n).astype(int) % n]
rim = np.minimum(X + 6, Y + 6)  # calmer inside the garden, the hills' own at the south and west rims
calm = soft(0.0, 0.5, rim) * 0.5
img = over(img, (112, 126, 70), calm)

winds = np.array([stream_x(v) for v in Y[:, 0]], np.float32)[:, None]
from_water = np.hypot(X - winds, np.maximum(0, Y - HEAD) * 1.3)  # metres from the stream's middle

for i, (cx, cy) in enumerate(CENTRES):
    qx, qy = np.abs(X - cx) - (BED - CORNER), np.abs(Y - cy) - (BED - CORNER)
    inside = CORNER - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0)
    inside = np.minimum(inside, from_water - HALF - 0.16)
    edge = inside + 0.012 * noise(5)  # moss creeps a little over the edge
    if i in GRASS:
        lawn = np.array((116, 140, 74), np.float32) + noise(26)[..., None] * (7, 6, 5) + noise(2.2)[..., None] * (6, 7, 4)
        bed = lawn
    else:
        # Lines raked round the bed's edge, and across its middle; on some beds round all the way.
        across = X if i % 2 else Y
        rounds = i % 4 == 0
        ring = 0.13
        turn = np.cos(2 * np.pi * inside / ring)
        lines = turn if rounds else np.where(inside < 3.5 * ring, turn, np.cos(2 * np.pi * across / ring))
        gravel = np.array((150, 141, 124), np.float32) + noise(0.8)[..., None] * 6 + noise(30)[..., None] * 3
        bed = gravel + (lines * 12)[..., None]
    img = over(img, (92, 104, 58), soft(-0.07, 0.0, edge) * 0.55)  # the moss's dark lip
    k = soft(0.0, 0.025, edge)[..., None]
    img = img * (1 - k) + bed * k

# The stream's bank: damp earth and small round pebbles, down under the water.
bank = 1 - soft(HALF + 0.02, HALF + 0.13, from_water + 0.02 * noise(7))
img = over(img, (104, 100, 78), bank * 0.85)
canvas = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
draw = ImageDraw.Draw(canvas)
for _ in range(900):
    y = rng.uniform(-6, HEAD + 0.4)
    px = stream_x(y) + rng.choice((-1, 1)) * rng.uniform(HALF - 0.16, HALF + 0.1)
    r, t = rng.uniform(1.5, 5.0), rng.uniform(-18, 16)
    cx, cy = (px + 6) * PX, (6 - y) * PX
    draw.ellipse((cx - r * 1.2, cy - r + 1, cx + r * 1.2, cy + r + 1), fill=(78, 76, 62))
    draw.ellipse((cx - r * 1.2, cy - r, cx + r * 1.2, cy + r), fill=tuple(int(c + t) for c in (136, 132, 118)))

# Petals: a few everywhere, drifts along the lanes. Painted twice as big and scaled down, so they're soft.
PINKS = [(246, 206, 218), (240, 188, 206), (250, 224, 230), (236, 176, 196)]
layer = Image.new("RGBA", (S * 2, S * 2), (240, 196, 210, 0))
pd = ImageDraw.Draw(layer)


def petal(px, py):
    if abs(px - stream_x(py)) < HALF + 0.05 and py < HEAD + 0.3:
        return  # none on the water's own bed: they'd be pale specks at its edge
    r, a = rng.uniform(4.5, 8.0), rng.uniform(0, np.pi)
    c, s = np.cos(a), np.sin(a)
    cx, cy = (px + 6) * PX * 2, (6 - py) * PX * 2
    pts = [(cx + r * (u * c - v * s), cy + r * (u * s + v * c)) for u, v in ((-1.1, 0), (-0.4, 0.55), (0.6, 0.5), (1.0, 0), (0.6, -0.5), (-0.4, -0.55))]
    pd.polygon(pts, fill=(*PINKS[rng.integers(4)], 235))


for _ in range(900):
    petal(rng.uniform(-6, 6), rng.uniform(-6, 6))
for _ in range(1500):  # drifts gather in patches along the lanes
    t = rng.normal(rng.choice((-5, -3.4, -0.6, 1.4, 3.6, 5.2)), 0.55)
    lane = rng.integers(3)
    off = rng.normal(0, 0.16)
    petal(*((LANE_X + off, t) if lane == 2 else (t, LANES_Y[lane] + off)))
canvas = Image.alpha_composite(canvas.convert("RGBA"), layer.resize((S, S), Image.LANCZOS)).convert("RGB")
canvas.save(TEX / "ground.png")
print("wrote", TEX / "ground.png")
