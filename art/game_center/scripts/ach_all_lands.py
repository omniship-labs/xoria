# The whole world (all_lands): a hay-and-reed O (village green marks) stands on the middle land and hugs all nine.
from chars import *
random.seed(3)
img = bg("KEY", 0.5, 0.56, 0.95, blur=0.004)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.5, S*0.4
HAY, HAY_LO, HAY_HI = (222, 182, 96, 255), (150, 112, 46, 255), (248, 222, 150, 255)
R1, R0 = S*0.12, S*0.052
# arms stretched wide over the world, hands open
arm(d, cx - R1*0.85, cy + S*0.02, cx - S*0.3, cy - S*0.06, col=(120, 86, 40, 255), hand=(120, 86, 40, 255))
arm(d, cx + R1*0.85, cy + S*0.02, cx + S*0.3, cy - S*0.06, col=(120, 86, 40, 255), hand=(120, 86, 40, 255))
legs(d, cx, cy + R1*0.9, cy + S*0.19, spread=0.03, boot=(110, 70, 40, 255), col=(120, 86, 40, 255))
ring(d, cx, cy, R1, R0, HAY, HAY_LO, HAY_HI, seams=0)
# straw strands round the ring, and reed bands tying the bundle
for k in range(140):
    a = random.uniform(0, 2*math.pi); r = random.uniform(R0 + S*0.008, R1 - S*0.008); da = random.uniform(0.12, 0.25)
    d.line([(cx + math.cos(a)*r, cy + math.sin(a)*r), (cx + math.cos(a + da)*r, cy + math.sin(a + da)*r)],
           fill=random.choice([HAY_LO, HAY_HI, (200, 160, 76, 255)]), width=int(S*0.003))
for k in range(5):
    a = math.radians(-160 + k*45)
    if 50 < math.degrees(a) % 360 < 130: continue
    p0 = (cx + math.cos(a)*(R0 - S*0.003), cy + math.sin(a)*(R0 - S*0.003)); p1 = (cx + math.cos(a)*(R1 + S*0.003), cy + math.sin(a)*(R1 + S*0.003))
    d.line([p0, p1], fill=(96, 120, 60, 255), width=int(S*0.014))
    d.line([p0, p1], fill=(130, 156, 82, 255), width=int(S*0.006))
face(d, cx, cy + (R0 + R1)/2, k=0.95, eyes="happy", mouth="grin", ink=(70, 44, 20, 255))
for (sx_, sy_, r) in [(-0.33, -0.14, 0.02), (0.33, -0.16, 0.018), (-0.22, -0.24, 0.014), (0.24, -0.25, 0.016), (0.0, -0.21, 0.02)]:
    sparkle(d, cx + S*sx_, cy + S*sy_, r)
shadow(img, cx, cy + S*0.205, col=(60, 50, 30))
finish(img, L_, "all_lands", os.path.join(OUT_A, "all_lands.png")); print("ok")
