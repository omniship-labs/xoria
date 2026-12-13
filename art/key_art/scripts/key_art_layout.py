#!/usr/bin/env python3
"""Draw the flat 3x3 layout sketch used as the start picture for the key art (needs Pillow).
Usage: key_art_layout.py OUT.png"""
import sys, math, random
from PIL import Image, ImageDraw, ImageFilter
random.seed(3)
W, H = 1344, 768
im = Image.new("RGB", (W, H))
d = ImageDraw.Draw(im)
for y in range(H):
    t = y / H
    d.line([(0, y), (W, y)], fill=(int(140 + 90*t), int(170 + 55*t), int(195 + 25*t)))
def cloud(x, y, r, c):
    for dx, dy, k in [(0, 0, 1), (-r*.8, r*.3, .7), (r*.8, r*.3, .7), (-r*.35, -r*.45, .65), (r*.4, -r*.4, .6)]:
        d.ellipse([x+dx-r*k, y+dy-r*k, x+dx+r*k, y+dy+r*k], fill=c)
ys = [295, 372, 466, 585]
def lx(y): return 385 + (y-295) * (130-385) / 290
def rx(y): return 959 + (y-295) * (1214-959) / 290
def pt(u, v):  # u,v in 0..3 across and down the board
    i = min(int(v), 2); y = ys[i] + (ys[i+1]-ys[i]) * (v-i)
    return (lx(y) + (rx(y)-lx(y)) * u/3, y)
# cliffs under the island
edge = [pt(u/2, 3) for u in range(7)]
under = [(x + random.randint(-20, 20), y + 90 + random.randint(0, 80) - abs(i-3)*8) for i, (x, y) in enumerate(edge)]
d.polygon([pt(0, 0), pt(0, 3)] + under + [pt(3, 3), pt(3, 0)], fill=(128, 94, 68))
for x, y in edge[1:6:2]:
    d.line([(x, y), (x+4, y+150)], fill=(170, 215, 232), width=16)
colors = [["#4f7a52", "#eef2f5", "#8d9a94"], ["#b5603c", "#8fbf68", "#45b3bd"], ["#e9a6bb", "#d8862f", "#8f74b8"]]
for r in range(3):
    for c in range(3):
        d.polygon([pt(c, r), pt(c+1, r), pt(c+1, r+1), pt(c, r+1)], fill=colors[r][c])
for k in range(4):
    d.line([pt(k, v/10) for v in range(31)], fill="#d9bd8a", width=9)
    d.line([pt(0, k), pt(3, k)], fill="#d9bd8a", width=9)
def tree(p, h, c):
    x, y = p
    d.polygon([(x-h*.3, y), (x, y-h), (x+h*.3, y)], fill=c)
for _ in range(14): tree(pt(random.uniform(.1, .9), random.uniform(.25, .8)), 46, "#27503a")
x, y = pt(1.5, .45); d.pieslice([x-32, y-28, x+32, y+28], 180, 360, fill="#b9d8ea")
x, y = pt(2.55, .55); d.polygon([(x-45, y), (x-30, y-80), (x+30, y-80), (x+45, y)], fill="#6f7276"); d.rectangle([x-8, y-80, x+8, y], fill="#cfe8f2")
x, y = pt(.5, 1.6); d.polygon([(x-18, y), (x, y-85), (x+18, y)], fill="#4a3a34")
for u, v in [(1.25, 1.4), (1.7, 1.3), (1.55, 1.75)]:
    x, y = pt(u, v); d.rectangle([x-18, y-18, x+18, y], fill="#f4f0e6"); d.polygon([(x-23, y-18), (x, y-40), (x+23, y-18)], fill="#a5483a")
x, y = pt(2.5, 1.6); d.polygon([(x-36, y-8), (x+36, y-8), (x+22, y+8), (x-22, y+8)], fill="#6b4630"); d.polygon([(x, y-70), (x+32, y-14), (x, y-14)], fill="#d9574a")
for _ in range(11):
    x, y = pt(random.uniform(.12, .88), random.uniform(2.3, 2.85)); d.ellipse([x-20, y-24, x+20, y+10], fill="#f2bfd0")
for _ in range(9):
    x, y = pt(random.uniform(1.12, 1.88), random.uniform(2.25, 2.8)); d.ellipse([x-22, y-40, x+22, y+4], fill=random.choice(["#c4501f", "#e3961f", "#a83a24"]))
for a in range(0, 360, 36):
    x, y = pt(2.5 + .32*math.cos(math.radians(a)), 2.55 + .3*math.sin(math.radians(a))); d.rectangle([x-9, y-24, x+9, y], fill="#c9c2b4")
# two round friendly giants, each with one hand pressing a field
for side, body, hand in [(-1, "#8fc3e8", pt(.75, .55)), (1, "#f5cd7a", pt(2.1, .7))]:
    cx = 672 + side*450
    cloud(cx, 245, 105, body)
    d.ellipse([cx-82, 55, cx+82, 215], fill=body)
    for e in (-30, 30): d.ellipse([cx+e-13, 118, cx+e+13, 148], fill="#2b2f45"); d.ellipse([cx+e-5, 122, cx+e+2, 130], fill="white")
    d.arc([cx-28, 140, cx+28, 180], 20, 160, fill="#2b2f45", width=6)
    d.line([(cx - side*50, 230), hand], fill=body, width=48)
    d.ellipse([hand[0]-42, hand[1]-26, hand[0]+42, hand[1]+24], fill=body)
# small storm cloud with one blue and one amber eye
cloud(130, 110, 42, "#565c6e")
d.ellipse([108, 102, 128, 122], fill="#4aa8ff"); d.ellipse([136, 102, 156, 122], fill="#ffb03a")
for x, y, r in [(60, 650, 90), (300, 720, 80), (1060, 710, 90), (1290, 620, 100), (690, 770, 70)]:
    cloud(x, y, r, "#e8e6e4")
im.filter(ImageFilter.GaussianBlur(1.5)).save(sys.argv[1])
