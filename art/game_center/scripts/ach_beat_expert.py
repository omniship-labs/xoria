# Stormbreaker: the X breaks Thunderhead's storm; sun bursts through, Thunderhead dazed, in the medal frame.
import math, os, sys, random
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_A = os.path.join(HERE, "..", "achievements")
OUT_L = os.path.join(HERE, "..", "leaderboards")
sys.argv = [sys.argv[0], REPO, "/tmp/unused"]
src = open(os.path.join(HERE, "render_painted.py")).read().split("for sub in")[0]
G = {"__file__": os.path.join(HERE, "render_painted.py")}; exec(src, G)
random.seed(11)
S = 4096
def E(cx, cy, rx, ry): return [cx-rx, cy-ry, cx+rx, cy+ry]

# pine wood, a little cool and soft
bg = G["square"](G["PW_SLANT"], 0.48, 0.5, 0.95, size=S, mood="storm")
bg = bg.filter(ImageFilter.GaussianBlur(S*0.004))

# mist: thick white everywhere except a clearing that opens around the path in the middle
FOG = (70, 78, 98)
m = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(m)
md.rectangle([0, 0, S, S*0.36], fill=200)
m = m.filter(ImageFilter.GaussianBlur(S*0.06))
# drifting wisps
w = Image.new("L", (S, S), 0); wd = ImageDraw.Draw(w)
for i in range(40):
    x = random.uniform(0, S); y = random.uniform(S*0.05, S*0.4)
    if abs(x - S*0.5) < S*0.18 and y > S*0.35: x += math.copysign(S*0.22, x - S*0.5)
    wd.ellipse(E(x, y, S*random.uniform(0.08, 0.22), S*random.uniform(0.02, 0.05)), fill=random.randint(60, 140))
w = w.filter(ImageFilter.GaussianBlur(S*0.02))
m = ImageChops.lighter(m, w)
img = Image.composite(Image.new("RGB", (S, S), FOG), bg, m)
# the sun breaking through: a warm beam from upper left onto the X
beam = Image.new("L", (S, S), 0); bd = ImageDraw.Draw(beam)
bd.polygon([(S*0.1, 0), (S*0.34, 0), (S*0.62, S*0.85), (S*0.22, S*0.85)], fill=200)
bd.ellipse(E(S*0.24, S*0.05, S*0.13, S*0.13), fill=255)
beam = beam.filter(ImageFilter.GaussianBlur(S*0.05))
img = Image.composite(Image.new("RGB", (S, S), (255, 226, 150)), img, beam.point(lambda v: int(v*0.7)))

# Mist: a soft cloud with a face behind the X, dizzy and out-walked (a stand-in look until Mist is painted)
cl = Image.new("L", (S, S), 0); cdl = ImageDraw.Draw(cl)
MX, MY = S*0.66, S*0.19
for (dx, dy, r) in [(-0.17, 0.03, 0.09), (-0.08, -0.04, 0.11), (0.04, -0.06, 0.12), (0.15, -0.01, 0.1), (0.22, 0.05, 0.07),
                    (-0.22, 0.07, 0.06), (0.0, 0.05, 0.12), (-0.11, 0.07, 0.08), (0.12, 0.07, 0.09)]:
    cdl.ellipse(E(MX + S*dx, MY + S*dy, S*r, S*r*0.85), fill=255)
