"""One palette for every land (Art bible, Nine flavours).

The concept paintings share a soft, slightly muted palette: olive-gold clearings, dark
teal pines, warm orange bark, blue-grey rock and haze, with a few saturated accents.
Every land script takes its colours from here, so the nine lands read as one painting,
and each land adds only its light flavour (FLAVOUR) on top.

Colours are sRGB 0..255. colour() gives Blender's linear values for vertex colours.
grade() and grade_image() pull any colour or picture onto the shared palette.
Plain Python (no Blender needed), with numpy and Pillow for grade_image().
"""

# Sampled from the approved concept paintings (pine wood s103 first), then evened out.
SHARED = {
    # air and distance
    "haze": (167, 178, 182),
    "mist": (206, 212, 210),
    "sky": (150, 176, 196),
    # greens, darkest to lightest
    "needle_deep": (38, 54, 52),
    "needle": (62, 82, 66),
    "needle_lit": (104, 120, 78),
    "leaf": (92, 112, 64),
    "moss": (106, 120, 70),
    "fern": (78, 100, 58),
    "meadow": (176, 160, 92),
    "meadow_lit": (206, 184, 106),
    # earth and wood
    "earth": (146, 110, 74),
    "path": (164, 130, 84),
    "bark": (126, 78, 50),
    "bark_dark": (64, 46, 36),
    "wood": (138, 100, 64),
    "wood_cut": (198, 164, 116),
    # stone, snow, water
    "rock": (118, 120, 120),
    "rock_shade": (84, 90, 102),
    "rock_lit": (164, 160, 150),
    "snow": (238, 238, 232),
    "snow_shade": (194, 204, 216),
    "water": (92, 132, 146),
    # people: warm skin tones, cloth and paint
    "skin_1": (226, 182, 144),
    "skin_2": (196, 140, 104),
    "skin_3": (150, 98, 70),
    "skin_4": (108, 70, 50),
    "hair_dark": (52, 40, 34),
    "hair_brown": (112, 74, 46),
    "hair_grey": (186, 182, 174),
    "hair_red": (150, 70, 40),
    "cream": (228, 216, 188),
    "linen": (204, 190, 160),
    "straw": (214, 184, 112),
    "madder": (170, 74, 56),
    "ochre": (198, 148, 64),
    "indigo": (66, 84, 120),
    "sage": (122, 140, 98),
    "plum": (112, 72, 92),
    "leather": (110, 76, 50),
    "eye": (40, 32, 30),
    "paint_red": (196, 72, 58),
    "paint_gold": (222, 164, 64),
    "paint_blue": (84, 138, 180),
    # animals
    "deer": (150, 102, 66),
    "deer_belly": (214, 190, 156),
    "fox": (196, 100, 46),
    "squirrel": (164, 84, 46),
    "jay": (176, 150, 140),
    "jay_blue": (74, 110, 168),
    "white": (236, 232, 222),
    "black": (36, 34, 34),
}

# Each land's light flavour: a few colours of its own, and a gentle tint of its light.
FLAVOUR = {
    "pine_wood": {"tint": (0.97, 1.0, 1.0), "air": (170, 182, 180),
                  "colours": {"needle_deep": (34, 52, 50), "meadow": (168, 154, 90)}},
    "snowy_ridge": {"tint": (0.97, 0.99, 1.03), "air": (186, 196, 210),
                    "colours": {"rock": (100, 110, 128), "rock_lit": (138, 150, 170), "rock_shade": (74, 84, 104)}},
    "cliff_falls": {"tint": (1.0, 1.0, 1.02), "air": (170, 190, 210), "colours": {}},
    "rust_wastes": {"tint": (1.04, 0.98, 0.94), "air": (196, 168, 140), "colours": {}},
    "village_green": {"tint": (1.03, 1.0, 0.95), "air": (196, 186, 160), "colours": {}},
    "pirate_cove": {"tint": (1.0, 1.0, 1.0), "air": (180, 200, 204), "colours": {"water": (70, 150, 156)}},
    "blossom_hills": {"tint": (1.02, 0.99, 1.0), "air": (210, 196, 200), "colours": {}},
    "jungle_falls": {"tint": (0.98, 1.01, 0.99), "air": (170, 190, 180), "colours": {}},
    "standing_stones": {"tint": (1.0, 0.97, 1.03), "air": (170, 160, 184), "colours": {}},
}

# How strongly grade() pulls a colour onto the shared look.
SATURATION = 0.78  # keep this much of a colour's saturation
AIR = 0.08  # and mix in this much of the land's air colour


def srgb(name, land=None):
    """A palette colour by name, 0..255, with the land's own colour if it has one."""
    own = FLAVOUR.get(land, {}).get("colours", {})
    return own.get(name, SHARED[name])


def linear(rgb):
    """sRGB 0..255 to Blender's linear 0..1."""
    return tuple(((c / 255 + 0.055) / 1.055) ** 2.4 if c / 255 > 0.04045 else c / 255 / 12.92 for c in rgb)


def colour(name, land=None, k=1.0):
    """A palette colour as linear vertex colour, times k."""
    return tuple(min(1.0, c * k) for c in linear(srgb(name, land)))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def grade(rgb, land=None, saturation=SATURATION, air=AIR):
    """Pull an sRGB colour (0..255) onto the shared look: a little less saturated, a little
    of the land's air mixed in, and its light's tint."""
    f = FLAVOUR.get(land, {})
    lum = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]
    out = [lum + (c - lum) * saturation for c in rgb]
    out = mix(out, f.get("air", SHARED["haze"]), air)
    tint = f.get("tint", (1, 1, 1))
    return tuple(max(0, min(255, round(c * t))) for c, t in zip(out, tint))


def grade_image(src, dst, land=None, saturation=SATURATION, air=AIR):
    """grade() for every pixel of a picture; alpha is kept."""
    import numpy as np
    from PIL import Image

    im = Image.open(src)
    mode = im.mode
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    rgb = a[..., :3]
    lum = (rgb * np.array([0.299, 0.587, 0.114], np.float32)).sum(-1, keepdims=True)
    rgb = lum + (rgb - lum) * saturation
    f = FLAVOUR.get(land, {})
    rgb = rgb + (np.array(f.get("air", SHARED["haze"]), np.float32) - rgb) * air
    rgb = rgb * np.array(f.get("tint", (1, 1, 1)), np.float32)
    a[..., :3] = np.clip(np.rint(rgb), 0, 255)
    out = Image.fromarray(a.astype(np.uint8), "RGBA")
    out = out if mode == "RGBA" else out.convert("RGB")
    out.save(dst)
