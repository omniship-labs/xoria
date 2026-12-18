# Wisp away (beat_beginner): a log X in the pine wood meadow waves a hanky as Wisp, a tiny smiling puff, floats off home.
from chars import *
random.seed(23)
img = bg("PW_TIE", 0.5, 0.55, 0.7, blur=0.005)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.4, S*0.47
L, Wd = S*0.115, S*0.04
WOOD, WOOD_LO, WOOD_HI = (176, 116, 62, 255), (112, 70, 34, 255), (218, 160, 96, 255)
def ends(d, ux, uy, vx, vy):
    for e in (1, -1):
        ex, ey = cx + e*ux*L, cy + e*uy*L
        d.ellipse(E(ex, ey, Wd, Wd), fill=(226, 180, 120, 255))
        for rr in (0.7, 0.42, 0.15): d.ellipse(E(ex, ey, Wd*rr, Wd*rr), outline=WOOD_LO, width=int(S*0.003))
legs(d, cx, cy + S*0.08, cy + S*0.17, spread=0.025)
cross(d, cx, cy, L, Wd, WOOD, WOOD_LO, WOOD_HI, ends=ends)
arm(d, cx + S*0.07, cy - S*0.01, cx + S*0.17, cy - S*0.12)
d.polygon([(cx + S*0.165, cy - S*0.13), (cx + S*0.215, cy - S*0.14), (cx + S*0.225, cy - S*0.09), (cx + S*0.19, cy - S*0.07), (cx + S*0.175, cy - S*0.1)], fill=(250, 250, 255, 255), outline=(180, 190, 210, 255))   # hanky
d.line([(cx + S*0.18, cy - S*0.125), (cx + S*0.21, cy - S*0.095)], fill=(220, 90, 90, 255), width=int(S*0.004))
face(d, cx, cy - S*0.004, k=0.9, eyes="dot", mouth="smile", ink=(52, 32, 20, 255))
# Wisp: a tiny white puff with a curl of a tail, drifting up and away, still smiling and waving
WX, WY = S*0.72, S*0.2
puff = Image.new("L", (S, S), 0); pd = ImageDraw.Draw(puff)
for (dx, dy, r) in [(-0.035, 0.01, 0.035), (0.0, -0.015, 0.045), (0.04, 0.005, 0.035), (0.0, 0.02, 0.04)]:
    pd.ellipse(E(WX + S*dx, WY + S*dy, S*r, S*r*0.9), fill=255)
for k in range(10):   # wispy tail trailing back toward the X
    t = k/9; x = WX - S*0.05 - t*S*0.14; y = WY + S*0.04 + math.sin(t*5)*S*0.02 + t*S*0.06
    pd.ellipse(E(x, y, S*0.016*(1 - t*0.7), S*0.012*(1 - t*0.7)), fill=int(220*(1 - t*0.6)))
puff = puff.filter(ImageFilter.GaussianBlur(S*0.006))
L_.paste(Image.new("RGBA", (S, S), (250, 252, 255, 255)), (0, 0), puff)
d = ImageDraw.Draw(L_)
face(d, WX, WY, k=0.5, eyes="happy", mouth="smile", ink=(70, 80, 110, 255))
d.line([(WX + S*0.06, WY), (WX + S*0.09, WY - S*0.04)], fill=(200, 210, 230, 255), width=int(S*0.006))   # a little wave
for (px, py, r) in [(0.86, 0.14, 0.012), (0.62, 0.1, 0.01)]:
    sparkle(d, S*px, S*py, r)
shadow(img, cx, cy + S*0.19, rx=0.12, col=(40, 50, 30))
finish(img, L_, "beat_beginner", os.path.join(OUT_A, "beat_beginner.png")); print("ok")
