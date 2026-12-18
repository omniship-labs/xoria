# Head in the clouds: a slate X (cliff falls marks are stacked slate) up among the clouds over cliff falls, Nimbus sulking beside it, in the medal frame.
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
bg = G["square"](G["CF"], 0.72, 0.42, 0.95, size=S)
bg = bg.filter(ImageFilter.GaussianBlur(S*0.003))
bg = Image.blend(bg, Image.new("RGB", bg.size, (200, 214, 224)), 0.12)

# mist: thick white everywhere except a clearing that opens around the path in the middle
FOG = (236, 240, 244)
m = Image.new("L", (S, S), 0)
md = ImageDraw.Draw(m)
md.rectangle([0, 0, S, S*0.28], fill=200)               # a cloud ceiling high up
m = m.filter(ImageFilter.GaussianBlur(S*0.06))
# drifting wisps
w = Image.new("L", (S, S), 0); wd = ImageDraw.Draw(w)
for i in range(40):
    x = random.uniform(0, S); y = random.uniform(S*0.1, S*0.45)
    if abs(x - S*0.5) < S*0.18 and y > S*0.35: x += math.copysign(S*0.22, x - S*0.5)
    wd.ellipse(E(x, y, S*random.uniform(0.08, 0.22), S*random.uniform(0.02, 0.05)), fill=random.randint(60, 140))
w = w.filter(ImageFilter.GaussianBlur(S*0.02))
m = ImageChops.lighter(m, w)
img = Image.composite(Image.new("RGB", (S, S), FOG), bg, m)


