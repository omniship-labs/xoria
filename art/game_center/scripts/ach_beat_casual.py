# Through the mist: a little wooden X striding out of parting mist in the pine wood, in the medal frame.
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
bg = G["square"](G["PW_SLANT"], 0.48, 0.5, 0.95, size=S)
bg = bg.filter(ImageFilter.GaussianBlur(S*0.003))
bg = Image.blend(bg, Image.new("RGB", bg.size, (200, 214, 224)), 0.12)

# mist: thick white everywhere except a clearing that opens around the path in the middle
FOG = (236, 240, 244)
m = Image.new("L", (S, S), 235)
md = ImageDraw.Draw(m)
md.ellipse(E(S*0.5, S*0.6, S*0.24, S*0.34), fill=40)     # the parted clearing
md.ellipse(E(S*0.5, S*0.42, S*0.12, S*0.14), fill=110)   # still a little hazy far behind
m = m.filter(ImageFilter.GaussianBlur(S*0.06))
# drifting wisps
w = Image.new("L", (S, S), 0); wd = ImageDraw.Draw(w)
for i in range(40):
    x = random.uniform(0, S); y = random.uniform(S*0.15, S*0.95)
    if abs(x - S*0.5) < S*0.18 and y > S*0.35: x += math.copysign(S*0.22, x - S*0.5)
    wd.ellipse(E(x, y, S*random.uniform(0.08, 0.22), S*random.uniform(0.02, 0.05)), fill=random.randint(60, 140))
w = w.filter(ImageFilter.GaussianBlur(S*0.02))
m = ImageChops.lighter(m, w)
img = Image.composite(Image.new("RGB", (S, S), FOG), bg, m)

# Mist: a soft cloud with a face behind the X, dizzy and out-walked (a stand-in look until Mist is painted)
cl = Image.new("L", (S, S), 0); cdl = ImageDraw.Draw(cl)
MX, MY = S*0.5, S*0.2
for (dx, dy, r) in [(-0.17, 0.03, 0.09), (-0.08, -0.04, 0.11), (0.04, -0.06, 0.12), (0.15, -0.01, 0.1), (0.22, 0.05, 0.07),
                    (-0.22, 0.07, 0.06), (0.0, 0.05, 0.12), (-0.11, 0.07, 0.08), (0.12, 0.07, 0.09)]:
    cdl.ellipse(E(MX + S*dx, MY + S*dy, S*r, S*r*0.85), fill=255)
