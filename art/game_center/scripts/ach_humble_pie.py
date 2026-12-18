# Humble pie: a sheepish cherry pie (lose to Wisp, blossom hills), in the achievement medal frame.
import math, os, sys, random
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_A = os.path.join(HERE, "..", "achievements")
OUT_L = os.path.join(HERE, "..", "leaderboards")
sys.argv = [sys.argv[0], REPO, "/tmp/unused"]
src = open(os.path.join(HERE, "render_painted.py")).read().split("for sub in")[0]
G = {"__file__": os.path.join(HERE, "render_painted.py")}; exec(src, G)
random.seed(7)
S = 4096
def E(cx, cy, rx, ry): return [cx-rx, cy-ry, cx+rx, cy+ry]

# background: blossom hills, soft and warm
bg = G["square"](G["BH"], 0.55, 0.45, 0.95, size=S)
bg = bg.filter(ImageFilter.GaussianBlur(S*0.012))
bg = Image.blend(bg, Image.new("RGB", bg.size, (255, 222, 200)), 0.18)
img = bg.copy(); d = ImageDraw.Draw(img)

# table cloth: cream with faint blossom-pink checks, lower part
cloth = Image.new("RGB", (S, S), (246, 232, 214)); cd = ImageDraw.Draw(cloth)
for i in range(0, S, S//10):
    cd.rectangle([i, 0, i+S//20, S], fill=(240, 214, 208))
cloth2 = Image.new("RGB", (S, S), (246, 232, 214)); cd2 = ImageDraw.Draw(cloth2)
for j in range(0, S, S//14):
    cd2.rectangle([0, j, S, j+S//28], fill=(240, 214, 208))
cloth = ImageChops.multiply(cloth, cloth2)
cloth = ImageEnhance.Brightness(cloth).enhance(1.12)
# perspective-ish: squash vertically into the lower half
cloth = cloth.resize((S, int(S*0.5)), Image.LANCZOS)
cloth = cloth.filter(ImageFilter.GaussianBlur(6))
tm = Image.new("L", (S, S), 0); ImageDraw.Draw(tm).rectangle([0, int(S*0.56), S, S], fill=255)
tm = tm.filter(ImageFilter.GaussianBlur(S*0.006))
canvas = Image.new("RGB", (S, S)); canvas.paste(cloth, (0, int(S*0.5)))
img = Image.composite(canvas, img, tm); d = ImageDraw.Draw(img)

cx, cy = S*0.5, S*0.56          # pie centre (top surface)
RX, RY = S*0.30, S*0.13          # top ellipse radii
H = S*0.075                      # depth of the tin

# shadow on the cloth
sh = Image.new("L", (S, S), 0)
ImageDraw.Draw(sh).ellipse(E(cx+S*0.02, cy+H+S*0.03, RX*1.08, RY*0.9), fill=170)
sh = sh.filter(ImageFilter.GaussianBlur(S*0.02))
img.paste(Image.new("RGB", (S, S), (90, 60, 50)), (0, 0), sh); d = ImageDraw.Draw(img)

# tin wall: from top ellipse down to bottom ellipse, slightly tapered
tin_top, tin_bot = (176, 150, 132), (96, 76, 66)
for k in range(int(H)):
    t = k / H
    col = tuple(int(tin_top[i] + (tin_bot[i]-tin_top[i])*t) for i in range(3))
    r = 1 - 0.06*t
    d.ellipse(E(cx, cy + k, RX*1.03*r, RY*1.03*r), fill=col)
# fluted crust rim
CRUST, CRUST_HI, CRUST_LO = (214, 150, 72), (244, 196, 112), (150, 92, 40)
d.ellipse(E(cx, cy + S*0.012, RX*1.04, RY*1.06), fill=CRUST_LO)
n = 34
for i in range(n):
    a = 2*math.pi*i/n
    px, py = cx + RX*0.99*math.cos(a), cy + RY*0.99*math.sin(a)
    rr = S*0.034
    shade = 0.5 + 0.5*math.sin(a)  # front (bottom) darker
    col = tuple(int(CRUST_HI[j]*(1-shade*0.35) + CRUST_LO[j]*(shade*0.35)) for j in range(3))
    d.ellipse(E(px, py, rr, rr*0.62), fill=col)

# top crust, sagging: darker toward the middle
top = Image.new("RGB", (S, S), CRUST); tmk = Image.new("L", (S, S), 0)
ImageDraw.Draw(tmk).ellipse(E(cx, cy, RX*0.93, RY*0.9), fill=255)
td = ImageDraw.Draw(top)
for k in range(40):  # gradient from rim (light) to sunken centre (darker)
    t = k/39
    col = tuple(int(CRUST_HI[j]*(1-t) + (196, 128, 58)[j]*t) for j in range(3))
    td.ellipse(E(cx - S*0.01*t, cy + S*0.018*t, RX*0.93*(1-0.78*t), RY*0.9*(1-0.78*t)), fill=col)
top = top.filter(ImageFilter.GaussianBlur(S*0.004))
img.paste(top, (0, 0), tmk); d = ImageDraw.Draw(img)

# the missing slice (front right), showing cherry filling
a0, a1 = math.radians(18), math.radians(62)
p0 = (cx + S*0.02, cy + S*0.01)
pa = (cx + RX*1.02*math.cos(a0), cy + RY*1.02*math.sin(a0))
pb = (cx + RX*1.02*math.cos(a1), cy + RY*1.02*math.sin(a1))
arc = [(cx + RX*1.06*math.cos(a), cy + RY*1.1*math.sin(a) + S*0.01) for a in [a0 + (a1-a0)*i/12 for i in range(13)]]
d.polygon([p0, pa] + arc + [pb], fill=(120, 18, 34))           # deep filling
d.polygon([p0, pa, (pa[0], pa[1] + H*0.6), (p0[0], p0[1] + H*0.7)], fill=(170, 34, 48))   # cut face
d.polygon([p0, pb, (pb[0], pb[1] + H*0.6), (p0[0], p0[1] + H*0.7)], fill=(150, 26, 40))
for i in range(16):  # cherries in the cut
    t = random.random(); u = random.random()
    qx = p0[0] + (pa[0]-p0[0])*t*0.9 + (pb[0]-pa[0])*u*0.4
    qy = p0[1] + H*0.15 + (pa[1]-p0[1])*t*0.9 + H*0.4*u
    r = S*random.uniform(0.010, 0.016)
    d.ellipse(E(qx, qy, r, r), fill=(196, 30, 52)); d.ellipse(E(qx - r*0.3, qy - r*0.35, r*0.3, r*0.25), fill=(250, 150, 150))
# crust edge along the cut
d.line([pa, p0, pb], fill=CRUST_HI, width=int(S*0.012), joint="curve")

# a few cherry-juice drips from the vents and the cut
for (x, y, L) in [(cx + RX*0.15, cy + RY*0.6, 0.03)]:
    d.line([(x, y), (x + S*0.004, y + S*L)], fill=(150, 22, 40), width=int(S*0.012))
    d.ellipse(E(x + S*0.004, y + S*L, S*0.010, S*0.012), fill=(150, 22, 40))
# vent slits (sad little leaf cuts)
for (x, y, ang) in []:
    leaf = Image.new("L", (S//10, S//10), 0)
    ImageDraw.Draw(leaf).ellipse([S*0.02, S*0.042, S*0.08, S*0.058], fill=255)
    leaf = leaf.rotate(ang, Image.BICUBIC)
    img.paste(Image.new("RGB", leaf.size, (130, 24, 38)), (int(x - S/20), int(y - S/20)), leaf)
d = ImageDraw.Draw(img)

# the face: eyes squeezed shut and looking down, wobbly frown, blush, sweat drop
INK = (70, 38, 22); lw = int(S*0.011)
fx, fy = cx - S*0.09, cy - S*0.0
for sx in (-1, 1):
    ex = fx + sx*S*0.075
    d.arc(E(ex, fy - S*0.01, S*0.034, S*0.022), 200, 340, fill=INK, width=lw)        # downcast lids
    d.line([(ex - sx*S*0.012, fy - S*0.072), (ex + sx*S*0.038, fy - S*0.05)], fill=INK, width=int(lw*0.8))  # worried brows
    d.ellipse(E(ex + sx*S*0.012, fy + S*0.03, S*0.03, S*0.013), fill=(232, 120, 96))  # blush
# wobbly frown
pts = [(fx - S*0.045 + S*0.09*i/20, fy + S*0.058 - S*0.012*math.sin(math.pi*i/20) + S*0.003*math.sin(i*1.7)) for i in range(21)]
d.line(pts, fill=INK, width=lw, joint="curve")
# sweat drop
sx0, sy0 = fx + S*0.15, fy - S*0.075
d.polygon([(sx0, sy0 - S*0.035), (sx0 - S*0.016, sy0), (sx0 + S*0.016, sy0)], fill=(170, 214, 240))
d.ellipse(E(sx0, sy0 + S*0.002, S*0.016, S*0.016), fill=(170, 214, 240))
d.ellipse(E(sx0 - S*0.005, sy0 - S*0.004, S*0.004, S*0.006), fill=(245, 252, 255))

# crumbs and the slice's fork on the cloth
for i in range(14):
    x = cx + RX*random.uniform(0.75, 1.25); y = cy + H + S*random.uniform(0.01, 0.07)
    r = S*random.uniform(0.004, 0.009); d.ellipse(E(x, y, r, r*0.8), fill=CRUST)

# soften into the painted look: slight blur, texture, grade
img = img.filter(ImageFilter.GaussianBlur(S*0.0012))
noise = Image.effect_noise((S//4, S//4), 26).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.22)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))

# medal frame, same as the other achievements
G["ACH"]["humble_pie"] = lambda: art
out = G["achievement"]("humble_pie")
out.save(sys.argv[2] if False else os.path.join(OUT_A, "humble_pie.png"), dpi=(72, 72))
print("ok")
