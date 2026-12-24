"""Make the textures of the rust wastes' marks.

    python3 -I art/lands/rust_wastes/scripts/rust_wastes_textures.py   (needs Pillow)

rust*.png (the pipes) and gear*.png (the gear ring) are cut from the approved piece pictures
(Z-Image-Turbo, in ComfyUI's output folder, xoria/rust_wastes/), and sand.png, the sand drifted
against them, from the sand picture. These are for the marks; rust_wastes_paint.py paints the land's.
"""
import os
from pathlib import Path
from PIL import Image, ImageEnhance

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/rust_wastes"))
OUT.mkdir(parents=True, exist_ok=True)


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

# --- Sand: a tile of rippled red sand, drifted against the marks.
sand = pic(os.environ.get("SAND", "rw-piece-sand_s101")).resize((1024, 1024))
sand.save(OUT / "sand.png")
print("wrote the marks' textures")
