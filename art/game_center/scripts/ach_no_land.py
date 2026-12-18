# Empty-handed (no_land): a welded-scrap X (rust wastes marks) shrugs with empty hands while a tumbleweed rolls by.
from chars import *
random.seed(4)
img = bg("RW", 0.6, 0.62, 0.8, blur=0.004)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.46, S*0.44
RUST, RUST_LO, RUST_HI = (168, 92, 52, 255), (92, 46, 26, 255), (214, 140, 90, 255)
L, Wd = S*0.13, S*0.042
def ends(d, ux, uy, vx, vy):
    for t in (-0.75, -0.25, 0.25, 0.75):   # rivets along each bar
        px, py = cx + ux*L*t, cy + uy*L*t
        d.ellipse(E(px + vx*Wd*0.55, py + vy*Wd*0.55, S*0.006, S*0.006), fill=(70, 60, 56, 255))
        d.ellipse(E(px - vx*Wd*0.55, py - vy*Wd*0.55, S*0.006, S*0.006), fill=(70, 60, 56, 255))
    for t in ():                  # (no patches)
        px, py = cx + ux*L*t, cy + uy*L*t
        d.rectangle(E(px, py, S*0.02, S*0.02), fill=(136, 130, 124, 255))
legs(d, cx, cy + S*0.09, cy + S*0.18, spread=0.025, boot=(60, 50, 46, 255), col=(60, 50, 46, 255))
cross(d, cx, cy, L, Wd, RUST, RUST_LO, RUST_HI, ends=ends)
# weld bead where the bars cross
for k in range(9):
    a = math.radians(k*40); d.ellipse(E(cx + math.cos(a)*S*0.045, cy + math.sin(a)*S*0.045, S*0.007, S*0.007), fill=(190, 170, 150, 255))
# shrug: arms out, empty palms up
for sx in (-1, 1):
    d.line([(cx + sx*S*0.06, cy + S*0.03), (cx + sx*S*0.16, cy + S*0.06)], fill=(60, 50, 46, 255), width=int(S*0.012))
    d.line([(cx + sx*S*0.16, cy + S*0.06), (cx + sx*S*0.2, cy - S*0.0)], fill=(60, 50, 46, 255), width=int(S*0.012))
    d.chord(E(cx + sx*S*0.2, cy - S*0.002, S*0.02, S*0.016), 0, 180, fill=(60, 50, 46, 255))   # open palm
face(d, cx, cy - S*0.005, k=1.0, eyes="dot", mouth="wobbly", brows="worried", ink=(36, 24, 20, 255))
d.ellipse(E(cx + S*0.06, cy - S*0.05, S*0.009, S*0.014), fill=(170, 214, 240, 255))   # sweat drop
# a tumbleweed rolling past
tx, ty = S*0.76, S*0.6
for k in range(26):
    a = random.uniform(0, math.pi*2); b = a + random.uniform(1.5, 3)
    d.arc(E(tx + random.uniform(-S*0.02, S*0.02), ty + random.uniform(-S*0.02, S*0.02), S*0.04, S*0.035), math.degrees(a), math.degrees(b), fill=(150, 110, 60, 255), width=int(S*0.004))
for k in range(3):
    d.line([(tx - S*0.08 - k*S*0.03, ty - S*0.02 + k*S*0.02), (tx - S*0.05 - k*S*0.03, ty - S*0.02 + k*S*0.02)], fill=(240, 220, 190, 160), width=int(S*0.004))
shadow(img, cx, cy + S*0.205, col=(90, 50, 30))
finish(img, L_, "no_land", os.path.join(OUT_A, "no_land.png")); print("ok")
