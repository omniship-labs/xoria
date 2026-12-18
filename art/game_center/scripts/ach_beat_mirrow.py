# Beat Mirrow: an ice-block O (snowy ridge marks are ice blocks) cheers; Mirrow, the small storm cloud with one blue and one amber eye, is impressed.
import math, os, sys, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_A = os.path.join(HERE, "..", "achievements")
OUT_L = os.path.join(HERE, "..", "leaderboards")
sys.argv = [sys.argv[0], REPO, "/tmp/unused"]
src = open(os.path.join(HERE, "render_painted.py")).read().split("for sub in")[0]
G = {"__file__": os.path.join(HERE, "render_painted.py")}; exec(src, G)
random.seed(5)
S = 4096
def E(cx, cy, rx, ry): return [cx-rx, cy-ry, cx+rx, cy+ry]

img = G["square"](G["SR"], 0.36, 0.42, 0.62, size=S).filter(ImageFilter.GaussianBlur(S*0.005))
# soften the top into pale sky so Mirrow reads
sky = Image.new("L", (S, S), 0); ImageDraw.Draw(sky).rectangle([0, 0, S, S*0.22], fill=90)
sky = sky.filter(ImageFilter.GaussianBlur(S*0.07))
img = Image.composite(Image.new("RGB", (S, S), (214, 224, 238)), img, sky)

# ---- Mirrow: small dark storm cloud, top right ----
MX, MY = S*0.7, S*0.25
cl = Image.new("L", (S, S), 0); cd = ImageDraw.Draw(cl)
for (dx, dy, r) in [(-0.12, 0.03, 0.07), (-0.06, -0.04, 0.085), (0.03, -0.065, 0.095), (0.11, -0.02, 0.08), (0.15, 0.04, 0.06),
                    (-0.14, 0.07, 0.05), (0.0, 0.04, 0.1), (-0.07, 0.07, 0.07), (0.09, 0.06, 0.08)]:
    cd.ellipse(E(MX + S*dx, MY + S*dy, S*r, S*r*0.88), fill=255)
cl = cl.filter(ImageFilter.GaussianBlur(S*0.01))
d = ImageDraw.Draw(img)
INK = (30, 30, 42)
for sx in (-1, 1):   # little feet
    d.rounded_rectangle([MX + sx*S*0.06 - S*0.016, MY + S*0.1, MX + sx*S*0.06 + S*0.016, MY + S*0.15], radius=int(S*0.014), fill=(46, 40, 40))