cl = cl.filter(ImageFilter.GaussianBlur(S*0.012))
body = Image.new("RGB", (S, S), (132, 140, 162))
shade = Image.new("L", (S, S), 0); ImageDraw.Draw(shade).ellipse(E(MX, MY + S*0.12, S*0.3, S*0.08), fill=150)
shade = shade.filter(ImageFilter.GaussianBlur(S*0.03))
body.paste(Image.new("RGB", (S, S), (70, 76, 96)), (0, 0), shade)
rim = cl.filter(ImageFilter.GaussianBlur(S*0.012)).point(lambda v: int(v*0.75))
img.paste(Image.new("RGB", (S, S), (40, 44, 60)), (int(S*0.006), int(S*0.014)), rim)
img.paste(body, (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
fd0 = ImageDraw.Draw(img); MI = (32, 34, 48); mlw = int(S*0.009)
for sx in (-1, 1):   # dizzy swirl eyes
    ex, ey = MX + sx*S*0.06, MY + S*0.0
    fd0.line([(ex - S*0.016, ey - S*0.016), (ex + S*0.016, ey + S*0.016)], fill=MI, width=mlw)   # dazed x eyes
    fd0.line([(ex - S*0.016, ey + S*0.016), (ex + S*0.016, ey - S*0.016)], fill=MI, width=mlw)
    fd0.ellipse(E(ex + sx*S*0.03, ey + S*0.045, S*0.018, S*0.009), fill=(150, 120, 150))
fd0.arc(E(MX, MY + S*0.07, S*0.028, S*0.012), 200, 340, fill=MI, width=mlw)    # wobbly defeated mouth
bolt = [(MX - S*0.02, MY + S*0.13), (MX + S*0.03, MY + S*0.13), (MX + S*0.0, MY + S*0.19), (MX + S*0.035, MY + S*0.19),
        (MX - S*0.03, MY + S*0.28), (MX - S*0.005, MY + S*0.21), (MX - S*0.035, MY + S*0.21)]
fd0.polygon(bolt, fill=(196, 190, 150))                                          # a fizzled, drooping little bolt
for k in range(3):
    a = math.radians(210 + 60*k); r = S*0.07
    fd0.ellipse(E(MX + r*math.cos(a), MY - S*0.075 + S*0.02*math.sin(a), S*0.008, S*0.008), fill=(230, 220, 160))   # stars round its head

# the X: two crossed wooden planks with a face, mid-stride
X = Image.new("RGBA", (S, S), (0, 0, 0, 0)); xd = ImageDraw.Draw(X)
cx, cy = S*0.42, S*0.5
L, Wd = S*0.13, S*0.045
WOOD, WOOD_HI, WOOD_LO = (176, 116, 62), (218, 160, 96), (112, 70, 34)
def plank(ang):
    a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
    pts = [(cx + ux*L + vx*Wd, cy + uy*L + vy*Wd), (cx + ux*L - vx*Wd, cy + uy*L - vy*Wd),
           (cx - ux*L - vx*Wd, cy - uy*L - vy*Wd), (cx - ux*L + vx*Wd, cy - uy*L + vy*Wd)]
    xd.polygon([(p[0]+S*0.008, p[1]+S*0.01) for p in pts], fill=WOOD_LO + (255,))   # depth
    xd.polygon(pts, fill=WOOD + (255,))
    for k in range(3):  # a few bark streaks
        t = -0.5 + k*0.5
        xd.line([(cx + ux*L*(0.8-0.2*k) + vx*Wd*t, cy + uy*L*(0.8-0.2*k) + vy*Wd*t), (cx + ux*L*(0.3-0.2*k) + vx*Wd*t, cy + uy*L*(0.3-0.2*k) + vy*Wd*t)],
                fill=WOOD_LO + (150,), width=int(S*0.004))
    xd.line([pts[0], pts[3]], fill=WOOD_HI + (255,), width=int(S*0.008))
    for e in (1, -1):   # rounded ends
        ex, ey = cx + e*ux*L, cy + e*uy*L
        xd.ellipse(E(ex, ey, Wd, Wd), fill=(226, 180, 120, 255))
        for rr in (0.7, 0.42, 0.15): xd.ellipse(E(ex, ey, Wd*rr, Wd*rr), outline=WOOD_LO + (200,), width=int(S*0.003))
plank(-45); plank(45)
# little legs mid-stride, and arms swinging
INK = (64, 36, 20, 255); lw = int(S*0.012)
xd.line([(cx - S*0.025, cy + S*0.09), (cx - S*0.07, cy + S*0.18)], fill=INK, width=lw)
xd.line([(cx + S*0.025, cy + S*0.09), (cx + S*0.06, cy + S*0.17)], fill=INK, width=lw)
xd.ellipse(E(cx - S*0.083, cy + S*0.185, S*0.028, S*0.015), fill=INK)
xd.ellipse(E(cx + S*0.075, cy + S*0.175, S*0.028, S*0.015), fill=INK)
# face in the middle where the planks cross
fx, fy = cx, cy - S*0.005
for sx in (-1, 1):
    xd.ellipse(E(fx + sx*S*0.03, fy - S*0.012, S*0.011, S*0.015), fill=INK)
    xd.ellipse(E(fx + sx*S*0.03 + S*0.004, fy - S*0.018, S*0.004, S*0.004), fill=(255, 255, 255, 255))
    xd.line([(fx + sx*S*0.045, fy - S*0.05), (fx + sx*S*0.015, fy - S*0.042)], fill=INK, width=int(lw*0.7))  # determined brows
    xd.ellipse(E(fx + sx*S*0.05, fy + S*0.022, S*0.016, S*0.008), fill=(236, 130, 100, 200))
xd.chord(E(fx, fy + S*0.012, S*0.03, S*0.03), 0, 180, fill=INK)              # big grin
xd.chord(E(fx, fy + S*0.03, S*0.018, S*0.012), 0, 180, fill=(220, 100, 90, 255))
for (sx_, sy_, r) in [(-0.17, -0.16, 0.022), (0.16, -0.2, 0.016), (-0.2, 0.02, 0.014), (0.18, -0.02, 0.012)]:   # sparkles
    px, py = cx + S*sx_, cy + S*sy_
    xd.polygon([(px, py - r*S), (px + r*S*0.28, py), (px, py + r*S), (px - r*S*0.28, py)], fill=(255, 236, 160, 255))
    xd.polygon([(px - r*S, py), (px, py + r*S*0.28), (px + r*S, py), (px, py - r*S*0.28)], fill=(255, 236, 160, 255))

# soft shadow on the path, then the X, then a few wisps curling in front of it
sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse(E(cx, cy + S*0.2, S*0.13, S*0.025), fill=120)
sh = sh.filter(ImageFilter.GaussianBlur(S*0.015))
img.paste(Image.new("RGB", (S, S), (40, 48, 40)), (0, 0), sh)
X = X.filter(ImageFilter.GaussianBlur(S*0.0012))
img.paste(X, (0, 0), X)
front = Image.new("L", (S, S), 0); fd = ImageDraw.Draw(front)
for (x, y, rx, ry, a) in []:
    fd.ellipse(E(x, y, rx, ry), fill=a)
front = front.filter(ImageFilter.GaussianBlur(S*0.012))
img = Image.composite(Image.new("RGB", (S, S), FOG), img, front)

noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.2)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
G["ACH"]["beat_expert"] = lambda: art
G["achievement"]("beat_expert").save(os.path.join(OUT_A, "beat_expert.png"), dpi=(72, 72))
print("ok")
