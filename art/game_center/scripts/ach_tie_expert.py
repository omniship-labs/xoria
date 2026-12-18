# Weathering the storm (tie_expert): a barrel-stave O (pirate cove marks) sits snug under a little umbrella while Thunderhead rains on it, cross but beaten to a draw.
from chars import *
random.seed(12)
img = bg("PC", 0.55, 0.62, 0.6, blur=0.006, mood="storm")
dark = Image.new("L", (S, S), 0); ImageDraw.Draw(dark).rectangle([0, 0, S, S*0.4], fill=150)
img = Image.composite(Image.new("RGB", (S, S), (64, 70, 90)), img, dark.filter(ImageFilter.GaussianBlur(S*0.08)))
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
# Thunderhead: big dark cloud top left, frowning, raining
TX, TY = S*0.58, S*0.15
cl = Image.new("L", (S, S), 0); cd = ImageDraw.Draw(cl)
for (dx, dy, r) in [(-0.15, 0.03, 0.08), (-0.07, -0.04, 0.1), (0.04, -0.05, 0.1), (0.14, 0.0, 0.08), (0.0, 0.04, 0.11), (-0.1, 0.06, 0.07), (0.1, 0.06, 0.08)]:
    cd.ellipse(E(TX + S*dx, TY + S*dy, S*r, S*r*0.85), fill=255)
cl = cl.filter(ImageFilter.GaussianBlur(S*0.01))
UX, UY = S*0.56 + S*0.11 - S*0.04, S*0.5 - S*0.2
for k in range(70):   # rain falling on the umbrella, and running off its edges
    x = TX + S*random.uniform(-0.2, 0.2); y = TY + S*random.uniform(0.09, 0.45)
    if abs(x - UX) < S*0.17 and y > UY - S*0.06: continue
    d.line([(x, y), (x - S*0.006, y + S*0.03)], fill=(170, 190, 220, 200), width=int(S*0.004))
L_.paste(Image.new("RGBA", (S, S), (70, 72, 90, 255)), (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
d = ImageDraw.Draw(L_)
for sx in (-1, 1):
    ex, ey = TX + sx*S*0.055, TY
    d.ellipse(E(ex, ey, S*0.012, S*0.012), fill=(240, 240, 250, 255))
    d.ellipse(E(ex, ey + S*0.003, S*0.006, S*0.006), fill=(20, 20, 30, 255))
    d.line([(ex - sx*S*0.02, ey - S*0.02), (ex + sx*S*0.015, ey - S*0.035)], fill=(20, 20, 30, 255), width=int(S*0.008))   # cross brows
d.arc(E(TX, TY + S*0.06, S*0.03, S*0.016), 200, 340, fill=(20, 20, 30, 255), width=int(S*0.008))
d.polygon([(TX + S*0.15, TY + S*0.06), (TX + S*0.18, TY + S*0.06), (TX + S*0.16, TY + S*0.1), (TX + S*0.185, TY + S*0.1), (TX + S*0.14, TY + S*0.16), (TX + S*0.155, TY + S*0.11), (TX + S*0.13, TY + S*0.11)], fill=(250, 220, 110, 255))
# the O: barrel staves bound with iron hoops, sitting calm under an umbrella
cx, cy = S*0.56, S*0.5
R1, R0 = S*0.1, S*0.043
legs(d, cx, cy + R1*0.9, cy + S*0.17, spread=0.022)
ring(d, cx, cy, R1, R0, (164, 112, 64, 255), (92, 60, 32, 255), (208, 160, 104, 255), seams=12, skip_bottom=False, seam_w=0.005)
for rr in (R0 + S*0.012, R1 - S*0.012):   # iron hoops
    d.ellipse(E(cx, cy, rr, rr), outline=(70, 70, 78, 255), width=int(S*0.009))
d.rectangle(E(cx, cy + (R0 + R1)/2, S*0.045, S*0.024), fill=(176, 124, 74, 255))   # a clean stave for the face
face(d, cx, cy + (R0 + R1)/2, k=0.85, eyes="happy", mouth="smile", ink=(46, 30, 20, 255))
# umbrella held over its head
hx, hy = cx + S*0.11, cy + S*0.0
d.line([(cx + R1*0.8, cy + S*0.02), (hx, hy)], fill=INK, width=int(S*0.012))
d.line([(hx, hy + S*0.02), (hx - S*0.04, cy - S*0.2)], fill=(60, 50, 44, 255), width=int(S*0.008))
ux_, uy_ = hx - S*0.04, cy - S*0.2
d.pieslice(E(ux_, uy_ + S*0.03, S*0.16, S*0.1), 180, 360, fill=(220, 70, 64, 255))
for k in range(1, 4):
    a = math.radians(180 + k*45)
    d.line([(ux_, uy_ - S*0.07 + S*0.03), (ux_ + math.cos(a)*S*0.16, uy_ + S*0.03 + math.sin(a)*S*0.1)], fill=(170, 46, 44, 255), width=int(S*0.005))
for k in range(5):
    d.chord(E(ux_ - S*0.128 + k*S*0.064, uy_ + S*0.03, S*0.032, S*0.014), 0, 180, fill=(220, 70, 64, 255))
for k in range(6):   # splashes bouncing off the top
    a = math.radians(200 + k*28); d.ellipse(E(ux_ + math.cos(a)*S*0.17, uy_ + S*0.03 + math.sin(a)*S*0.115, S*0.005, S*0.005), fill=(190, 210, 240, 230))
shadow(img, cx, cy + S*0.19, rx=0.12, col=(30, 40, 50))
finish(img, L_, "tie_expert", os.path.join(OUT_A, "tie_expert.png")); print("ok")
