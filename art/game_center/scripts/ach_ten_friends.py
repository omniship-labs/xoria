# Ten friends (ten_friends): a rune-stone O (standing stones marks) waves, with ten little X and O friends from every land.
from chars import *
random.seed(6)
img = bg("SS", 0.48, 0.55, 0.62, blur=0.005)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.5, S*0.27
ST, ST_LO, ST_HI = (150, 146, 156, 255), (84, 80, 96, 255), (196, 192, 204, 255)
R1, R0 = S*0.095, S*0.041
arm(d, cx + R1*0.85, cy - S*0.01, cx + S*0.16, cy - S*0.09, col=(70, 62, 82, 255))     # waving
arm(d, cx - R1*0.85, cy + S*0.02, cx - S*0.17, cy + S*0.07, col=(70, 62, 82, 255))
legs(d, cx, cy + R1*0.9, cy + S*0.165, spread=0.025, boot=(70, 62, 82, 255), col=(70, 62, 82, 255))
ring(d, cx, cy, R1, R0, ST, ST_LO, ST_HI, seams=8, seam_w=0.007)
# glowing runes on the stones
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
for k in range(6):
    a = math.radians(-150 + k*42)
    if 50 < math.degrees(a) % 360 < 130: continue
    r = (R0 + R1)/2; px, py = cx + math.cos(a)*r, cy + math.sin(a)*r
    for seg in [((0, -1), (0, 1)), ((0, -0.2), (0.7, -0.9)), ((0, 0.3), (-0.6, 0.9))][:random.randint(2, 3)]:
        gd.line([(px + seg[0][0]*S*0.012, py + seg[0][1]*S*0.012), (px + seg[1][0]*S*0.012, py + seg[1][1]*S*0.012)], fill=(255, 140, 220, 255), width=int(S*0.005))
L_.paste(glow.filter(ImageFilter.GaussianBlur(S*0.006)), (0, 0), glow.filter(ImageFilter.GaussianBlur(S*0.006)))
L_.paste(glow, (0, 0), glow)
face(d, cx, cy + (R0 + R1)/2, k=0.85, eyes="happy", mouth="grin", ink=(44, 34, 56, 255))
# ten little friends, each a mark from a land, in a curve below
MATS = [((176, 116, 62, 255), (112, 70, 34, 255)), ((182, 218, 240, 255), (92, 144, 186, 255)), ((104, 116, 134, 255), (52, 60, 74, 255)),
        ((168, 92, 52, 255), (92, 46, 26, 255)), ((222, 182, 96, 255), (150, 112, 46, 255)), ((150, 104, 66, 255), (88, 58, 34, 255)),
        ((246, 190, 206, 255), (196, 120, 150, 255)), ((96, 140, 70, 255), (52, 84, 40, 255)), ((150, 146, 156, 255), (84, 80, 96, 255)),
        ((200, 176, 120, 255), (130, 104, 60, 255))]
pos = [(0.24, 0.48), (0.37, 0.48), (0.5, 0.49), (0.63, 0.48), (0.76, 0.48), (0.25, 0.6), (0.37, 0.61), (0.63, 0.61), (0.75, 0.6), (0.5, 0.6)]
for i, ((px, py), (base, lo)) in enumerate(zip(pos, MATS)):
    px, py = S*px, S*py; s = S*0.04
    d.line([(px - s*0.3, py + s*0.8), (px - s*0.45, py + s*1.35)], fill=INK, width=int(S*0.006))
    d.line([(px + s*0.3, py + s*0.8), (px + s*0.45, py + s*1.35)], fill=INK, width=int(S*0.006))
    if i % 2 == 0:   # a little X
        for ang in (-45, 45):
            a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux; l, w = s, s*0.32
            pts = [(px + ux*l + vx*w, py + uy*l + vy*w), (px + ux*l - vx*w, py + uy*l - vy*w), (px - ux*l - vx*w, py - uy*l - vy*w), (px - ux*l + vx*w, py - uy*l + vy*w)]
            d.polygon([(a_ + S*0.004, b_ + S*0.005) for a_, b_ in pts], fill=lo); d.polygon(pts, fill=base)
        fy = py
    else:            # a little O
        d.ellipse(E(px + S*0.004, py + S*0.005, s, s), fill=lo); d.ellipse(E(px, py, s, s), fill=base); d.ellipse(E(px, py, s*0.42, s*0.42), fill=(0, 0, 0, 0))
        fy = py + s*0.7
    face(d, px, fy, k=0.42, eyes="dot" if i % 3 else "happy", mouth="smile", blush=True)
    # every friend waves one little arm
    sx = -1 if px < cx else 1
    d.line([(px + sx*s*0.8, py), (px + sx*s*1.3, py - s*0.7)], fill=INK, width=int(S*0.006))
for (sx_, sy_, r) in [(-0.25, -0.2, 0.018), (0.28, -0.24, 0.016), (0.0, -0.22, 0.014)]:
    sparkle(d, cx + S*sx_, cy + S*sy_, r)
finish(img, L_, "ten_friends", os.path.join(OUT_A, "ten_friends.png")); print("ok")
