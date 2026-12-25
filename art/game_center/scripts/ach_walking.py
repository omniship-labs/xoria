# The seven achievements for walking about in Explore, each a mark of its land out for a walk, a climb or a swim.
# python3 ach_walking.py [id ...]   (all seven with no ids)
import sys
WANTED = sys.argv[1:]   # chars puts its own arguments there
from chars import *
DARK = (60, 46, 36, 255)

def layer():
    L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); return L_, ImageDraw.Draw(L_)

def stride(d, cx, top, foot, col=DARK, boot=DARK):   # legs in mid-step
    w = int(S*0.013)
    for sx, kx, fx in ((-1, -0.05, -0.1), (1, 0.06, 0.075)):
        ky = (top + foot)/2; up = S*0.012 if sx < 0 else 0
        d.line([(cx + sx*S*0.025, top), (cx + S*kx, ky), (cx + S*fx, foot - up)], fill=col, width=w, joint="curve")
        d.ellipse(E(cx + S*(fx + 0.016), foot - up + S*0.004, S*0.03, S*0.015), fill=boot)

def petal_flag(d, x, y, h, col, w=0.1):
    d.line([(x, y), (x, y - h)], fill=(110, 80, 50, 255), width=int(S*0.009))
    d.polygon([(x, y - h), (x + S*w, y - h + S*0.03), (x, y - h + S*0.062)], fill=col)

def pine(d, x, foot, h, wide, col, lo, tiers=4, snow=None):
    d.rectangle([x - wide*0.09, foot - h*0.16, x + wide*0.09, foot], fill=(104, 70, 42, 255))
    for k in range(tiers):
        top = foot - h + h*0.8*k/tiers; low = top + h*0.36; hw = wide*0.5*(0.42 + 0.58*(k + 1)/tiers)
        d.polygon([(x, top), (x + hw, low), (x - hw, low)], fill=lo)
        d.polygon([(x, top), (x + hw*0.55, low - h*0.015), (x - hw, low)], fill=col)
        if snow: d.polygon([(x, top), (x + hw*0.4, top + h*0.14), (x - hw*0.4, top + h*0.14)], fill=snow)

def round_tree(d, x, foot, h, cols):
    d.line([(x, foot), (x, foot - h*0.5)], fill=(104, 70, 42, 255), width=int(h*0.1))
    for (ox, oy, r, c) in [(-0.18, 0.55, 0.2, cols[1]), (0.18, 0.55, 0.2, cols[1]), (0, 0.72, 0.25, cols[0]), (-0.05, 0.6, 0.18, cols[0])]:
        d.ellipse(E(x + ox*h, foot - oy*h, r*h, r*h), fill=c)

HAY, HAY_LO, HAY_HI = (222, 178, 84, 255), (158, 112, 44, 255), (248, 216, 140, 255)

def first_steps():   # a straw O of the village green sets off, footprints behind it
    img = bg("VG", 0.5, 0.55, 0.62, blur=0.006); L_, d = layer()
    cx, cy = S*0.54, S*0.4
    for k in range(5):
        x, y = S*(0.43 - k*0.065), S*(0.635 + (0.02 if k % 2 else -0.012))
        d.ellipse(E(x, y, S*0.02, S*0.011), fill=(70, 48, 30, 210 - k*26)); d.ellipse(E(x - S*0.026, y, S*0.009, S*0.008), fill=(70, 48, 30, 210 - k*26))
    stride(d, cx, cy + S*0.11, cy + S*0.225)
    arm(d, cx - S*0.11, cy + S*0.02, cx - S*0.19, cy + S*0.09); arm(d, cx + S*0.11, cy + S*0.01, cx + S*0.21, cy - S*0.07)
    ring(d, cx, cy, S*0.135, S*0.06, HAY, HAY_LO, HAY_HI, seams=9, seam_w=0.006)
    for k in range(70):
        a = random.uniform(0, math.tau); r = random.uniform(S*0.07, S*0.128)
        x, y = cx + math.cos(a)*r, cy + math.sin(a)*r
        d.line([(x, y), (x - math.sin(a)*S*0.018, y + math.cos(a)*S*0.018)], fill=random.choice([HAY_LO, HAY_HI]), width=int(S*0.003))
    face(d, cx + S*0.01, cy + S*0.088, k=1.0, eyes="happy", mouth="grin", ink=(56, 36, 16, 255))
    for (x, y, r) in [(0.78, 0.24, 0.02), (0.3, 0.26, 0.016), (0.7, 0.18, 0.012)]: sparkle(d, S*x, S*y, r)
    shadow(img, cx, cy + S*0.238, rx=0.13, col=(50, 60, 30)); return img, L_

