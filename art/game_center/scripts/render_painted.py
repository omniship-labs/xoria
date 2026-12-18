# Paints Xoria's Game Center art from the game's own paintings (art/ in omniship-labs/xoria).
#   achievements: 1024x1024 RGB, the painting in a gold-rimmed medal with the badge glyph as a seal
#   leaderboards: 1024x1024 RGB, a square painting with a seal for the board kind
#   challenges:   3840x2160 RGB, the full painting with a stopwatch seal
# Usage: python3 -I render_painted.py <xoria repo> <out folder>   (needs Pillow; render_badges.py beside it)
import math, os, sys, tempfile, importlib.util
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops

REPO, OUT = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv; sys.argv = [argv[0], tempfile.mkdtemp()]
spec = importlib.util.spec_from_file_location("badges", os.path.join(HERE, "render_badges.py"))
B = importlib.util.module_from_spec(spec); spec.loader.exec_module(B)
sys.argv = argv
CREAM, INK = B.CREAM, B.INK
GOLD_HI, GOLD, GOLD_LO = (255, 226, 150), (214, 168, 84), (120, 82, 34)

A = os.path.join(REPO, "art")
P = lambda *p: os.path.join(A, *p)
PW_WIN = P("lands/pine_wood/paintings/concepts/pw-win_s103.jpg")
PW_TIE = P("lands/pine_wood/paintings/concepts/pw-tie_s103.jpg")
PW_SLANT = P("lands/pine_wood/paintings/concepts/pw-concept-slant_s103.jpg")
BH = P("lands/blossom_hills/paintings/concepts/bh-garden-stream_s105.jpg")
CF = P("lands/cliff_falls/paintings/concepts/cf-concept-slant_s103_v2.jpg")
SR = P("lands/snowy_ridge/paintings/concepts/sr-concept-slant_s104.jpg")
RW = P("lands/rust_wastes/paintings/concepts/rw-concept-rolling-loose_s103.jpg")
SS = P("lands/standing_stones/paintings/concepts/ss-concept-ring_s103.jpg")
PC = P("lands/pirate_cove/paintings/concepts/pc-concept-open_s103.jpg")
JF = P("lands/jungle_falls/paintings/concepts/jf-concept-ruins_s103.jpg")
VG = P("lands/village_green/renders/village_green_3d_painting.jpg")
KEY = P("key_art/paintings/key-art-v4-grid-rich_s103.jpg")
KEY4 = P("key_art/paintings/key-art-v4_s103.jpg")
MIRROW = P("players/paintings/player-mirrow-v2.jpg")
VS_MIRROW = P("players/paintings/vs-mirrow.jpg")
OLU = P("players/paintings/player-olu-v2.jpg")

def load(path): return Image.open(path).convert("RGB")

def grade(im, mood=None):
    im = ImageEnhance.Contrast(im).enhance(1.06)
    im = ImageEnhance.Color(im).enhance(1.08)
    if mood == "storm":
        im = ImageEnhance.Brightness(im).enhance(0.84)
        im = Image.blend(im, Image.new("RGB", im.size, (40, 52, 78)), 0.16)
    if mood == "gold":
        im = Image.blend(im, Image.new("RGB", im.size, (255, 200, 120)), 0.08)
    return im

def square(path, cx, cy, frac, size=1024, mood=None):
    """Square crop centred at (cx, cy) (fractions of width/height), side = frac * shorter side."""
    im = load(path); w, h = im.size; s = frac * min(w, h)
    x0 = min(max(cx*w - s/2, 0), w - s); y0 = min(max(cy*h - s/2, 0), h - s)
    im = im.crop((int(x0), int(y0), int(x0+s), int(y0+s))).resize((size, size), Image.LANCZOS)
    return grade(im.filter(ImageFilter.UnsharpMask(2, 60, 2)), mood)

