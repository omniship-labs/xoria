"""Make the falling water's patterns from code: assets/art/water/water_patterns.png.

    python3 art/water/scripts/water_textures.py

One tiling picture that is read as numbers, not colours:
    red    thin threads of water, long down the fall (v) and fine across it (u)
    green  clumps: the pulses a fall breaks into, pointed at their leading end
    blue   foam: a lace of bubbles

Everything is drawn from a fixed random seed, so the picture is the project's own and comes
out the same every time.
"""
import os

import numpy as np
from PIL import Image

SIZE = 256
rng = np.random.default_rng(531)
repo = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
freq = np.fft.fftfreq(SIZE) * SIZE
FU, FV = np.meshgrid(freq, freq)


def noise(across, down, falloff=1.6):
    """Tiling noise with about `across` by `down` features in the tile, flattened to 0..1."""
    r = np.hypot(FU / across, FV / down)
    band = r ** 2 * np.exp(-(r ** falloff))
    grain = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * band).real
    rank = grain.ravel().argsort().argsort().reshape(SIZE, SIZE)  # every level as common as the next
    return rank / (SIZE * SIZE - 1)


def cells(count):
    """Distance to the nearest wall between tiling bubbles: bright at the walls."""
    points = rng.random((count, 2)) * SIZE
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    near = np.full((2, SIZE, SIZE), 1e9)
    for px, py in points:
        dx = np.abs(x - px)
        dy = np.abs(y - py)
        d = np.hypot(np.minimum(dx, SIZE - dx), np.minimum(dy, SIZE - dy))
        near[1] = np.where(d < near[0], near[0], np.minimum(near[1], d))
        near[0] = np.minimum(near[0], d)
    wall = near[1] - near[0]
    return np.clip(1 - wall / np.percentile(wall, 70), 0, 1)


threads = 0.6 * noise(26, 3) + 0.4 * noise(60, 6)
clumps = 0.65 * noise(7, 5) + 0.35 * noise(16, 9)
v = np.arange(SIZE)[:, None]
u = np.arange(SIZE)
bend = np.rint(6 * np.sin(2 * np.pi * u / SIZE * 9) + 4 * np.sin(2 * np.pi * u / SIZE * 4 + 1)).astype(int)
clumps = clumps[(v + bend) % SIZE, u]  # the ragged, arrow-headed front of each pulse
foam = np.clip(0.55 * cells(90) + 0.45 * cells(320), 0, 1) * (0.45 + 0.55 * noise(6, 6))


def full(a):
    a = a - a.min()
    return np.uint8(np.rint(255 * a / a.max()))


out = os.path.join(repo, "assets/art/water/water_patterns.png")
os.makedirs(os.path.dirname(out), exist_ok=True)
Image.fromarray(np.dstack([full(threads), full(clumps), full(foam)])).save(out)