body = Image.new("RGB", (S, S), (98, 100, 116))
hi = Image.new("L", (S, S), 0); ImageDraw.Draw(hi).ellipse(E(MX - S*0.03, MY - S*0.09, S*0.15, S*0.06), fill=160)
hi = hi.filter(ImageFilter.GaussianBlur(S*0.03))
body.paste(Image.new("RGB", (S, S), (150, 152, 166)), (0, 0), hi)
lo = Image.new("L", (S, S), 0); ImageDraw.Draw(lo).ellipse(E(MX, MY + S*0.1, S*0.22, S*0.06), fill=150)
lo = lo.filter(ImageFilter.GaussianBlur(S*0.03))
body.paste(Image.new("RGB", (S, S), (62, 62, 78)), (0, 0), lo)
img.paste(body, (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
d = ImageDraw.Draw(img)
for sx, col in ((-1, (70, 150, 235)), (1, (236, 162, 52))):   # one blue eye, one amber eye, wide with surprise
    ex, ey = MX + sx*S*0.048, MY - S*0.005
    d.ellipse(E(ex, ey, S*0.026, S*0.026), fill=(250, 250, 255))
    d.ellipse(E(ex, ey + S*0.004, S*0.018, S*0.018), fill=col)
    d.ellipse(E(ex, ey + S*0.004, S*0.008, S*0.008), fill=INK)
    d.ellipse(E(ex - S*0.007, ey - S*0.005, S*0.005, S*0.005), fill=(255, 255, 255))
    d.arc(E(ex, ey - S*0.035, S*0.022, S*0.012), 200, 340, fill=INK, width=int(S*0.006))   # raised brows
    d.ellipse(E(ex + sx*S*0.03, ey + S*0.035, S*0.014, S*0.007), fill=(170, 120, 150))
d.ellipse(E(MX, MY + S*0.045, S*0.012, S*0.015), fill=INK)                                # little "oh!"
# a tiny flicker inside and a few snowflakes falling from it
d.line([(MX + S*0.11, MY + S*0.07), (MX + S*0.125, MY + S*0.095), (MX + S*0.112, MY + S*0.097), (MX + S*0.128, MY + S*0.125)],
       fill=(250, 236, 150), width=int(S*0.006))
for k in range(9):
    fx_, fy_ = MX + S*random.uniform(-0.14, 0.14), MY + S*random.uniform(0.17, 0.32)
    r = S*random.uniform(0.004, 0.008)
    d.ellipse(E(fx_, fy_, r, r), fill=(250, 252, 255))

# ---- the O: a ring of cut ice blocks with a face on its lower band, arms up ----
O = Image.new("RGBA", (S, S), (0, 0, 0, 0)); od = ImageDraw.Draw(O)
cx, cy = S*0.36, S*0.47
R1, R0 = S*0.135, S*0.058
# warm lantern light glowing through the ice
glow = Image.new("L", (S, S), 0); ImageDraw.Draw(glow).ellipse(E(cx, cy, R1*0.95, R1*0.95), fill=200)
glow = glow.filter(ImageFilter.GaussianBlur(S*0.03))
img.paste(Image.new("RGB", (S, S), (255, 214, 150)), (0, 0), glow.point(lambda v: int(v*0.55)))
# arms raised in a cheer, legs below (drawn first so the ring sits on top)
ARM = (70, 92, 120, 255); lw = int(S*0.012)
od.line([(cx - R1*0.9, cy - S*0.01), (cx - R1*1.45, cy - S*0.11)], fill=ARM, width=lw)
od.line([(cx + R1*0.9, cy - S*0.01), (cx + R1*1.45, cy - S*0.11)], fill=ARM, width=lw)
for sx in (-1, 1):
    od.ellipse(E(cx + sx*R1*1.48, cy - S*0.12, S*0.02, S*0.02), fill=(196, 72, 66, 255))   # red mittens
    od.line([(cx + sx*S*0.04, cy + R1*0.92), (cx + sx*S*0.055, cy + S*0.19)], fill=ARM, width=lw)
    od.ellipse(E(cx + sx*S*0.065, cy + S*0.195, S*0.03, S*0.016), fill=(196, 72, 66, 255))  # red boots
# ring body
ICE, ICE_HI, ICE_LO = (178, 216, 240, 255), (244, 252, 255, 255), (92, 144, 186, 255)
od.ellipse(E(cx + S*0.008, cy + S*0.012, R1, R1), fill=(96, 140, 176, 255))   # depth
od.ellipse(E(cx, cy, R1, R1), fill=ICE)
od.ellipse(E(cx, cy, R0, R0), fill=(0, 0, 0, 0))
# shading inside the hole edge, highlight on upper left of the outside
od.arc(E(cx, cy, R0 + S*0.004, R0 + S*0.004), 200, 380, fill=ICE_LO, width=int(S*0.01))
od.arc(E(cx, cy, R1 - S*0.01, R1 - S*0.01), 190, 280, fill=ICE_HI, width=int(S*0.012))
# seams between the blocks
N = 10
for k in range(N):
    a = math.radians(k*360/N + 18)
    if 60 < math.degrees(a) % 360 < 120: continue   # leave the lower band clean for the face
    od.line([(cx + math.cos(a)*R0, cy + math.sin(a)*R0), (cx + math.cos(a)*R1, cy + math.sin(a)*R1)], fill=ICE_LO, width=int(S*0.009))
    b = a + math.radians(6)
    od.line([(cx + math.cos(b)*(R0 + S*0.015), cy + math.sin(b)*(R0 + S*0.015)), (cx + math.cos(b)*(R1 - S*0.02), cy + math.sin(b)*(R1 - S*0.02))],
            fill=ICE_HI, width=int(S*0.004))
# snow cap on top
cap = Image.new("L", (S, S), 0); capd = ImageDraw.Draw(cap)
capd.ellipse(E(cx, cy - S*0.002, R1 + S*0.006, R1 + S*0.006), fill=255)
capd.ellipse(E(cx, cy, R0 + S*0.03, R0 + S*0.03), fill=0)
capd.rectangle([0, cy - R1*0.45, S, S], fill=0)
for k in range(7):   # lumpy lower edge of the snow
    a = math.radians(200 + k*23); rr = (R0 + R1)/2 + S*0.01
    capd.ellipse(E(cx + math.cos(a)*rr, cy + math.sin(a)*rr + S*0.012, S*0.022, S*0.018), fill=255 if math.sin(a) < -0.35 else 0)
cap = cap.filter(ImageFilter.GaussianBlur(S*0.002))
O.paste(Image.new("RGBA", (S, S), (252, 253, 255, 255)), (0, 0), cap)
warm = Image.new("L", (S, S), 0); ImageDraw.Draw(warm).ellipse(E(cx + S*0.02, cy + S*0.03, R1*0.8, R1*0.8), fill=120)
warm = warm.filter(ImageFilter.GaussianBlur(S*0.03))
ringm = O.split()[3]
O.paste(Image.new("RGBA", (S, S), (255, 222, 170, 255)), (0, 0), ImageChops.multiply(warm, ringm).point(lambda v: int(v*0.6)))
od = ImageDraw.Draw(O)
# face on the lower band
fx, fy = cx, cy + (R0 + R1)/2 - S*0.004
FI = (34, 44, 66, 255)
for sx in (-1, 1):
    od.ellipse(E(fx + sx*S*0.028, fy - S*0.008, S*0.008, S*0.011), fill=FI)
    od.ellipse(E(fx + sx*S*0.028 + S*0.003, fy - S*0.013, S*0.003, S*0.003), fill=(255, 255, 255, 255))
    od.ellipse(E(fx + sx*S*0.05, fy + S*0.012, S*0.013, S*0.006), fill=(240, 150, 160, 220))
od.chord(E(fx, fy + S*0.006, S*0.02, S*0.02), 0, 180, fill=FI)
od.chord(E(fx, fy + S*0.019, S*0.012, S*0.008), 0, 180, fill=(220, 100, 110, 255))
for (sx_, sy_, r) in [(-0.2, -0.17, 0.02), (0.2, -0.19, 0.016), (-0.23, 0.0, 0.013)]:   # sparkles
    px, py = cx + S*sx_, cy + S*sy_
    od.polygon([(px, py - r*S), (px + r*S*0.28, py), (px, py + r*S), (px - r*S*0.28, py)], fill=(255, 240, 170, 255))
    od.polygon([(px - r*S, py), (px, py + r*S*0.28), (px + r*S, py), (px, py - r*S*0.28)], fill=(255, 240, 170, 255))

sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse(E(cx, cy + S*0.21, S*0.13, S*0.022), fill=110)
sh = sh.filter(ImageFilter.GaussianBlur(S*0.015))
img.paste(Image.new("RGB", (S, S), (120, 140, 170)), (0, 0), sh)
O = O.filter(ImageFilter.GaussianBlur(S*0.0012))
img.paste(O, (0, 0), O)

noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.18)
art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
G["ACH"]["beat_mirrow"] = lambda: art
G["achievement"]("beat_mirrow").save(os.path.join(OUT_A, "beat_mirrow.png"), dpi=(72, 72))
print("ok")
