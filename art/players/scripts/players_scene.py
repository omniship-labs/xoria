#!/usr/bin/env python3
"""Cut the approved player pictures from their skies and lay them over the empty-sky board.
Usage: players_scene.py BOARD IXEN OLU MIRROW OUTDIR   (needs numpy, scipy, Pillow)"""
import sys, numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

def cut(path, mode):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(float)
    mx, mn = a.max(2), a.min(2)
    sat = (mx - mn) / np.maximum(mx, 1)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if mode == "blue":
        m = (sat > .36) & (b > r)
    elif mode == "amber":
        m = (sat > .42) & (r > b)
    else:  # grey cloud on a gradient sky: compare each row with its left and right edges
        sky = (a[:, :60].mean(1) + a[:, -60:].mean(1)) / 2
        m = np.abs(a - sky[:, None, :]).sum(2) > 45
        box = np.zeros_like(m); box[140:600, 185:840] = True
        m &= box
    m = ndimage.binary_opening(m, iterations=2)
    lab, n = ndimage.label(m)
    size = ndimage.sum(m, lab, range(1, n + 1))
    m = ndimage.binary_fill_holes(lab == 1 + int(np.argmax(size)))
    alpha = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.5))
    im.putalpha(alpha)
    return im.crop(alpha.getbbox())

board, ixen, olu, mirrow, out = sys.argv[1:6]
ix, ol, mi = cut(ixen, "blue"), cut(olu, "amber"), cut(mirrow, "grey")

def place(canvas, im, height, cx, top):
    s = height / im.height
    im = im.resize((round(im.width * s), height), Image.LANCZOS)
    canvas.alpha_composite(im, (round(cx - im.width / 2), top))

for name, right, h, cx, top in [("vs-computer", ol, 400, 1130, 25), ("vs-mirrow", mi, 260, 1110, 70)]:
    c = Image.open(board).convert("RGBA")
    place(c, ix, 400, 215, 25)
    place(c, right, h, cx, top)
    c.convert("RGB").save(f"{out}/{name}.jpg", quality=88)
