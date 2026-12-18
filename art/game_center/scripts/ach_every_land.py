# All nine lands (every_land): an ice-block X (snowy ridge marks) back from its travels with a backpack, under an arc of nine land stamps.
from chars import *
random.seed(22)
img = bg("SR", 0.55, 0.55, 0.7, blur=0.006)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.5, S*0.47
L, Wd = S*0.115, S*0.04
# backpack behind the X
d.rounded_rectangle(E(cx + S*0.02, cy - S*0.01, S*0.08, S*0.09), radius=int(S*0.03), fill=(170, 84, 60, 255))
d.rounded_rectangle(E(cx + S*0.02, cy + S*0.03, S*0.06, S*0.035), radius=int(S*0.015), fill=(140, 66, 48, 255))
d.ellipse(E(cx + S*0.06, cy - S*0.07, S*0.04, S*0.025), fill=(80, 140, 90, 255))   # rolled blanket
legs(d, cx, cy + S*0.08, cy + S*0.17, spread=0.025, boot=(120, 70, 50, 255))
ICE, ICE_LO, ICE_HI = (182, 218, 240, 255), (92, 144, 186, 255), (244, 252, 255, 255)
def ends(d, ux, uy, vx, vy):
    for t in (-0.6, -0.2, 0.25, 0.65):   # block seams
        px, py = cx + ux*L*t, cy + uy*L*t
        d.line([(px + vx*Wd, py + vy*Wd), (px - vx*Wd, py - vy*Wd)], fill=ICE_LO, width=int(S*0.006))
cross(d, cx, cy, L, Wd, ICE, ICE_LO, ICE_HI, ends=ends)
d.line([(cx - S*0.02, cy - S*0.06), (cx + S*0.05, cy + S*0.02)], fill=(110, 56, 40, 255), width=int(S*0.01))   # backpack strap
arm(d, cx - S*0.07, cy + S*0.01, cx - S*0.15, cy - S*0.07, col=(60, 50, 60, 255))
face(d, cx, cy - S*0.004, k=0.9, eyes="happy", mouth="grin", ink=(34, 44, 66, 255))
# nine stamps in an arc above, one per land, each with a little tick
COLS = [(60, 110, 70), (226, 236, 244), (110, 150, 200), (196, 110, 70), (150, 190, 90), (70, 190, 200), (240, 170, 196), (40, 140, 90), (150, 110, 190)]
for i, c in enumerate(COLS):
    a = math.radians(200 + i*17.5); r = S*0.27
    px, py = cx + math.cos(a)*r, cy + S*0.03 + math.sin(a)*r
    d.ellipse(E(px + S*0.004, py + S*0.005, S*0.03, S*0.03), fill=(60, 50, 40, 140))
    d.ellipse(E(px, py, S*0.03, S*0.03), fill=c + (255,), outline=(255, 250, 236, 255), width=int(S*0.005))
    d.line([(px - S*0.013, py), (px - S*0.003, py + S*0.011), (px + S*0.015, py - S*0.012)], fill=(255, 255, 255, 255) if i != 1 else (90, 110, 140, 255), width=int(S*0.006))
shadow(img, cx, cy + S*0.19, rx=0.12, col=(110, 130, 160))
finish(img, L_, "every_land", os.path.join(OUT_A, "every_land.png")); print("ok")