def mosaic(paths, size=1024):
    """The nine lands as a 3x3 board with thin cream paths between the fields."""
    img = Image.new("RGB", (size, size), CREAM); g = size // 3
    for i, p in enumerate(paths):
        img.paste(square(p, 0.5, 0.6, 0.8, g), ((i % 3)*g, (i//3)*g))
    d = ImageDraw.Draw(img)
    for k in (1, 2):
        d.line([(k*g, 0), (k*g, size)], fill=CREAM, width=10); d.line([(0, k*g), (size, k*g)], fill=CREAM, width=10)
    return img

def vignette(im, strength=0.45):
    w, h = im.size
    m = Image.new("L", (w//8, h//8), 0); d = ImageDraw.Draw(m)
    d.ellipse([-w//32, -h//32, w//8 + w//32, h//8 + h//32], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(w//60)).resize((w, h), Image.LANCZOS)
    dark = ImageEnhance.Brightness(im).enhance(1 - strength)
    return Image.composite(im, dark, m)

def gold_ring(d, c, r, w):
    for i in range(w):                           # rim with a light top and a dark bottom
        t = i / max(w-1, 1)
        col = tuple(int(GOLD_LO[k] + (GOLD_HI[k]-GOLD_LO[k]) * (1 - abs(t - 0.35)*1.4)) for k in range(3))
        d.ellipse([c[0]-r+i, c[1]-r+i, c[0]+r-i, c[1]+r-i], outline=col, width=2)

# --- seal glyphs, drawn in INK on a cream disc ----------------------------------------------
def glyph_disc(kind, size):
    S = size*4; img = Image.new("RGB", (S, S), CREAM); d = ImageDraw.Draw(img)
    c = S/2; lw = int(S*0.06)
    if kind.startswith("badge:"):
        g = B.render(kind[6:]).resize((S, S), Image.LANCZOS); img.paste(g, (0, 0))
    elif kind == "stopwatch":
        R = S*0.27; cy = c + S*0.05
        d.ellipse([c-R, cy-R, c+R, cy+R], outline=INK, width=lw)
        d.rectangle([c-S*0.03, cy-R-S*0.1, c+S*0.03, cy-R], fill=INK)
        d.rounded_rectangle([c-S*0.1, cy-R-S*0.16, c+S*0.1, cy-R-S*0.09], S*0.02, fill=INK)
        d.line([(c, cy), (c+R*0.55*math.cos(-1.1), cy+R*0.55*math.sin(-1.1))], fill=INK, width=lw)
        d.ellipse([c-lw, cy-lw, c+lw, cy+lw], fill=INK)
    elif kind == "percent":
        r = S*0.09
        d.ellipse([c-S*0.22-r, c-S*0.16-r, c-S*0.22+r, c-S*0.16+r], outline=INK, width=lw)
        d.ellipse([c+S*0.22-r, c+S*0.16-r, c+S*0.22+r, c+S*0.16+r], outline=INK, width=lw)
        d.line([(c+S*0.2, c-S*0.27), (c-S*0.2, c+S*0.27)], fill=INK, width=lw)
    elif kind in ("star", "weekly"):
        R, r = S*0.27, S*0.11; pts = []
        for i in range(10):
            a = -math.pi/2 + i*math.pi/5; rr = R if i % 2 == 0 else r
            pts.append((c + rr*math.cos(a), c + rr*math.sin(a) + S*0.02))
        d.polygon(pts, fill=INK)
        if kind == "weekly":                     # a loop round the star: the board starts again each week
            R2 = S*0.37
            d.arc([c-R2, c-R2, c+R2, c+R2], 200, 520 - 40, fill=INK, width=int(lw*0.7))
            a = math.radians(480); ax, ay = c + R2*math.cos(a), c + R2*math.sin(a)
            d.polygon([(ax+S*0.07, ay-S*0.02), (ax-S*0.03, ay-S*0.07), (ax-S*0.01, ay+S*0.06)], fill=INK)
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).ellipse([0, 0, S, S], fill=255)
    out = Image.new("RGB", (S, S), CREAM); out.paste(img, (0, 0), m)
    return out.resize((size, size), Image.LANCZOS), m.resize((size, size), Image.LANCZOS)

def seal(base, kind, cx, cy, r, shadow=True):
    disc, mask = glyph_disc(kind, int(2*r))
    if shadow:
        sh = Image.new("L", base.size, 0)
        ImageDraw.Draw(sh).ellipse([cx-r, cy-r+r*0.12, cx+r, cy+r+r*0.12], fill=150)
        sh = sh.filter(ImageFilter.GaussianBlur(r*0.18))
        base.paste(Image.new("RGB", base.size, (20, 14, 8)), (0, 0), sh)
    base.paste(disc, (int(cx-r), int(cy-r)), mask)
    d = ImageDraw.Draw(base); w = max(3, int(r*0.14))
    gold_ring(d, (cx, cy), r + w*0.5, w)
    return base

# --- achievements ---------------------------------------------------------------------------
ACH = {
    "first_win":     lambda: square(PW_WIN, 0.55, 0.52, 0.95, mood="gold"),
    "win_online":    lambda: square(KEY, 0.5, 0.42, 1.0),
    "every_land":    lambda: mosaic([PW_SLANT, SR, CF, BH, PC, RW, SS, JF, VG]),
    "beat_beginner": lambda: square(BH, 0.2, 0.36, 0.8),
    "beat_casual":   lambda: square(PW_SLANT, 0.48, 0.5, 0.95),
    "beat_strong":   lambda: square(CF, 0.72, 0.42, 0.95),
    "beat_expert":   lambda: square(PW_WIN, 0.45, 0.36, 0.8, mood="storm"),
    "beat_mirrow":   lambda: square(MIRROW, 0.5, 0.42, 0.78),
    "clean_sweep":   lambda: square(SR, 0.5, 0.62, 0.9),
    "all_lands":     lambda: square(KEY4, 0.5, 0.52, 1.0),
    "no_land":       lambda: square(RW, 0.62, 0.62, 0.9),
    "ten_friends":   lambda: square(SS, 0.5, 0.48, 0.95),
    "full_tie":      lambda: square(PW_TIE, 0.48, 0.62, 0.7),
    "tie_expert":    lambda: square(PW_TIE, 0.4, 0.4, 0.85, mood="storm"),
    "humble_pie":    lambda: square(OLU, 0.5, 0.45, 0.8),
}

def achievement(id_):
    S = 1024; art = vignette(ACH[id_](), 0.35)
    img = Image.new("RGB", (S, S), CREAM)
    r = S*0.47; c = (S/2, S/2)
    m = Image.new("L", (S*4, S*4), 0); ImageDraw.Draw(m).ellipse([4*(c[0]-r), 4*(c[1]-r), 4*(c[0]+r), 4*(c[1]+r)], fill=255)
    img.paste(art, (0, 0), m.resize((S, S), Image.LANCZOS))
    gold_ring(ImageDraw.Draw(img), c, r + 6, 26)
    return seal(img, "badge:" + id_, S/2, S*0.80, S*0.105)

# --- leaderboards ---------------------------------------------------------------------------
OPP = {  # opponent -> painting crop
    "online": lambda: square(KEY, 0.5, 0.42, 1.0),
    "beginner": lambda: square(BH, 0.2, 0.36, 0.8),
    "casual": lambda: square(PW_SLANT, 0.48, 0.5, 0.95),
    "strong": lambda: square(CF, 0.72, 0.42, 0.95),
    "expert": lambda: square(PW_WIN, 0.5, 0.36, 0.75, mood="storm"),
    "mirrow": lambda: square(VS_MIRROW, 0.74, 0.4, 0.85),
}
LB = {
    "online_wins": ("online", "star"), "online_win_rate": ("online", "percent"),
    "online_wins.weekly": ("online", "weekly"), "wins_expert": ("expert", "star"),
    "wins_expert.weekly": ("expert", "weekly"), "fewest_moves_expert": ("expert", "stopwatch"),
    "fewest_moves_beginner": ("beginner", "stopwatch"), "fewest_moves_casual": ("casual", "stopwatch"),
    "fewest_moves_strong": ("strong", "stopwatch"), "fewest_moves_mirrow": ("mirrow", "stopwatch"),
    "win_rate_beginner": ("beginner", "percent"), "win_rate_casual": ("casual", "percent"),
    "win_rate_strong": ("strong", "percent"), "win_rate_expert": ("expert", "percent"),
    "win_rate_mirrow": ("mirrow", "percent"),
}

def leaderboard(id_):
    opp, kind = LB[id_]; S = 1024
    img = vignette(OPP[opp](), 0.4)
    return seal(img, kind, S/2, S*0.78, S*0.13)

# --- challenges -----------------------------------------------------------------------------
CH = {"fewest_moves_beginner": (BH, None), "fewest_moves_casual": (PW_SLANT, None),
      "fewest_moves_strong": (CF, None), "fewest_moves_expert": (PW_WIN, "storm"),
      "fewest_moves_mirrow": (VS_MIRROW, None)}

def challenge(id_):
    path, mood = CH[id_]; W, H = 3840, 2160
    im = load(path); w, h = im.size
    if w/h > W/H: nw = h*W/H; im = im.crop((int((w-nw)/2), 0, int((w+nw)/2), h))
    else: nh = w*H/W; im = im.crop((0, int((h-nh)/2), w, int((h+nh)/2)))
    im = im.resize((W, H), Image.LANCZOS).filter(ImageFilter.UnsharpMask(4, 70, 2))
    im = vignette(grade(im, mood), 0.3)
    return seal(im, "stopwatch", W - 330, H - 330, 190)

for sub in ("achievements", "leaderboards", "challenges"):
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)
for k in ACH: achievement(k).save(os.path.join(OUT, "achievements", k + ".png"), dpi=(72, 72))
for k in LB: leaderboard(k).save(os.path.join(OUT, "leaderboards", k + ".png"), dpi=(72, 72))
for k in CH: challenge(k).save(os.path.join(OUT, "challenges", k + ".png"), dpi=(72, 72))
print("ok", len(ACH), len(LB), len(CH))