def wanderer():   # a log X with a bundle on a stick, off across the nine lands
    img = bg("KEY", 0.5, 0.42, 0.9, blur=0.005); L_, d = layer()
    cx, cy = S*0.49, S*0.42
    stride(d, cx, cy + S*0.1, cy + S*0.215)
    d.line([(cx - S*0.24, cy - S*0.2), (cx + S*0.13, cy + S*0.03)], fill=(120, 84, 50, 255), width=int(S*0.012))   # the stick
    d.ellipse(E(cx - S*0.25, cy - S*0.14, S*0.066, S*0.062), fill=(196, 62, 52, 255))
    d.polygon([(cx - S*0.25, cy - S*0.205), (cx - S*0.295, cy - S*0.24), (cx - S*0.225, cy - S*0.225), (cx - S*0.195, cy - S*0.25)], fill=(196, 62, 52, 255))
    for (ox, oy) in [(-0.28, -0.15), (-0.235, -0.115), (-0.22, -0.165), (-0.265, -0.105)]:
        d.ellipse(E(cx + S*ox, cy + S*oy, S*0.009, S*0.009), fill=(255, 236, 214, 255))
    log_x(d, cx, cy, L=S*0.125, Wd=S*0.043)
    arm(d, cx + S*0.08, cy + S*0.02, cx + S*0.13, cy + S*0.03); arm(d, cx + S*0.09, cy - S*0.02, cx + S*0.2, cy - S*0.1)
    face(d, cx, cy - S*0.004, k=1.0, eyes="happy", mouth="grin", ink=(48, 28, 14, 255))
    for (x, y, r) in [(0.74, 0.2, 0.02), (0.62, 0.17, 0.013), (0.8, 0.36, 0.014)]: sparkle(d, S*x, S*y, r)
    shadow(img, cx, cy + S*0.228, rx=0.13); return img, L_

def top_of_world():   # an ice O on the very top of the snowy ridge, with its flag
    img = bg("SR", 0.5, 0.2, 0.55, blur=0.012); L_, d = layer()
    sky = Image.new("RGB", (S, S)); sd = ImageDraw.Draw(sky)
    for y in range(0, S, 8):
        t = y/S; sd.rectangle([0, y, S, y + 8], fill=tuple(int(a + (b - a)*t) for a, b in zip((92, 150, 214), (232, 240, 248))))
    img = Image.blend(img, sky, 0.78)
    for (x, y, r) in [(0.16, 0.6, 0.09), (0.25, 0.64, 0.1), (0.8, 0.58, 0.1), (0.9, 0.63, 0.11), (0.7, 0.66, 0.08)]:
        d.ellipse(E(S*x, S*y, S*r, S*r*0.5), fill=(255, 255, 255, 225))
    cx, cy = S*0.48, S*0.32
    rock = [(0.1, 1.0), (0.24, 0.79), (0.31, 0.73), (0.4, 0.575), (0.45, 0.545), (0.53, 0.54), (0.59, 0.585), (0.66, 0.71), (0.76, 0.8), (0.9, 1.0)]
    d.polygon([(S*x, S*y) for x, y in rock], fill=(238, 246, 252, 255))
    d.polygon([(S*x, S*y) for x, y in [(0.53, 0.54), (0.59, 0.585), (0.66, 0.71), (0.76, 0.8), (0.9, 1.0), (0.6, 1.0), (0.57, 0.8), (0.52, 0.68)]], fill=(176, 206, 230, 255))
    for pts in ([(0.33, 0.77), (0.38, 0.7), (0.41, 0.78), (0.36, 0.86)], [(0.62, 0.74), (0.66, 0.79), (0.63, 0.86), (0.6, 0.8)]):
        d.polygon([(S*x, S*y) for x, y in pts], fill=(118, 128, 146, 255))
    petal_flag(d, cx + S*0.2, S*0.6, S*0.42, (226, 74, 60, 255), w=0.13)
    legs(d, cx, cy + S*0.11, cy + S*0.215, spread=0.03, boot=(150, 60, 50, 255), col=DARK)
    arm(d, cx - S*0.11, cy, cx - S*0.2, cy - S*0.11, hand=(200, 60, 50, 255)); arm(d, cx + S*0.11, cy + S*0.01, cx + S*0.2, cy - S*0.01, hand=(200, 60, 50, 255))
    ice_o(d, cx, cy, R1=S*0.13, R0=S*0.056)
    face(d, cx, cy + S*0.086, k=1.0, eyes="happy", mouth="grin", ink=(34, 44, 66, 255))
    for (x, y, r) in [(0.24, 0.2, 0.02), (0.36, 0.13, 0.014), (0.82, 0.32, 0.015)]: sparkle(d, S*x, S*y, r, col=(255, 255, 255, 255))
    return img, L_

