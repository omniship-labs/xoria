"""Builds the Xoria logo files in assets/ui/logo/ from vector shapes and the repo's fonts.

Hand-drawn vector work, no image models. Every letter is converted to outlines, so the
SVGs need no font installed. Run from the repo root:

    pip install fonttools cairosvg pillow
    python3 art/brand/make_logo.py
"""
import io
import json
import math
import os

import cairosvg
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from PIL import Image

OUT = "assets/ui/logo"
FONTS = "assets/ui/fonts"
# The layered icon Xcode turns into the Liquid Glass app icon (issue #561).
LAYERED = "addons/xoria_native/ios/Icon/AppIcon.icon"

# Player colours: the bright pair is for dark grounds, the deeper pair for light ones,
# so the marks keep enough contrast on cream.
CROSS, CROSS_DEEP = "#55c8ff", "#1f8fd6"
RING, RING_DEEP = "#ffa04d", "#e0782a"
CREAM, INK, NIGHT = "#fff8ee", "#2a1a0c", "#15110d"

ALMENDRA = TTFont(os.path.join(FONTS, "Almendra-Bold.ttf"))
INTER = TTFont(os.path.join(FONTS, "Inter-Bold.ttf"))


def glyphs(font, text, size, x, base, track=0.0):
    gs, cmap, upm = font.getGlyphSet(), font.getBestCmap(), font["head"].unitsPerEm
    s, parts = size / upm, []
    for ch in text:
        g = gs[cmap[ord(ch)]]
        pen = SVGPathPen(gs)
        g.draw(TransformPen(pen, (s, 0, 0, -s, x, base)))
        parts.append(pen.getCommands())
        x += g.width * s + track * size
    return " ".join(p for p in parts if p), x - track * size


def cap_height(font, size):
    return font["OS/2"].sCapHeight / font["head"].unitsPerEm * size


def cross(cx, cy, r, w, col):
    return (f'<path d="M{cx-r:.2f} {cy-r:.2f}L{cx+r:.2f} {cy+r:.2f}M{cx+r:.2f} {cy-r:.2f}L{cx-r:.2f} {cy+r:.2f}" '
            f'stroke="{col}" stroke-width="{w:.2f}" stroke-linecap="round" fill="none"/>')


def ring(cx, cy, r, w, col):
    return f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}" stroke="{col}" stroke-width="{w:.2f}" fill="none"/>'


def svg(w, h, body, label):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:.0f} {h:.0f}" width="{w:.0f}" height="{h:.0f}" '
            f'role="img" aria-label="{label}"><title>{label}</title>{body}</svg>\n')


def wordmark(on_dark, tagline=True, x0=0.0, base=200.0, size=200.0):
    """Returns (width, height, svg body). XORIA with the X and O drawn as the game's marks."""
    ink = CREAM if on_dark else INK
    cx_col, ring_col = (CROSS, RING) if on_dark else (CROSS_DEEP, RING_DEEP)
    ch = cap_height(ALMENDRA, size)
    mid = base - ch / 2
    body, x = [], x0
    r, sw = ch * 0.41, ch * 0.21
    body.append(cross(x + r + sw / 2, mid, r, sw, cx_col))
    x += 2 * r + sw + size * 0.08
    ro, swo = ch * 0.40, ch * 0.20
    body.append(ring(x + ro + swo / 2, mid, ro, swo, ring_col))
    x += 2 * ro + swo + size * 0.06
    d, x = glyphs(ALMENDRA, "RIA", size, x, base, 0.06)
    body.append(f'<path fill="{ink}" d="{d}"/>')
    width = x - x0
    height = base + size * 0.08
    if tagline:
        tsize = size * 0.15
        td, tw = glyphs(INTER, "ULTIMATE TIC TAC TOE", tsize, 0, 0, 0.32)
        tbase = base + size * 0.35
        off = x0 + (width - tw) / 2
        body.append(f'<path transform="translate({off:.2f} {tbase:.2f})" fill="{ink}" fill-opacity="0.85" d="{td}"/>')
        height = tbase + size * 0.04
    return width, height, "".join(body)


def wordmark_file(on_dark, tagline):
    pad = 24
    w, h, body = wordmark(on_dark, tagline, x0=pad, base=pad + cap_height(ALMENDRA, 200) + 6)
    return svg(w + 2 * pad, h + pad, body, "Xoria, Ultimate Tic Tac Toe" if tagline else "Xoria")


