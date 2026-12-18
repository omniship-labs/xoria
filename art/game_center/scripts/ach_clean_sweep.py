# Not a single land (clean_sweep): an X of ship planks (pirate cove marks are barrels and ship planks) sweeping its board spotless.
import math, os, sys, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_A = os.path.join(HERE, "..", "achievements")
OUT_L = os.path.join(HERE, "..", "leaderboards")
sys.argv = [sys.argv[0], REPO, "/tmp/unused"]
src = open(os.path.join(HERE, "render_painted.py")).read().split("for sub in")[0]
G = {"__file__": os.path.join(HERE, "render_painted.py")}; exec(src, G)
random.seed(8)
S = 4096
def E(cx, cy, rx, ry): return [cx-rx, cy-ry, cx+rx, cy+ry]

img = G["square"](G["PC"], 0.6, 0.6, 0.62, size=S).filter(ImageFilter.GaussianBlur(S*0.005))
d = ImageDraw.Draw(img)
cx, cy = S*0.52, S*0.4
L, Wd = S*0.135, S*0.043
X = Image.new("RGBA", (S, S), (0, 0, 0, 0)); xd = ImageDraw.Draw(X)
PL, PL_HI, PL_LO = (150, 104, 66), (196, 150, 104), (88, 58, 34)
INK = (52, 32, 22, 255); lw = int(S*0.012)

# broom (behind the X): handle from the X's right hand down to bristles on the deck at lower left
hx, hy = cx + S*0.15, cy - S*0.02
bx, by = cx - S*0.2, cy + S*0.19
xd.line([(hx, hy), (bx, by)], fill=(190, 140, 80, 255), width=int(S*0.012))
ux, uy = (bx - hx), (by - hy); n = math.hypot(ux, uy); ux, uy = ux/n, uy/n; vx, vy = -uy, ux
br = [(bx + vx*S*0.03, by + vy*S*0.03), (bx - vx*S*0.03, by - vy*S*0.03),
      (bx + ux*S*0.08 - vx*S*0.06, by + uy*S*0.08 - vy*S*0.06), (bx + ux*S*0.08 + vx*S*0.06, by + uy*S*0.08 + vy*S*0.06)]
xd.polygon(br, fill=(222, 182, 92, 255))
for t in range(-5, 6):
    xd.line([(bx + vx*S*0.005*t, by + vy*S*0.005*t), (bx + ux*S*0.08 + vx*S*0.011*t, by + uy*S*0.08 + vy*S*0.011*t)], fill=(176, 132, 58, 255), width=int(S*0.003))
xd.line([br[0], br[1]], fill=(170, 60, 50, 255), width=int(S*0.012))   # red band

# legs, planted, one bent as it sweeps
xd.line([(cx - S*0.025, cy + S*0.09), (cx - S*0.06, cy + S*0.18)], fill=INK, width=lw)
xd.line([(cx + S*0.025, cy + S*0.09), (cx + S*0.05, cy + S*0.18)], fill=INK, width=lw)
xd.ellipse(E(cx - S*0.073, cy + S*0.185, S*0.028, S*0.015), fill=INK)
xd.ellipse(E(cx + S*0.063, cy + S*0.185, S*0.028, S*0.015), fill=INK)