def old_pine():   # a log X on the tip of the tall Old Pine, over all the other trees
    img = bg("PW_SLANT", 0.48, 0.25, 0.6, blur=0.01); L_, d = layer()
    cx, cy = S*0.5, S*0.34
    for (x, h, w) in [(0.16, 0.34, 0.2), (0.3, 0.26, 0.17), (0.72, 0.28, 0.18), (0.85, 0.36, 0.21)]:
        pine(d, S*x, S*0.96, S*h, S*w, (62, 112, 74, 255), (38, 76, 54, 255))
    for (x, y, r) in [(0.5, 1.03, 0.62)]:
        pine(d, S*x, S*y, S*r, S*0.52, (74, 134, 82, 255), (42, 88, 58, 255), tiers=5)
    legs(d, cx, cy + S*0.09, cy + S*0.17, spread=0.022, boot=DARK, col=DARK)
    arm(d, cx + S*0.08, cy - S*0.01, cx + S*0.15, cy - S*0.085); arm(d, cx - S*0.08, cy + S*0.01, cx - S*0.19, cy - S*0.02)
    log_x(d, cx, cy, L=S*0.115, Wd=S*0.041)
    d.line([(cx + S*0.15, cy - S*0.085), (cx + S*0.05, cy - S*0.03)], fill=DARK, width=int(S*0.012))   # a hand over its eyes
    face(d, cx, cy + S*0.004, k=0.95, eyes="dot", mouth="grin", ink=(48, 28, 14, 255))
    for (x, y) in [(0.24, 0.24), (0.3, 0.29), (0.76, 0.22)]:   # birds below and beside
        for sx in (-1, 1): d.arc(E(S*x + sx*S*0.016, S*y, S*0.016, S*0.012), 180, 360, fill=(50, 50, 60, 255), width=int(S*0.005))
    for (x, y, r) in [(0.36, 0.16, 0.016), (0.66, 0.14, 0.02), (0.8, 0.36, 0.013)]: sparkle(d, S*x, S*y, r)
    return img, L_