def title_wordmark():
    """The title screen's wordmark: XORIA in Almendra Bold at 140 px with 0.06 em tracking,
    the X and O drawn as the game's cross and ring in the bright player colours (spaced as
    in wordmark()) and RIA in cream, then its line ULTIMATE TIC TAC TOE in Inter Bold, sized,
    spaced and placed as in wordmark(), at 92% opacity. Units are the mockup's pixels."""
    pad, size = 40, 140.0
    tsize = size * 0.15
    upm = ALMENDRA["head"].unitsPerEm
    asc, desc = ALMENDRA["hhea"].ascent / upm, -ALMENDRA["hhea"].descent / upm

    def line_base(top, px, line_height):
        # Where a browser puts the baseline in a line box of this height.
        return top + (line_height - (asc + desc) * px) / 2 + asc * px

    base = line_base(pad, size, size)
    ch = cap_height(ALMENDRA, size)
    mid = base - ch / 2
    r, sw = ch * 0.41, ch * 0.21
    ro, swo = ch * 0.40, ch * 0.20
    cross_cx = r + sw / 2
    ring_cx = 2 * r + sw + size * 0.08 + ro + swo / 2
    x = 2 * r + sw + size * 0.08 + 2 * ro + swo + size * 0.06
    d, x = glyphs(ALMENDRA, "RIA", size, x, base, 0.06)
    width = x
    td, tw = glyphs(INTER, "ULTIMATE TIC TAC TOE", tsize, 0, 0, 0.32)
    tbase = base + size * 0.35
    W = max(width, tw) + 2 * pad
    off = (W - width) / 2
    body = (cross(off + cross_cx, mid, r, sw, CROSS) + ring(off + ring_cx, mid, ro, swo, RING)
            + f'<path transform="translate({off:.2f} 0)" fill="{CREAM}" d="{d}"/>')
    body += (f'<path transform="translate({(W - tw) / 2:.2f} {tbase:.2f})" fill="{CREAM}" '
             f'fill-opacity="0.92" d="{td}"/>')
    H = 263  # the height the title screen is laid out around
    return svg(W, H, body, "Xoria, Ultimate Tic Tac Toe")


def icon(simple=False):
    """App icon: the ring and the cross on warm dark glass. simple drops the rim for 16 to 32 px."""
    b = ['<defs><linearGradient id="xoria-bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b2118"/>'
         '<stop offset="1" stop-color="#120e0a"/></linearGradient></defs>',
         '<rect width="512" height="512" rx="115" fill="url(#xoria-bg)"/>']
    if not simple:
        b.append('<rect x="10" y="10" width="492" height="492" rx="106" fill="none" stroke="#ffecd2" stroke-opacity="0.16" stroke-width="4"/>')
        b.append(ring(300, 212, 118, 64, RING))
        b.append(cross(206, 306, 106, 68, "#0d0b09"))
        b.append(cross(206, 306, 106, 52, CROSS))
    else:
        b.append(ring(306, 206, 118, 84, RING))
        b.append(cross(200, 312, 110, 98, "#0d0b09"))
        b.append(cross(200, 312, 110, 78, CROSS))
    return svg(512, 512, "".join(b), "Xoria")


def cross_outline(cx, cy, r, w):
    """The cross as one filled outline with round ends, for Icon Composer, where a shape's own
    edge catches the light: two crossed strokes would each get an edge."""
    h, arm = w / 2, r * math.sqrt(2)
    # An upright plus, clockwise from the left of its top arm, then turned by 45 degrees.
    steps = [("M", -h, -arm), ("A", h, -arm), ("L", h, -h), ("L", arm, -h), ("A", arm, h), ("L", h, h),
             ("L", h, arm), ("A", -h, arm), ("L", -h, h), ("L", -arm, h), ("A", -arm, -h), ("L", -h, -h)]
    d, c = [], math.sqrt(0.5)
    for op, x, y in steps:
        px, py = cx + (x - y) * c, cy + (x + y) * c
        d.append((f"A{h:.2f} {h:.2f} 0 0 1 " if op == "A" else op) + f"{px:.2f} {py:.2f}")
    return "".join(d) + "Z"


def ring_outline(cx, cy, r, w):
    """The ring as one filled outline: the outer circle clockwise, the inner one back."""
    out = []
    for rad, sweep in ((r + w / 2, 1), (r - w / 2, 0)):
        out.append(f"M{cx - rad:.2f} {cy:.2f}A{rad:.2f} {rad:.2f} 0 0 {sweep} {cx + rad:.2f} {cy:.2f}"
                   f"A{rad:.2f} {rad:.2f} 0 0 {sweep} {cx - rad:.2f} {cy:.2f}Z")
    return "".join(out)


def icon_color(hex_color):
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},1.00000"


