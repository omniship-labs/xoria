# First win (first_win): an X piled from blossom petals (blossom hills marks) jumps for joy, holding up a tiny flag, petals flying.
from chars import *
random.seed(14)
img = bg("BH", 0.3, 0.38, 0.6, blur=0.005)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.5, S*0.4
L, Wd = S*0.13, S*0.048
# jumping legs, tucked
d.line([(cx - S*0.025, cy + S*0.09), (cx - S*0.06, cy + S*0.14)], fill=INK, width=int(S*0.012))
d.line([(cx - S*0.06, cy + S*0.14), (cx - S*0.03, cy + S*0.17)], fill=INK, width=int(S*0.012))
d.line([(cx + S*0.025, cy + S*0.09), (cx + S*0.06, cy + S*0.14)], fill=INK, width=int(S*0.012))
d.line([(cx + S*0.06, cy + S*0.14), (cx + S*0.03, cy + S*0.17)], fill=INK, width=int(S*0.012))
for sx in (-1, 1): d.ellipse(E(cx + sx*S*0.03, cy + S*0.175, S*0.024, S*0.013), fill=INK)
# arms up, one holding a tiny flag
arm(d, cx - S*0.08, cy - S*0.02, cx - S*0.2, cy - S*0.15)
arm(d, cx + S*0.08, cy - S*0.02, cx + S*0.2, cy - S*0.15)
d.line([(cx + S*0.2, cy - S*0.12), (cx + S*0.2, cy - S*0.3)], fill=(110, 80, 50, 255), width=int(S*0.007))
d.polygon([(cx + S*0.2, cy - S*0.3), (cx + S*0.3, cy - S*0.27), (cx + S*0.2, cy - S*0.24)], fill=(250, 214, 90, 255))
# the X: a soft heap of petals in the shape of a cross
mask = Image.new("L", (S, S), 0); md = ImageDraw.Draw(mask)
for ang in (-45, 45):
    a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
    md.polygon([(cx + ux*L + vx*Wd, cy + uy*L + vy*Wd), (cx + ux*L - vx*Wd, cy + uy*L - vy*Wd), (cx - ux*L - vx*Wd, cy - uy*L - vy*Wd), (cx - ux*L + vx*Wd, cy - uy*L + vy*Wd)], fill=255)
    for e in (1, -1): md.ellipse(E(cx + e*ux*L, cy + e*uy*L, Wd, Wd), fill=255)
base = Image.new("RGBA", (S, S), (236, 160, 186, 255))
sh = mask.filter(ImageFilter.GaussianBlur(S*0.004))
L_.paste(Image.new("RGBA", (S, S), (190, 110, 140, 255)), (int(S*0.007), int(S*0.009)), sh)
L_.paste(base, (0, 0), mask)
pet = Image.new("RGBA", (S, S), (0, 0, 0, 0)); pd = ImageDraw.Draw(pet)
cols = [(250, 214, 226, 255), (244, 186, 206, 255), (255, 240, 244, 255), (226, 140, 170, 255)]
for k in range(900):
    x = cx + S*random.uniform(-0.17, 0.17); y = cy + S*random.uniform(-0.17, 0.17)
    r = S*random.uniform(0.006, 0.012); a = random.uniform(0, 3.14)
    pd.ellipse(E(x, y, r, r*0.6), fill=random.choice(cols))
pet_m = ImageChops.multiply(pet.split()[3], mask)
L_.paste(pet, (0, 0), pet_m)
d = ImageDraw.Draw(L_)
face(d, cx, cy - S*0.004, k=1.0, eyes="happy", mouth="grin", ink=(70, 30, 44, 255))
for k in range(40):   # petals flying round it
    x = cx + S*random.uniform(-0.34, 0.34); y = cy + S*random.uniform(-0.3, 0.16)
    if abs(x - cx) < S*0.18 and abs(y - cy) < S*0.18: continue
    r = S*random.uniform(0.006, 0.011); d.ellipse(E(x, y, r, r*0.6), fill=random.choice(cols))
for (sx_, sy_, r) in [(-0.28, -0.22, 0.02), (0.05, -0.27, 0.016), (-0.1, -0.2, 0.012)]:
    sparkle(d, cx + S*sx_, cy + S*sy_, r)
shadow(img, cx, cy + S*0.24, rx=0.1, col=(60, 50, 50))
finish(img, L_, "first_win", os.path.join(OUT_A, "first_win.png")); print("ok")