cl = cl.filter(ImageFilter.GaussianBlur(S*0.012))
body = Image.new("RGB", (S, S), (248, 250, 252))
shade = Image.new("L", (S, S), 0); ImageDraw.Draw(shade).ellipse(E(MX, MY + S*0.12, S*0.3, S*0.08), fill=90)
shade = shade.filter(ImageFilter.GaussianBlur(S*0.03))
body.paste(Image.new("RGB", (S, S), (196, 206, 220)), (0, 0), shade)
rim = cl.filter(ImageFilter.GaussianBlur(S*0.012)).point(lambda v: int(v*0.75))
img.paste(Image.new("RGB", (S, S), (150, 164, 186)), (int(S*0.006), int(S*0.014)), rim)
img.paste(body, (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
fd0 = ImageDraw.Draw(img); MI = (96, 108, 130); mlw = int(S*0.009)
for sx in (-1, 1):   # dizzy swirl eyes
    ex, ey = MX + sx*S*0.06, MY + S*0.0
    fd0.line([(ex + sx*S*0.022, ey - S*0.018), (ex - sx*S*0.012, ey), (ex + sx*S*0.022, ey + S*0.018)], fill=MI, width=mlw, joint="curve")
    fd0.ellipse(E(ex + sx*S*0.03, ey + S*0.045, S*0.018, S*0.009), fill=(214, 190, 214))
fd0.ellipse(E(MX, MY + S*0.06, S*0.016, S*0.02), outline=MI, width=mlw)   # a small 'oh'

# the X: two crossed wooden planks with a face, mid-stride
X = Image.new("RGBA", (S, S), (0, 0, 0, 0)); xd = ImageDraw.Draw(X)
cx, cy = S*0.5, S*0.49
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
# the O: a ring of short logs, joined at cut log ends, with a face on its lowest log
N = 8; RC = S*0.112; LW = S*0.032
pts = [(cx + RC*math.cos(math.radians(90 + k*360/N + 22.5)), cy + RC*math.sin(math.radians(90 + k*360/N + 22.5))) for k in range(N)]
def log(p, q):
    ux, uy = q[0]-p[0], q[1]-p[1]; n = math.hypot(ux, uy); ux, uy = ux/n, uy/n; vx, vy = -uy, ux
    quad = [(p[0] + vx*LW, p[1] + vy*LW), (q[0] + vx*LW, q[1] + vy*LW), (q[0] - vx*LW, q[1] - vy*LW), (p[0] - vx*LW, p[1] - vy*LW)]
    xd.polygon([(a + S*0.007, b + S*0.009) for a, b in quad], fill=WOOD_LO + (255,))
    xd.polygon(quad, fill=WOOD + (255,))
    for t in (-0.45, 0.1, 0.5):
        xd.line([(p[0] + ux*n*0.2 + vx*LW*t, p[1] + uy*n*0.2 + vy*LW*t), (p[0] + ux*n*0.75 + vx*LW*t, p[1] + uy*n*0.75 + vy*LW*t)],
                fill=WOOD_LO + (150,), width=int(S*0.004))
    hx, hy = (-vx, -vy) if (-vy) < 0 else (vx, vy)
    xd.line([(p[0] + hx*LW*0.8, p[1] + hy*LW*0.8), (q[0] + hx*LW*0.8, q[1] + hy*LW*0.8)], fill=WOOD_HI + (255,), width=int(S*0.007))
INK = (64, 36, 20, 255); lw = int(S*0.012)
# legs first, under the ring
xd.line([(cx - S*0.035, cy + RC*0.95), (cx - S*0.07, cy + S*0.2)], fill=INK, width=lw)
xd.line([(cx + S*0.035, cy + RC*0.95), (cx + S*0.06, cy + S*0.19)], fill=INK, width=lw)
xd.ellipse(E(cx - S*0.083, cy + S*0.205, S*0.028, S*0.015), fill=INK)
xd.ellipse(E(cx + S*0.075, cy + S*0.195, S*0.028, S*0.015), fill=INK)
for k in range(N): log(pts[k], pts[(k + 1) % N])
for (px, py) in pts:   # cut log ends at the joints
    if py > cy + RC*0.5: continue
    xd.ellipse(E(px, py, LW*1.05, LW*1.05), fill=(226, 180, 120, 255), outline=WOOD_LO + (255,), width=int(S*0.003))
    for rr in (0.68, 0.38, 0.12): xd.ellipse(E(px, py, LW*rr, LW*rr), outline=WOOD_LO + (200,), width=int(S*0.003))
# the lowest log runs right through, longer, so the face has room
lo_k = max(range(N), key=lambda k: pts[k][1] + pts[(k + 1) % N][1])
p, q = pts[lo_k], pts[(lo_k + 1) % N]
dx, dy = q[0] - p[0], q[1] - p[1]
log((p[0] - dx*0.25, p[1] - dy*0.25), (q[0] + dx*0.25, q[1] + dy*0.25))
for (px, py) in ((p[0] - dx*0.25, p[1]), (q[0] + dx*0.25, q[1])):
    xd.ellipse(E(px, py, LW*1.05, LW*1.05), fill=(226, 180, 120, 255), outline=WOOD_LO + (255,), width=int(S*0.003))
    for rr in (0.68, 0.38, 0.12): xd.ellipse(E(px, py, LW*rr, LW*rr), outline=WOOD_LO + (200,), width=int(S*0.003))
# face on the lowest log
fx, fy = cx, cy + RC*math.cos(math.radians(22.5)) - S*0.002
for sx in (-1, 1):
    xd.ellipse(E(fx + sx*S*0.02, fy - S*0.008, S*0.008, S*0.011), fill=INK)
    xd.ellipse(E(fx + sx*S*0.02 + S*0.003, fy - S*0.012, S*0.003, S*0.003), fill=(255, 255, 255, 255))
    xd.line([(fx + sx*S*0.031, fy - S*0.032), (fx + sx*S*0.01, fy - S*0.027)], fill=INK, width=int(lw*0.55))   # determined brows
    xd.ellipse(E(fx + sx*S*0.033, fy + S*0.012, S*0.01, S*0.005), fill=(236, 130, 100, 200))
xd.arc(E(fx, fy + S*0.004, S*0.014, S*0.012), 20, 160, fill=INK, width=int(lw*0.6))

# soft shadow on the path, then the X, then a few wisps curling in front of it
sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse(E(cx, cy + S*0.2, S*0.13, S*0.025), fill=120)
sh = sh.filter(ImageFilter.GaussianBlur(S*0.015))
img.paste(Image.new("RGB", (S, S), (40, 48, 40)), (0, 0), sh)
X = X.filter(ImageFilter.GaussianBlur(S*0.0012))
img.paste(X, (0, 0), X)
front = Image.new("L", (S, S), 0); fd = ImageDraw.Draw(front)
for (x, y, rx, ry, a) in [(cx - S*0.3, cy + S*0.22, S*0.12, S*0.025, 150), (cx + S*0.3, cy + S*0.16, S*0.11, S*0.022, 130),
                          (cx + S*0.28, cy + S*0.3, S*0.1, S*0.02, 120)]:
    fd.ellipse(E(x, y, rx, ry), fill=a)
front = front.filter(ImageFilter.GaussianBlur(S*0.012))
img = Image.composite(Image.new("RGB", (S, S), FOG), img, front)

noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.2)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
G["ACH"]["beat_casual"] = lambda: art
G["achievement"]("beat_casual").save(os.path.join(OUT_A, "beat_casual.png"), dpi=(72, 72))
print("ok")