def plank(ang):
    a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
    pts = [(cx + ux*L + vx*Wd, cy + uy*L + vy*Wd), (cx + ux*L - vx*Wd, cy + uy*L - vy*Wd),
           (cx - ux*L - vx*Wd, cy - uy*L - vy*Wd), (cx - ux*L + vx*Wd, cy - uy*L + vy*Wd)]
    xd.polygon([(p[0]+S*0.008, p[1]+S*0.01) for p in pts], fill=PL_LO + (255,))
    xd.polygon(pts, fill=PL + (255,))
    # two boards side by side, with a seam and long grain
    xd.line([(cx + ux*L, cy + uy*L), (cx - ux*L, cy - uy*L)], fill=PL_LO + (255,), width=int(S*0.005))
    for t in (-0.55, 0.45):
        xd.line([(cx + ux*L*0.9 + vx*Wd*t, cy + uy*L*0.9 + vy*Wd*t), (cx + ux*L*0.2 + vx*Wd*t, cy + uy*L*0.2 + vy*Wd*t)], fill=PL_LO + (130,), width=int(S*0.003))
    xd.line([pts[0], pts[3]], fill=PL_HI + (255,), width=int(S*0.007))
    for e in (1, -1):   # square ends with iron nails
        for t in (-0.5, 0.5):
            px, py = cx + e*ux*L*0.88 + vx*Wd*t, cy + e*uy*L*0.88 + vy*Wd*t
            xd.ellipse(E(px, py, S*0.006, S*0.006), fill=(60, 60, 66, 255))
plank(-45); plank(45)
# arms: right hand holds the broom high, left hand lower down the handle
for (ax, ay, tx, ty) in [(cx + S*0.06, cy - S*0.005, hx, hy), (cx - S*0.06, cy + S*0.02, cx + (bx-cx)*0.2 + S*0.0, cy + S*0.09)]:
    xd.line([(ax, ay), (tx, ty)], fill=INK, width=lw)
    xd.ellipse(E(tx, ty, S*0.014, S*0.014), fill=INK)
# face
fx, fy = cx, cy - S*0.012
for sx in (-1, 1):
    xd.arc(E(fx + sx*S*0.034, fy - S*0.006, S*0.016, S*0.013), 190, 350, fill=INK, width=int(lw*0.75))   # happy closed eyes
    xd.ellipse(E(fx + sx*S*0.05, fy + S*0.02, S*0.015, S*0.008), fill=(236, 130, 100, 210))
xd.chord(E(fx, fy + S*0.01, S*0.027, S*0.027), 0, 180, fill=INK)
xd.chord(E(fx, fy + S*0.024, S*0.016, S*0.01), 0, 180, fill=(220, 100, 90, 255))
# dust puff swept away to the left, sparkles on the clean deck behind
dust = Image.new("L", (S, S), 0); dd = ImageDraw.Draw(dust)
for (dx, dy, r) in [(-0.3, 0.24, 0.035), (-0.34, 0.21, 0.028), (-0.27, 0.2, 0.022), (-0.37, 0.25, 0.02)]:
    dd.ellipse(E(cx + S*dx, cy + S*dy, S*r, S*r), fill=170)
dust = dust.filter(ImageFilter.GaussianBlur(S*0.01))
img.paste(Image.new("RGB", (S, S), (230, 214, 186)), (0, 0), dust)
sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse(E(cx, cy + S*0.2, S*0.13, S*0.022), fill=110)
sh = sh.filter(ImageFilter.GaussianBlur(S*0.015))
img.paste(Image.new("RGB", (S, S), (40, 50, 50)), (0, 0), sh)
for (sx_, sy_, r) in [(0.2, 0.12, 0.022), (0.27, 0.05, 0.016), (0.16, -0.17, 0.018), (-0.2, -0.15, 0.014), (0.3, 0.2, 0.012)]:
    px, py = cx + S*sx_, cy + S*sy_
    xd.polygon([(px, py - r*S), (px + r*S*0.28, py), (px, py + r*S), (px - r*S*0.28, py)], fill=(255, 244, 180, 255))
    xd.polygon([(px - r*S, py), (px, py + r*S*0.28), (px + r*S, py), (px, py - r*S*0.28)], fill=(255, 244, 180, 255))
X = X.filter(ImageFilter.GaussianBlur(S*0.0012))
img.paste(X, (0, 0), X)

noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.18)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
G["ACH"]["clean_sweep"] = lambda: art
G["achievement"]("clean_sweep").save(os.path.join(OUT_A, "clean_sweep.png"), dpi=(72, 72))
print("ok")