def every_tree():   # a log O up a trunk, with one of every kind of tree in a row over it
    img = bg("BH", 0.45, 0.4, 0.75, blur=0.01); L_, d = layer()
    cx, cy = S*0.46, S*0.5
    tx = S*0.62
    d.polygon([(tx - S*0.04, 0), (tx + S*0.04, 0), (tx + S*0.075, S), (tx - S*0.075, S)], fill=(122, 84, 52, 255))
    d.polygon([(tx + S*0.012, 0), (tx + S*0.04, 0), (tx + S*0.075, S), (tx + S*0.03, S)], fill=(88, 58, 36, 255))
    for k in range(24):
        y = S*(0.05 + k*0.036); x = tx + S*random.uniform(-0.04, 0.03)
        d.line([(x, y), (x + S*random.uniform(-0.004, 0.004), y + S*0.03)], fill=(78, 50, 30, 255), width=int(S*0.005))
    for y0 in (0.03, -0.05): arm(d, cx + S*0.06, cy + S*y0, tx - S*0.012, cy + S*(y0 - 0.075), lw=0.014)
    for y0 in (0.09, 0.13): d.line([(cx + S*0.02, cy + S*0.08), (cx + S*0.07, cy + S*(y0 + 0.03)), (tx - S*0.03, cy + S*(y0 + 0.01))], fill=DARK, width=int(S*0.013), joint="curve")
    arm(d, cx - S*0.1, cy, cx - S*0.19, cy - S*0.09)
    ring(d, cx, cy, S*0.12, S*0.05, (168, 112, 62, 255), (104, 66, 34, 255), (214, 160, 100, 255), seams=8, seam_w=0.007)
    face(d, cx, cy + S*0.08, k=0.95, eyes="happy", mouth="grin", ink=(48, 28, 14, 255))
    P1, G1, R1 = [(250, 186, 206, 255), (232, 146, 176, 255)], [(120, 176, 84, 255), (82, 132, 62, 255)], [(226, 104, 54, 255), (180, 70, 40, 255)]
    W1, K1 = [(250, 240, 232, 255), (226, 208, 204, 255)], [(58, 148, 96, 255), (36, 104, 70, 255)]
    kinds = ["pine", "snow", W1, P1, R1, K1, G1]
    for i, k in enumerate(kinds):
        a = math.radians(208 + i*20.7); x, y = S*0.5 + math.cos(a)*S*0.33, S*0.49 + math.sin(a)*S*0.33
        d.ellipse(E(x + S*0.004, y + S*0.005, S*0.05, S*0.05), fill=(50, 40, 30, 120))
        d.ellipse(E(x, y, S*0.05, S*0.05), fill=(255, 246, 226, 255), outline=(214, 168, 84, 255), width=int(S*0.006))
        if k == "pine": pine(d, x, y + S*0.034, S*0.072, S*0.056, (70, 130, 80, 255), (42, 88, 58, 255), tiers=3)
        elif k == "snow": pine(d, x, y + S*0.034, S*0.072, S*0.056, (120, 160, 170, 255), (80, 116, 136, 255), tiers=3, snow=(255, 255, 255, 255))
        else: round_tree(d, x, y + S*0.034, S*0.072, k)
    return img, L_

def swim_lands():   # a plank X with a swim ring, splashing across the cove
    img = bg("PC", 0.42, 0.62, 0.5, blur=0.008); L_, d = layer()
    sea = Image.new("RGB", (S, S), (54, 170, 184)); img = Image.blend(img, sea, 0.45)
    cx, cy = S*0.5, S*0.42; top = cy + S*0.075
    PL, PL_LO, PL_HI = (166, 108, 62, 255), (104, 62, 34, 255), (208, 150, 96, 255)
    def ends(d, ux, uy, vx, vy):
        for t in (-0.7, 0.7): d.ellipse(E(cx + ux*S*0.13*t, cy + uy*S*0.13*t, S*0.007, S*0.007), fill=(70, 60, 56, 255))
    arm(d, cx + S*0.07, cy, cx + S*0.21, cy - S*0.13, lw=0.014); arm(d, cx - S*0.07, cy + S*0.02, cx - S*0.22, cy + S*0.0, lw=0.014)
    cross(d, cx, cy, S*0.13, S*0.044, PL, PL_LO, PL_HI, ends=ends)
    face(d, cx, cy - S*0.006, k=1.0, eyes="happy", mouth="grin", ink=(48, 28, 14, 255))
    # the swim ring round its middle, the far side hidden by the mark
    for k in range(14):
        a0 = k*360/14
        if not (0 <= a0 < 180): continue
        d.arc(E(cx, top, S*0.17, S*0.055), a0, a0 + 360/14 + 0.6, fill=(236, 70, 60, 255) if k % 2 else (255, 250, 240, 255), width=int(S*0.045))
    # the water comes up to it
    w0 = S*0.545
    pts = [(0, S)] + [(x, w0 + math.sin(x/S*34)*S*0.007) for x in range(0, S + 1, 32)] + [(S, S)]
    sea_l = Image.new("RGBA", (S, S), (0, 0, 0, 0)); ImageDraw.Draw(sea_l).polygon(pts, fill=(44, 158, 178, 236)); L_.alpha_composite(sea_l); d = ImageDraw.Draw(L_)
    for k in range(6):
        y = w0 + S*(0.004 + k*0.052)
        d.line([(x, y + math.sin(x/S*34 + k*1.7)*S*0.007) for x in range(0, S + 1, 32)], fill=(190, 238, 240, 235 - k*32), width=int(S*0.006))
    for (rx, al) in [(0.2, 230), (0.26, 150)]: d.arc(E(cx, w0 + S*0.004, S*rx, S*rx*0.2), 0, 360, fill=(240, 252, 252, al), width=int(S*0.007))
    for (x, y, r) in [(0.72, 0.5, 0.012), (0.76, 0.45, 0.009), (0.69, 0.46, 0.007), (0.27, 0.5, 0.012), (0.23, 0.45, 0.008), (0.31, 0.46, 0.007)]:
        d.ellipse(E(S*x, S*y, S*r, S*r*1.25), fill=(232, 250, 252, 255))
    for (x, y, r) in [(0.3, 0.24, 0.018), (0.8, 0.22, 0.014)]: sparkle(d, S*x, S*y, r)
    return img, L_