def layered_icon():
    """Icon Composer's file for the Apple app icon: the same marks in the same places as icon(), on
    its 1024 canvas. The marks are solid with sharp edges: glass on them draws a bevel, thick on
    iOS 26. Only the icon's own rim is glass, which the system adds.
    Returns (icon.json, {layer file: svg})."""
    def solid(color):
        return {"solid": icon_color(color)}

    def ground(top, bottom):
        return {"linear-gradient": [icon_color(top), icon_color(bottom)],
                "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 1}}}

    def layer(name, d, color, on_dark, mono):
        # The clear and tinted looks keep only lightness, so the two marks get their own there.
        files[f"{name}.svg"] = svg(1024, 1024, f'<path fill="{color}" d="{d}"/>', name)
        return {"name": name, "image-name": f"{name}.svg", "glass": False,
                "fill-specializations": [{"value": solid(color)},
                                         {"appearance": "dark", "value": solid(on_dark)},
                                         {"appearance": "tinted", "value": solid(mono)}]}

    def group(name, one):
        return {"name": name, "layers": [one], "specular": False,
                "shadow": {"kind": "none", "opacity": 0},
                "translucency": {"enabled": False, "value": 0}}

    files = {}
    # Front to back, as Icon Composer lists them.
    groups = [group("Cross", layer("2-cross", cross_outline(412, 612, 212, 104), CROSS_DEEP, CROSS, "#ffffff")),
              group("Ring", layer("1-ring", ring_outline(600, 424, 236, 128), RING_DEEP, RING, "#b4b4b4"))]
    return {"fill-specializations": [{"value": ground("#fffaf2", "#f1e3cd")},
                                     {"appearance": "dark", "value": ground("#2b2118", "#120e0a")}],
            "groups": groups,
            "supported-platforms": {"squares": "shared"}}, files


def write_layered_icon():
    os.makedirs(os.path.join(LAYERED, "Assets"), exist_ok=True)
    manifest, files = layered_icon()
    with open(os.path.join(LAYERED, "icon.json"), "w") as f:
        f.write(json.dumps(manifest, indent=2) + "\n")
    for name, text in files.items():
        with open(os.path.join(LAYERED, "Assets", name), "w") as f:
            f.write(text)


def social():
    """GitHub social preview, 1280 x 640: the icon over the wordmark on the dark ground."""
    W, H = 1280, 640
    b = [f'<rect width="{W}" height="{H}" fill="{NIGHT}"/>']
    icon_body = icon().split("</title>", 1)[1].rsplit("</svg>", 1)[0]
    isz = 150
    b.append(f'<g transform="translate({(W - isz) / 2:.1f} 140) scale({isz / 512:.4f})">{icon_body}</g>')
    size = 150
    w, h, body = wordmark(True, True, x0=0, base=0, size=size)
    tx = (W - w) / 2
    ty = 140 + isz + 50 + cap_height(ALMENDRA, size)
    b.append(f'<g transform="translate({tx:.1f} {ty:.1f})">{body}</g>')
    return svg(W, H, "".join(b), "Xoria, Ultimate Tic Tac Toe")


def png(svg_text, size, path, height=None):
    kw = {"output_width": size}
    if height != 0:
        kw["output_height"] = height or size
    cairosvg.svg2png(bytestring=svg_text.encode(), write_to=path, **kw)


def main():
    os.makedirs(OUT, exist_ok=True)
    files = {
        "wordmark-on-light.svg": wordmark_file(False, True),
        "wordmark-on-dark.svg": wordmark_file(True, True),
        "wordmark-name-on-light.svg": wordmark_file(False, False),
        "wordmark-name-on-dark.svg": wordmark_file(True, False),
        "title-wordmark.svg": title_wordmark(),
        "icon.svg": icon(),
        "icon-small.svg": icon(simple=True),
        "social-preview.svg": social(),
    }
    for name, text in files.items():
        with open(os.path.join(OUT, name), "w") as f:
            f.write(text)
    for size in (1024, 512, 192):
        png(files["icon.svg"], size, os.path.join(OUT, f"icon-{size}.png"))
    png(files["icon.svg"], 180, os.path.join(OUT, "apple-touch-icon.png"))
    for size in (32, 16):
        png(files["icon-small.svg"], size, os.path.join(OUT, f"favicon-{size}.png"))
    frames = []
    for size in (16, 32, 48):
        buf = io.BytesIO()
        cairosvg.svg2png(bytestring=files["icon-small.svg" if size < 48 else "icon.svg"].encode(),
                         write_to=buf, output_width=size, output_height=size)
        frames.append(Image.open(io.BytesIO(buf.getvalue())).convert("RGBA"))
    frames[-1].save(os.path.join(OUT, "favicon.ico"), sizes=[(16, 16), (32, 32), (48, 48)],
                    append_images=frames[:-1])
    png(files["social-preview.svg"], 1280, os.path.join(OUT, "social-preview.png"), 640)
    for mode in ("light", "dark"):
        png(files[f"wordmark-on-{mode}.svg"], 1200, os.path.join(OUT, f"wordmark-on-{mode}.png"), 0)
    write_layered_icon()
    print("wrote", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
