"""Paint the snowy ridge ground: nine panes of thin ice between snow paths.

    python -I art/lands/snowy_ridge/scripts/snowy_ridge_textures.py   (needs Pillow)

Writes art/lands/snowy_ridge/textures/ground.png, one picture for the whole 12 m land.
Painted here from scratch, following the approved pictures (ice 1).
"""
import math, random
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
S, PX = 1536, 128  # pixels, pixels per metre
rng = random.Random(84)


def m(x):
    return (x + 6) * PX


def blobs(img, colours, count, size, blur, alpha, box=None):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = box or (0, 0, *img.size)
    for _ in range(count):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        rx, ry = rng.uniform(*size), rng.uniform(*size) * 0.6
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=(*rng.choice(colours), alpha))
    return Image.alpha_composite(img, layer.filter(ImageFilter.GaussianBlur(blur)))


def crack(d, start, angle, length, width, colour):
    x, y = start
    for _ in range(int(length / 18)):
        angle += rng.uniform(-0.45, 0.45)
        nx, ny = x + math.cos(angle) * 18, y + math.sin(angle) * 18
        d.line((x, y, nx, ny), fill=colour, width=max(1, int(width)))
        width *= 0.93
        x, y = nx, ny
        if rng.random() < 0.08 and width > 1.5:
            crack(d, (x, y), angle + rng.choice((-1, 1)) * 0.9, length * 0.3, width * 0.6, colour)


# Snow everywhere, soft blue and pink strokes.
img = Image.new("RGBA", (S, S), (178, 190, 210, 255))
img = blobs(img, [(196, 204, 220), (158, 176, 206), (196, 182, 192)], 900, (20, 90), 9, 150)

# Nine panes of thin ice, each a soft uneven rounded square.
for row in range(3):
    for col in range(3):
        cx, cy = m(-4 + 4 * col), m(-4 + 4 * row)
        half = 1.62 * PX
        pts = []
        for i in range(80):
            a = 2 * math.pi * i / 80
            c, s = math.cos(a), math.sin(a)
            r = half / max(abs(c) ** 6 + abs(s) ** 6, 1e-9) ** (1 / 6) + rng.uniform(-7, 7)
            pts.append((cx + c * r, cy + s * r))
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        box = (cx - half, cy - half, cx + half, cy + half)
        ice = Image.new("RGBA", (S, S), (72, 124, 164, 255))
        ice = blobs(ice, [(94, 148, 186), (54, 98, 142), (112, 164, 198)], 60, (40, 130), 22, 130, box)
        ice = blobs(ice, [(160, 200, 224)], 12, (4, 12), 4, 90, box)
        d = ImageDraw.Draw(ice)
        for _ in range(4):
            side = rng.randrange(4)
            t = rng.uniform(-0.8, 0.8) * half
            start = [(cx + t, cy - half), (cx + half, cy + t), (cx + t, cy + half), (cx - half, cy + t)][side]
            crack(d, start, (1.57, 3.14, -1.57, 0)[side] + rng.uniform(-0.6, 0.6), rng.uniform(70, 170), 3.5,
                  (184, 214, 234, 255))
        # The snow bank's shadow along the pane's north and west edges.
        shade = ImageChops.subtract(mask, ImageChops.offset(mask, 14, 16)).filter(ImageFilter.GaussianBlur(5))
        ice.paste(Image.new("RGBA", (S, S), (34, 70, 116, 255)), (0, 0), shade)
        img.paste(ice, (0, 0), mask.filter(ImageFilter.GaussianBlur(1.5)))
        rim = ImageDraw.Draw(img)
        rim.line(pts + pts[:1], fill=(206, 214, 230, 255), width=9, joint="curve")
        for p in pts[::3]:
            r = rng.uniform(6, 15)
            rim.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=rng.choice([(204, 212, 228), (188, 198, 218)]))

# Boot prints and a sled track along each path.
d = ImageDraw.Draw(img)
for line in (-6, -2, 2, 6):
    at = m(max(-5.75, min(5.75, line)))
    for k in range(120):
        t = k * S / 120 + rng.uniform(-4, 4)
        off = at + (9 if k % 2 else -9) + rng.uniform(-3, 3)
        d.ellipse((off - 5, t - 8, off + 5, t + 8), fill=(122, 140, 176, 255))
        d.ellipse((t - 8, off - 5, t + 8, off + 5), fill=(122, 140, 176, 255))

OUT.mkdir(parents=True, exist_ok=True)
img.convert("RGB").save(OUT / "ground.png")
print("wrote", OUT / "ground.png")