def round_rim():   # a stone O along the island's cliff edge, its dotted way all round
    img = bg("CF", 0.5, 0.2, 0.7, blur=0.02); L_, d = layer()
    sky = Image.new("RGB", (S, S)); sd = ImageDraw.Draw(sky)
    for y in range(0, S, 8):
        t = y/S; sd.rectangle([0, y, S, y + 8], fill=tuple(int(a + (b - a)*t) for a, b in zip((250, 206, 150), (150, 196, 224))))
    img = Image.blend(img, sky, 0.75)
    for (x, y, r) in [(0.12, 0.86, 0.13), (0.88, 0.84, 0.13), (0.3, 0.95, 0.14), (0.72, 0.95, 0.14), (0.1, 0.3, 0.07), (0.18, 0.32, 0.06), (0.9, 0.36, 0.07)]:
        d.ellipse(E(S*x, S*y, S*r, S*r*0.45), fill=(255, 255, 255, 220))
    ix, iy, rx, ry = S*0.5, S*0.575, S*0.37, S*0.12
    under = [(ix + math.cos(a)*rx, iy + math.sin(a)*ry) for a in [k*math.pi/24 for k in range(25)]]
    d.polygon(under + [(S*0.2, S*0.67), (S*0.3, S*0.76), (S*0.42, S*0.86), (S*0.5, S*0.93), (S*0.6, S*0.85), (S*0.7, S*0.76), (S*0.81, S*0.67)], fill=(134, 104, 84, 255))
    for k in range(18):
        x = S*(0.18 + k*0.038); t = 1 - abs(x/S - 0.5)/0.4
        d.line([(x, iy + ry*0.7), (x + (S*0.5 - x)*0.25, iy + ry*0.8 + S*0.17*t)], fill=(100, 76, 62, 255), width=int(S*0.006))
    d.ellipse(E(ix, iy, rx, ry), fill=(112, 160, 78, 255)); d.ellipse(E(ix, iy - S*0.006, rx*0.98, ry*0.95), fill=(140, 188, 92, 255))
    for (x, h) in [(0.4, 0.07), (0.45, 0.09), (0.6, 0.075)]: pine(d, S*x, iy - S*0.02, S*h, S*h*0.7, (70, 130, 80, 255), (42, 88, 58, 255), tiers=3)
    for k in range(34):
        a = k*math.tau/34; d.ellipse(E(ix + math.cos(a)*rx*0.87, iy + math.sin(a)*ry*0.82, S*0.009, S*0.005), fill=(255, 246, 214, 255))
    cx, cy = S*0.68, S*0.385
    STN, STN_LO, STN_HI = (150, 146, 160, 255), (92, 88, 106, 255), (200, 196, 210, 255)
    stride(d, cx, cy + S*0.095, cy + S*0.215)
    arm(d, cx - S*0.1, cy, cx - S*0.2, cy - S*0.06); arm(d, cx + S*0.1, cy, cx + S*0.18, cy - S*0.09)
    ring(d, cx, cy, S*0.118, S*0.05, STN, STN_LO, STN_HI, seams=8, seam_w=0.007)
    face(d, cx, cy + S*0.078, k=0.92, eyes="happy", mouth="grin", ink=(40, 36, 48, 255))
    for (x, y, r) in [(0.36, 0.24, 0.02), (0.48, 0.17, 0.014), (0.24, 0.42, 0.013)]: sparkle(d, S*x, S*y, r)
    return img, L_

for i, make in enumerate([first_steps, wanderer, top_of_world, old_pine, every_tree, swim_lands, round_rim]):
    if WANTED and make.__name__ not in WANTED: continue
    random.seed(40 + i)
    img, L_ = make()
    finish(img, L_, make.__name__, os.path.join(OUT_A, make.__name__ + ".png")); print(make.__name__)
