# Nobody's land (full_tie): a vine-wrapped log X and a mossy stone O (jungle falls marks) shake hands, both laughing.
from chars import *
random.seed(9)
img = bg("JF", 0.5, 0.62, 0.62, blur=0.005)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
LOG, LOG_LO, LOG_HI = (150, 100, 58, 255), (92, 60, 32, 255), (196, 146, 96, 255)
STN, STN_LO, STN_HI = (130, 134, 124, 255), (76, 80, 72, 255), (176, 180, 168, 255)
VINE = (70, 130, 60, 255)
xc, oc, cy = S*0.3, S*0.7, S*0.43
# the handshake in the middle (drawn first, under both)
arm(d, xc + S*0.07, cy + S*0.03, S*0.5, cy + S*0.05, col=(60, 44, 30, 255))
arm(d, oc - S*0.09, cy + S*0.03, S*0.5, cy + S*0.05, col=(60, 50, 50, 255))
arm(d, xc - S*0.07, cy + S*0.0, xc - S*0.12, cy - S*0.08, col=(60, 44, 30, 255))
arm(d, oc + S*0.09, cy + S*0.0, oc + S*0.13, cy - S*0.08, col=(60, 50, 50, 255))
legs(d, xc, cy + S*0.08, cy + S*0.17, spread=0.022, col=(60, 44, 30, 255), boot=(60, 44, 30, 255))
legs(d, oc, cy + S*0.09, cy + S*0.17, spread=0.022, col=(60, 50, 50, 255), boot=(60, 50, 50, 255))
# X of vine-wrapped logs
L, Wd = S*0.11, S*0.036
def vines(d, ux, uy, vx, vy):
    for t in (-0.7, -0.35, 0.4, 0.75):
        px, py = xc + ux*L*t, cy + uy*L*t
        d.line([(px + vx*Wd, py + vy*Wd), (px - vx*Wd + ux*S*0.012, py - vy*Wd + uy*S*0.012)], fill=VINE, width=int(S*0.008))
    px, py = xc + ux*L*0.55, cy + uy*L*0.55
    d.ellipse(E(px + vx*Wd*1.1, py + vy*Wd*1.1, S*0.012, S*0.007), fill=(110, 170, 80, 255))   # a leaf
# reuse cross() centred on xc
def cross_at(cx_, cy_):
    for ang in (-45, 45):
        a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
        pts = [(cx_ + ux*L + vx*Wd, cy_ + uy*L + vy*Wd), (cx_ + ux*L - vx*Wd, cy_ + uy*L - vy*Wd),
               (cx_ - ux*L - vx*Wd, cy_ - uy*L - vy*Wd), (cx_ - ux*L + vx*Wd, cy_ - uy*L + vy*Wd)]
        d.polygon([(p[0]+S*0.007, p[1]+S*0.009) for p in pts], fill=LOG_LO); d.polygon(pts, fill=LOG)
        d.line([pts[0], pts[3]], fill=LOG_HI, width=int(S*0.006))
        for e in (1, -1):
            ex, ey = cx_ + e*ux*L, cy_ + e*uy*L
            d.ellipse(E(ex, ey, Wd, Wd), fill=(214, 172, 116, 255))
            for rr in (0.65, 0.3): d.ellipse(E(ex, ey, Wd*rr, Wd*rr), outline=LOG_LO, width=int(S*0.003))
        vines(d, ux, uy, vx, vy)
cross_at(xc, cy)
face(d, xc, cy - S*0.004, k=0.85, eyes="happy", mouth="grin", ink=(46, 30, 20, 255))
# O of mossy stones
ring(d, oc, cy, S*0.1, S*0.043, STN, STN_LO, STN_HI, seams=8, seam_w=0.007)
for k in range(30):   # moss patches on top
    a = math.radians(random.uniform(190, 350)); r = random.uniform(S*0.05, S*0.098)
    d.ellipse(E(oc + math.cos(a)*r, cy + math.sin(a)*r, S*random.uniform(0.006, 0.014), S*random.uniform(0.005, 0.01)), fill=random.choice([(96, 150, 70, 255), (120, 170, 84, 255), (80, 128, 60, 255)]))
face(d, oc, cy + S*0.072, k=0.8, eyes="happy", mouth="grin", ink=(40, 40, 36, 255))
for (px, py, r) in [(0.5, 0.33, 0.022), (0.42, 0.27, 0.014), (0.58, 0.27, 0.014)]:
    sparkle(d, S*px, S*py, r)
shadow(img, xc, cy + S*0.19, rx=0.1, col=(30, 50, 30)); shadow(img, oc, cy + S*0.19, rx=0.1, col=(30, 50, 30))
finish(img, L_, "full_tie", os.path.join(OUT_A, "full_tie.png")); print("ok")
