"""Make the rust wastes textures.

    python3 -I art/lands/rust_wastes/scripts/rust_wastes_textures.py   (needs Pillow)

rust*.png (the pipes) and gear*.png (the gear ring) are cut from the approved piece pictures
(Z-Image-Turbo, in ComfyUI's output folder, xoria/rust_wastes/). wall.png comes from the wall
picture, sand.png from the sand picture, and ground.png is painted here: nine fields of swept
red sand edged by pale stone, one picture for the whole 12 m land.
"""
import os, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/rust_wastes"))
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(85)


def pic(name):
    return Image.open(SRC / f"{name}_00001_.png").convert("RGB")


# --- Pipes: top half the pipe's body (u along the pipe, v round it), bottom left the riveted
# flange, bottom right the dark inside of the pipe mouth.
def rust(cross, angle, body, flange, inside):
    c = cross.rotate(angle, resample=Image.BICUBIC)
    out = Image.new("RGB", (1024, 512))
    out.paste(c.crop(body).resize((1024, 256)), (0, 0))
    out.paste(c.crop(flange).rotate(90, expand=True).resize((512, 256)), (0, 256))
    out.paste(c.crop(inside).resize((512, 256)), (512, 256))
    return out


rust_a = rust(pic("rw-piece-cross_s103"), -41, (560, 462, 880, 590), (893, 420, 1015, 605), (25, 450, 110, 590))
# The picture's bare-metal patches catch the game's sun as near white: warm them toward rust.
rust_a = Image.blend(ImageEnhance.Brightness(rust_a).enhance(0.9), Image.new("RGB", rust_a.size, (140, 66, 34)), 0.15)
rust_a.save(OUT / "rust.png")
# Two more looks for the marks: a browner, flakier rust and a darker, older one.
warm = Image.new("RGB", rust_a.size, (150, 70, 36))
Image.blend(ImageEnhance.Brightness(rust_a.transpose(Image.FLIP_LEFT_RIGHT)).enhance(0.95), warm, 0.22).save(OUT / "rust_b.png")
ImageEnhance.Brightness(ImageEnhance.Color(rust_a).enhance(0.75)).enhance(0.78).save(OUT / "rust_c.png")

# --- Gear: the face seen square on (a planar map on the gear's top), and a strip of its rim.
g = pic("rw-piece-ring_s101").crop((130, 70, 910, 900)).resize((1024, 1024))
face = Image.new("RGB", (1024, 1280))
face.paste(g, (0, 0))
face.paste(g.crop((170, 450, 260, 570)).rotate(90, expand=True).resize((1024, 256)), (0, 1024))  # a band of the face, for the sides
face = face.resize((1024, 1024))  # textures stay at 1024 px; the UVs are in fractions
face.save(OUT / "gear.png")
Image.blend(ImageEnhance.Brightness(face).enhance(0.95), Image.new("RGB", face.size, (150, 70, 36)), 0.22).save(OUT / "gear_b.png")
ImageEnhance.Brightness(ImageEnhance.Color(face).enhance(0.75)).enhance(0.78).save(OUT / "gear_c.png")

# --- Wall: a run of pale salvaged stone with riveted rust plates.
# Two courses from the top of the picture and two from the foot, leaving out a carving
# that looked too modern.
wall = pic("rw-piece-wall_s101")
courses = Image.new("RGB", (850, 520))
courses.paste(wall.crop((0, 236, 850, 516)), (0, 0))
courses.paste(wall.crop((0, 626, 850, 866)), (0, 280))
ImageEnhance.Color(ImageEnhance.Brightness(courses).enhance(0.84)).enhance(1.15).resize((1024, 512)).save(OUT / "wall.png")

# --- Sand: a tile of rippled red sand, for the dunes.
sand = pic(os.environ.get("SAND", "rw-piece-sand_s101")).resize((1024, 1024))
sand.save(OUT / "sand.png")

# --- Ground: the 12 m land seen from above. Rippled sand everywhere, a soft paler square
# swept smooth for each field, pale flagstones on the lanes.
S, PX = 1536, 128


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


img = Image.new("RGBA", (S, S))
for x in range(0, S, 512):
    for y in range(0, S, 512):
        img.paste(sand.resize((512, 512)).convert("RGBA"), (x, y))
img = blobs(img, [(150, 62, 34), (184, 86, 48), (128, 52, 30)], 200, (60, 180), 40, 90)

# Flagstone lanes, half-buried: pale slabs, sand drifted over many.
d = ImageDraw.Draw(img)
for line in (-6, -2, 2, 6):
    for horiz in (True, False):
        t = -6.0
        while t < 6:
            w = rng.uniform(0.35, 0.7)
            off = rng.uniform(-0.25, 0.25)
            g_ = rng.randint(168, 206)
            tint = (g_, g_ - rng.randint(14, 24), g_ - rng.randint(36, 52), 255)
            if rng.random() < 0.8:
                a, b = (m(t) + 3, m(line + off - 0.25) + 3), (m(t + w) - 3, m(line + off + 0.25) - 3)
                if not horiz:
                    a, b = (a[1], a[0]), (b[1], b[0])
                d.rounded_rectangle((*a, *b), radius=6, fill=tint)
            t += w
img = blobs(img, [(176, 80, 44), (160, 70, 40)], 260, (10, 34), 6, 160)  # sand drifted over the slabs

# Fields: no paler patches; the fields are plain sand between the lanes (decision, 14 Dec).
for row in range(0):
    for col in range(3):
        cx, cy = m(-4 + 4 * col), m(-4 + 4 * row)
        half = 1.62 * PX
        box = (cx - half, cy - half, cx + half, cy + half)
        f = Image.new("RGBA", (S, S), (196, 98, 56, 255))
        f = blobs(f, [(204, 108, 62), (186, 90, 52), (212, 120, 72)], 120, (24, 80), 18, 140, box)
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle(box, radius=26, fill=255)
        img.paste(f, (0, 0), mask.filter(ImageFilter.GaussianBlur(5)))

# South, by the leaking pipeline: dark wet earth. East, toward the green: the first grass.
wet = Image.new("L", (S, S), 0)
for _ in range(16):
    x, yy = rng.uniform(0, S), rng.uniform((6 + 4.9) * PX, S)  # image rows run north to south
    r = rng.uniform(50, 130)
    ImageDraw.Draw(wet).ellipse((x - r, yy - r * 0.5, x + r, yy + r * 0.5), fill=150)
img.paste(Image.new("RGBA", (S, S), (96, 54, 36, 255)), (0, 0), wet.filter(ImageFilter.GaussianBlur(30)))
img = blobs(img, [(104, 126, 62), (86, 112, 54), (120, 138, 70)], 160, (8, 22), 4, 170, (m(5.65), 0, S, S))

img = ImageEnhance.Contrast(img.convert("RGB")).enhance(1.04)
img.save(OUT / "ground.png")
print("wrote", sorted(p.name for p in OUT.glob("*.png")))