def puffs(img, parts, col=(250, 252, 255), rimcol=(150, 164, 186), alpha=255):
    cl = Image.new("L", (S, S), 0); cdl = ImageDraw.Draw(cl)
    for (x, y, r) in parts: cdl.ellipse(E(x, y, r, r*0.8), fill=255)
    cl = cl.filter(ImageFilter.GaussianBlur(S*0.006))
    rim = cl.filter(ImageFilter.GaussianBlur(S*0.008)).point(lambda v: int(v*0.7))
    img.paste(Image.new("RGB", (S, S), rimcol), (int(S*0.004), int(S*0.01)), rim)
    img.paste(Image.new("RGB", (S, S), col), (0, 0), cl.point(lambda v: min(255, int(v*1.4)) * alpha // 255))

# Mist: a soft cloud with a face behind the X, dizzy and out-walked (a stand-in look until Mist is painted)
cl = Image.new("L", (S, S), 0); cdl = ImageDraw.Draw(cl)
MX, MY = S*0.66, S*0.2
for (dx, dy, r) in [(-0.17, 0.03, 0.09), (-0.08, -0.04, 0.11), (0.04, -0.06, 0.12), (0.15, -0.01, 0.1), (0.22, 0.05, 0.07),
                    (-0.22, 0.07, 0.06), (0.0, 0.05, 0.12), (-0.11, 0.07, 0.08), (0.12, 0.07, 0.09)]:
    cdl.ellipse(E(MX + S*dx, MY + S*dy, S*r, S*r*0.85), fill=255)
cl = cl.filter(ImageFilter.GaussianBlur(S*0.012))
body = Image.new("RGB", (S, S), (214, 222, 234))
shade = Image.new("L", (S, S), 0); ImageDraw.Draw(shade).ellipse(E(MX, MY + S*0.12, S*0.3, S*0.08), fill=90)
shade = shade.filter(ImageFilter.GaussianBlur(S*0.03))
body.paste(Image.new("RGB", (S, S), (196, 206, 220)), (0, 0), shade)
rim = cl.filter(ImageFilter.GaussianBlur(S*0.012)).point(lambda v: int(v*0.75))
img.paste(Image.new("RGB", (S, S), (112, 124, 148)), (int(S*0.006), int(S*0.014)), rim)
img.paste(body, (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
fd0 = ImageDraw.Draw(img); MI = (96, 108, 130); mlw = int(S*0.009)
for sx in (-1, 1):   # dizzy swirl eyes
    ex, ey = MX + sx*S*0.06, MY + S*0.0
    fd0.ellipse(E(ex, ey + S*0.004, S*0.011, S*0.009), fill=MI)                       # sulky half-lidded eyes
    fd0.line([(ex - S*0.022, ey - S*0.006), (ex + S*0.022, ey - S*0.006)], fill=MI, width=mlw)
    fd0.line([(ex + sx*S*0.03, ey - S*0.04), (ex - sx*S*0.006, ey - S*0.026)], fill=MI, width=int(mlw*0.8))
    fd0.ellipse(E(ex + sx*S*0.03, ey + S*0.045, S*0.018, S*0.009), fill=(214, 190, 214))
fd0.arc(E(MX, MY + S*0.075, S*0.03, S*0.016), 200, 340, fill=MI, width=mlw)   # pout
for k in range(3):   # a little sulky drizzle
    x = MX - S*0.08 + k*S*0.08
    fd0.line([(x, MY + S*0.15), (x - S*0.008, MY + S*0.19)], fill=(140, 170, 210), width=int(S*0.006))

# the X: two crossed wooden planks with a face, mid-stride
X = Image.new("RGBA", (S, S), (0, 0, 0, 0)); xd = ImageDraw.Draw(X)
cx, cy = S*0.4, S*0.42
L, Wd = S*0.13, S*0.045
SL, SL_HI, SL_LO = (104, 116, 134), (168, 180, 196), (52, 60, 74)
def plank(ang):
    a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
    def quad(l, w, ox=0, oy=0):
        return [(cx + ux*l + vx*w + ox, cy + uy*l + vy*w + oy), (cx + ux*l - vx*w + ox, cy + uy*l - vy*w + oy),
                (cx - ux*l - vx*w + ox, cy - uy*l - vy*w + oy), (cx - ux*l + vx*w + ox, cy - uy*l + vy*w + oy)]
    xd.polygon(quad(L, Wd, S*0.008, S*0.011), fill=SL_LO + (255,))   # depth
    # three stacked slabs, each a little offset so the edges step like split slate
    for i, (t0, t1, off) in enumerate([(-1, -0.34, 0.012), (-0.34, 0.33, -0.006), (0.33, 1, 0.008)]):
        l = L + S*off
        pts = [(cx + ux*l + vx*Wd*t1, cy + uy*l + vy*Wd*t1), (cx + ux*l + vx*Wd*t0, cy + uy*l + vy*Wd*t0),
               (cx - ux*(l - S*off*1.6) + vx*Wd*t0, cy - uy*(l - S*off*1.6) + vy*Wd*t0), (cx - ux*(l - S*off*1.6) + vx*Wd*t1, cy - uy*(l - S*off*1.6) + vy*Wd*t1)]
        shade = [(112, 124, 142), (98, 110, 128), (88, 100, 118)][i]
        xd.polygon(pts, fill=shade + (255,), outline=SL_LO + (255,))
        xd.line([pts[0], pts[3]], fill=SL_HI + (200,), width=int(S*0.004))
    for k in range(4):   # a few chips and specks
        t = random.uniform(-0.8, 0.8); r = random.uniform(-0.8, 0.8)
        px, py = cx + ux*L*t + vx*Wd*r, cy + uy*L*t + vy*Wd*r
        xd.ellipse(E(px, py, S*0.005, S*0.003), fill=SL_HI + (160,))
plank(-45); plank(45)
# little legs mid-stride, and arms swinging
INK = (34, 30, 40, 255); lw = int(S*0.012)
xd.line([(cx - S*0.025, cy + S*0.09), (cx - S*0.07, cy + S*0.18)], fill=INK, width=lw)
xd.line([(cx + S*0.025, cy + S*0.09), (cx + S*0.06, cy + S*0.17)], fill=INK, width=lw)
xd.ellipse(E(cx - S*0.083, cy + S*0.185, S*0.028, S*0.015), fill=INK)
xd.ellipse(E(cx + S*0.075, cy + S*0.175, S*0.028, S*0.015), fill=INK)
# face in the middle where the planks cross
fx, fy = cx, cy - S*0.005
for sx in (-1, 1):
    xd.arc(E(fx + sx*S*0.03, fy - S*0.008, S*0.014, S*0.011), 190, 350, fill=INK, width=int(lw*0.8))   # dreamy closed eyes
    xd.ellipse(E(fx + sx*S*0.05, fy + S*0.022, S*0.016, S*0.008), fill=(236, 130, 100, 200))
xd.arc(E(fx, fy + S*0.008, S*0.03, S*0.026), 20, 160, fill=INK, width=int(lw*0.8))  # small confident smile

# soft shadow on the path, then the X, then a few wisps curling in front of it
puffs(img, [(cx - S*0.13, cy - S*0.02, S*0.06), (cx + S*0.14, cy - S*0.03, S*0.055), (cx, cy - S*0.12, S*0.05)], alpha=220)  # behind
puffs(img, [(cx + S*dx, cy + S*0.21 + S*dy, S*r) for (dx, dy, r) in
            [(-0.15, 0.01, 0.06), (-0.07, -0.01, 0.075), (0.02, -0.02, 0.08), (0.1, -0.005, 0.07), (0.17, 0.015, 0.05), (0.0, 0.035, 0.09)]])
X = X.filter(ImageFilter.GaussianBlur(S*0.0012))
img.paste(X, (0, 0), X)
puffs(img, [(cx - S*0.11, cy - S*0.12, S*0.045), (cx - S*0.155, cy - S*0.085, S*0.035),
            (cx + S*0.12, cy - S*0.115, S*0.04), (cx + S*0.165, cy - S*0.08, S*0.03)], alpha=235)   # puffs over the top logs
front = Image.new("L", (S, S), 0); fd = ImageDraw.Draw(front)
for (x, y, rx, ry, a) in [(cx - S*0.12, cy - S*0.1, S*0.08, S*0.03, 200), (cx + S*0.13, cy - S*0.11, S*0.07, S*0.028, 190),
]:
    fd.ellipse(E(x, y, rx, ry), fill=a)
front = front.filter(ImageFilter.GaussianBlur(S*0.012))
img = Image.composite(Image.new("RGB", (S, S), FOG), img, front)

noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.2)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
G["ACH"]["beat_strong"] = lambda: art
G["achievement"]("beat_strong").save(os.path.join(OUT_A, "beat_strong.png"), dpi=(72, 72))
print("ok")
