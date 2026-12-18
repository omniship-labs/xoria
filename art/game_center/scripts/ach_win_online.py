# Far and away (win_online): a slate O (cliff falls marks) cheers into a tin-can phone; the string runs off to a tiny log X far away on another cliff.
from chars import *
random.seed(21)
img = bg("CF", 0.5, 0.45, 0.7, blur=0.005)
L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
cx, cy = S*0.36, S*0.46
# far-away friend: a tiny log X waving on a distant ledge, top right
fx_, fy_ = S*0.78, S*0.24; s = S*0.035
for ang in (-45, 45):
    a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux; l, w = s, s*0.32
    pts = [(fx_ + ux*l + vx*w, fy_ + uy*l + vy*w), (fx_ + ux*l - vx*w, fy_ + uy*l - vy*w), (fx_ - ux*l - vx*w, fy_ - uy*l - vy*w), (fx_ - ux*l + vx*w, fy_ - uy*l + vy*w)]
    d.polygon([(a_ + S*0.003, b_ + S*0.004) for a_, b_ in pts], fill=(112, 70, 34, 255)); d.polygon(pts, fill=(176, 116, 62, 255))
face(d, fx_, fy_, k=0.38, eyes="dot", mouth="smile")
d.line([(fx_ - s*0.3, fy_ + s*0.8), (fx_ - s*0.45, fy_ + s*1.35)], fill=INK, width=int(S*0.005))
d.line([(fx_ + s*0.3, fy_ + s*0.8), (fx_ + s*0.45, fy_ + s*1.35)], fill=INK, width=int(S*0.005))
d.line([(fx_ + s*0.8, fy_), (fx_ + s*1.3, fy_ - s*0.7)], fill=INK, width=int(S*0.005))
d.line([(fx_ - s*0.8, fy_ + s*0.1), (fx_ - s*1.2, fy_ + s*0.2)], fill=INK, width=int(S*0.005))
d.rectangle(E(fx_ - s*1.35, fy_ + s*0.2, s*0.22, s*0.3), fill=(190, 190, 200, 255))   # its little can
# the string between the two cans, sagging a little, with sparkles travelling along it
can = (cx + S*0.13, cy - S*0.08)
far = (fx_ - s*1.35, fy_ + s*0.2)
pts = []
for i in range(41):
    t = i/40; x = can[0] + (far[0] - can[0])*t; y = can[1] + (far[1] - can[1])*t + math.sin(math.pi*t)*S*0.05
    pts.append((x, y))
d.line(pts, fill=(240, 236, 220, 255), width=int(S*0.004))
for t in (0.3, 0.55, 0.8):
    sparkle(d, *pts[int(t*40)], 0.012)
# the O: a ring of stacked slate
R1, R0 = S*0.11, S*0.047
arm(d, cx - R1*0.85, cy - S*0.02, cx - S*0.19, cy - S*0.13)                      # fist up
legs(d, cx, cy + R1*0.9, cy + S*0.18, spread=0.025)
ring(d, cx, cy, R1, R0, (108, 120, 138, 255), (52, 60, 74, 255), (168, 180, 196, 255), seams=0)
for rr in (R0 + S*0.02, R0 + S*0.04):   # slate layers
    d.ellipse(E(cx, cy, rr, rr), outline=(78, 88, 104, 255), width=int(S*0.004))
for k in range(8):
    a = math.radians(k*45 + 10)
    if 55 < math.degrees(a) % 360 < 125: continue
    d.line([(cx + math.cos(a)*R0, cy + math.sin(a)*R0), (cx + math.cos(a)*R1, cy + math.sin(a)*R1)], fill=(52, 60, 74, 255), width=int(S*0.006))
face(d, cx, cy + (R0 + R1)/2, k=0.9, eyes="happy", mouth="grin", ink=(28, 26, 36, 255))
# its tin can held up to its "ear"
arm(d, cx + R1*0.85, cy - S*0.01, can[0] - S*0.012, can[1] + S*0.02)
d.rectangle(E(can[0], can[1], S*0.022, S*0.03), fill=(196, 196, 206, 255))
d.ellipse(E(can[0], can[1] - S*0.03, S*0.022, S*0.007), fill=(230, 230, 236, 255))
shadow(img, cx, cy + S*0.2, rx=0.12, col=(40, 50, 40))
finish(img, L_, "win_online", os.path.join(OUT_A, "win_online.png")); print("ok")
