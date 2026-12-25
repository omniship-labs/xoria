"""The rock's close detail: assets/art/island/rock_detail.png, one tiling picture read as numbers.

    python art/island/scripts/detail_texture.py

    red, green  how the surface leans, sideways and up (0.5 is flat)
    blue        lighter and darker chisel strokes (0.5 leaves the colour alone)

It covers 1.6 m of cliff, so the rock stays crisp when the drone hovers right in front of it.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

SIZE = 512
rng = np.random.default_rng(16)
y, x = np.mgrid[0:SIZE, 0:SIZE] / SIZE
freq = np.fft.fftfreq(SIZE) * SIZE
FU, FV = np.meshgrid(freq, freq)


def noise(across, down):
    r = np.hypot(FU / across, FV / down)
    g = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * r ** 2 * np.exp(-r ** 1.6)).real
    return g / g.std()


def facets(count, much):
    """Small broken planes, tiling: their height and how near each point is to a crack."""
    at = rng.random((count, 2))
    tile = np.concatenate([at + (i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)])
    px, py = (x + 0.008 * noise(9, 9)) % 1, (y + 0.008 * noise(9, 9)) % 1
    d, i = cKDTree(tile).query(np.stack([px, py], -1).reshape(-1, 2), k=2)
    lean, off = rng.uniform(-1, 1, (count, 2)), rng.uniform(-0.5, 0.5, count)
    own = i[:, 0] % count
    away = np.stack([px, py], -1).reshape(-1, 2) - tile[i[:, 0]]
    size = count ** -0.5
    h = off[own] * 0.3 + (away * lean[own]).sum(1) / size
    return (h * much * size).reshape(SIZE, SIZE), ((d[:, 1] - d[:, 0]) / size).reshape(SIZE, SIZE), rng.random(count)[own].reshape(SIZE, SIZE)


big, big_gap, big_own = facets(26, 0.3)
mid, mid_gap, mid_own = facets(120, 0.32)
tiny, tiny_gap, tiny_own = facets(700, 0.3)
high = big + mid + tiny * 0.7 + 0.0016 * noise(40, 40) + 0.0007 * noise(110, 110)
lean_x = (np.roll(high, -1, 1) - np.roll(high, 1, 1)) * SIZE / 2
lean_y = (np.roll(high, -1, 0) - np.roll(high, 1, 0)) * SIZE / 2
tone = 0.5 + 0.11 * (big_own - 0.5) + 0.1 * (mid_own - 0.5) + 0.06 * (tiny_own - 0.5)
stroke = noise(4, 60) * (noise(5, 5) > 0.35)
tone += 0.05 * np.sign(stroke) * (np.abs(stroke) > 0.7) + 0.018 * noise(90, 90)
worn = np.clip(-(np.roll(high, 2, 0) + np.roll(high, -2, 0) + np.roll(high, 2, 1) + np.roll(high, -2, 1) - 4 * high) * -60, 0, 1)
tone += 0.05 * worn
out = np.stack([0.5 - lean_x * 0.3, 0.5 + lean_y * 0.3, tone], -1)
path = Path(__file__).resolve().parents[3] / "assets/art/island/rock_detail.png"
Image.fromarray(np.uint8(np.rint(np.clip(out, 0, 1) * 255))).save(path)
print("wrote", path)
