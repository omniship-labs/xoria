# The seven achievements for walking about in Explore, each one of the island's people out for a walk, a climb or a
# swim, as the player is there. The people are the game's own, drawn into ../people/ by tools/brand/make_medal_people.gd.
# python3 ach_walking.py [id ...]   (all seven with no ids)
import sys
WANTED = sys.argv[1:]   # chars puts its own arguments there
from chars import *
DARK = (60, 46, 36, 255)

def layer():
    L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); return L_, ImageDraw.Draw(L_)

def person(L_, who, cx, foot, tall):   # feet at foot, as tall as so much of the picture, with a soft dark edge round them
    im = Image.open(os.path.join(HERE, "..", "people", who + ".png")).convert("RGBA")
    im = im.crop(im.getbbox()); k = tall*S/im.height
    im = im.resize((int(im.width*k), int(im.height*k)), Image.LANCZOS)
    at = (int(cx - im.width/2), int(foot - im.height))
    edge = Image.new("L", (S, S), 0); edge.paste(im.getchannel("A"), at)
    edge = edge.filter(ImageFilter.GaussianBlur(S*0.005)).point(lambda v: min(255, v*2)*110//255)
    L_.alpha_composite(Image.merge("RGBA", [Image.new("L", (S, S), c) for c in (46, 28, 20)] + [edge]))
    L_.alpha_composite(im, at)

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


def first_steps():   # a child of the village green sets off, footprints behind
    img = bg("VG", 0.5, 0.55, 0.62, blur=0.006); L_, d = layer()
    cx, foot = S*0.53, S*0.66
    for k in range(5):
        x, y = S*(0.43 - k*0.065), S*(0.65 + (0.02 if k % 2 else -0.012))
        d.ellipse(E(x, y, S*0.02, S*0.011), fill=(70, 48, 30, 210 - k*26)); d.ellipse(E(x - S*0.026, y, S*0.009, S*0.008), fill=(70, 48, 30, 210 - k*26))
    person(L_, "first_steps", cx, foot, 0.47)
    for (x, y, r) in [(0.78, 0.24, 0.02), (0.27, 0.26, 0.016), (0.72, 0.16, 0.012)]: sparkle(d, S*x, S*y, r)
    shadow(img, cx, foot, rx=0.12, col=(50, 60, 30)); return img, L_

def wanderer():   # the old painter of the pine wood, off across the nine lands
    img = bg("KEY", 0.5, 0.42, 0.9, blur=0.005); L_, d = layer()
    cx, foot = S*0.5, S*0.665
    person(L_, "wanderer", cx, foot, 0.5)
    for (x, y, r) in [(0.78, 0.2, 0.02), (0.22, 0.2, 0.015), (0.82, 0.38, 0.014)]: sparkle(d, S*x, S*y, r)
    shadow(img, cx, foot, rx=0.13); return img, L_

def top_of_world():   # somebody of the snowy ridge on the very top of it, by the flag
    img = bg("SR", 0.5, 0.2, 0.55, blur=0.012); L_, d = layer()
    sky = Image.new("RGB", (S, S)); sd = ImageDraw.Draw(sky)
    for y in range(0, S, 8):
        t = y/S; sd.rectangle([0, y, S, y + 8], fill=tuple(int(a + (b - a)*t) for a, b in zip((92, 150, 214), (232, 240, 248))))
    img = Image.blend(img, sky, 0.78)
    for (x, y, r) in [(0.16, 0.6, 0.09), (0.25, 0.64, 0.1), (0.8, 0.58, 0.1), (0.9, 0.63, 0.11), (0.7, 0.66, 0.08)]:
        d.ellipse(E(S*x, S*y, S*r, S*r*0.5), fill=(255, 255, 255, 225))
    cx = S*0.48
    rock = [(0.1, 1.0), (0.24, 0.79), (0.31, 0.73), (0.4, 0.575), (0.45, 0.545), (0.53, 0.54), (0.59, 0.585), (0.66, 0.71), (0.76, 0.8), (0.9, 1.0)]
    d.polygon([(S*x, S*y) for x, y in rock], fill=(238, 246, 252, 255))
    d.polygon([(S*x, S*y) for x, y in [(0.53, 0.54), (0.59, 0.585), (0.66, 0.71), (0.76, 0.8), (0.9, 1.0), (0.6, 1.0), (0.57, 0.8), (0.52, 0.68)]], fill=(176, 206, 230, 255))
    for pts in ([(0.33, 0.77), (0.38, 0.7), (0.41, 0.78), (0.36, 0.86)], [(0.62, 0.74), (0.66, 0.79), (0.63, 0.86), (0.6, 0.8)]):
        d.polygon([(S*x, S*y) for x, y in pts], fill=(118, 128, 146, 255))
    petal_flag(d, cx + S*0.2, S*0.6, S*0.42, (226, 74, 60, 255), w=0.13)
    person(L_, "top_of_world", cx, S*0.565, 0.43)
    for (x, y, r) in [(0.24, 0.2, 0.02), (0.36, 0.13, 0.014), (0.82, 0.32, 0.015)]: sparkle(d, S*x, S*y, r, col=(255, 255, 255, 255))
    return img, L_

def old_pine():   # a painter on the tip of the tall Old Pine, over all the other trees
    img = bg("PW_SLANT", 0.48, 0.25, 0.6, blur=0.01); L_, d = layer()
    cx = S*0.5
    for (x, h, w) in [(0.16, 0.34, 0.2), (0.3, 0.26, 0.17), (0.72, 0.28, 0.18), (0.85, 0.36, 0.21)]:
        pine(d, S*x, S*0.96, S*h, S*w, (62, 112, 74, 255), (38, 76, 54, 255))
    for (x, y, r) in [(0.5, 1.03, 0.62)]:
        pine(d, S*x, S*y, S*r, S*0.52, (74, 134, 82, 255), (42, 88, 58, 255), tiers=5)
    person(L_, "old_pine", cx, S*0.515, 0.38)
    for (x, y) in [(0.24, 0.24), (0.3, 0.29), (0.76, 0.22)]:   # birds below and beside
        for sx in (-1, 1): d.arc(E(S*x + sx*S*0.016, S*y, S*0.016, S*0.012), 180, 360, fill=(50, 50, 60, 255), width=int(S*0.005))
    for (x, y, r) in [(0.36, 0.16, 0.016), (0.66, 0.14, 0.02), (0.8, 0.36, 0.013)]: sparkle(d, S*x, S*y, r)
    return img, L_

def every_tree():   # a child up a trunk, with one of every kind of tree in a row over it
    img = bg("BH", 0.45, 0.4, 0.75, blur=0.01); L_, d = layer()
    tx = S*0.62
    d.polygon([(tx - S*0.04, 0), (tx + S*0.04, 0), (tx + S*0.075, S), (tx - S*0.075, S)], fill=(122, 84, 52, 255))
    d.polygon([(tx + S*0.012, 0), (tx + S*0.04, 0), (tx + S*0.075, S), (tx + S*0.03, S)], fill=(88, 58, 36, 255))
    for k in range(24):
        y = S*(0.05 + k*0.036); x = tx + S*random.uniform(-0.04, 0.03)
        d.line([(x, y), (x + S*random.uniform(-0.004, 0.004), y + S*0.03)], fill=(78, 50, 30, 255), width=int(S*0.005))
    person(L_, "every_tree", tx - S*0.115, S*0.685, 0.42)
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

def swim_lands():   # the cove's captain with a swim ring, splashing across the cove
    img = bg("PC", 0.42, 0.62, 0.5, blur=0.008); L_, d = layer()
    sea = Image.new("RGB", (S, S), (54, 170, 184)); img = Image.blend(img, sea, 0.45)
    cx, top = S*0.5, S*0.53
    person(L_, "swim_lands", cx, S*0.72, 0.55)
    # the swim ring round its middle, the far side hidden by them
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

def round_rim():   # somebody of the cliff falls runs along the island's cliff edge, its dotted way all round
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
    cx = S*0.62
    person(L_, "round_rim", cx, S*0.625, 0.42)
    for (x, y, r) in [(0.36, 0.24, 0.02), (0.48, 0.17, 0.014), (0.24, 0.42, 0.013)]: sparkle(d, S*x, S*y, r)
    return img, L_

for i, make in enumerate([first_steps, wanderer, top_of_world, old_pine, every_tree, swim_lands, round_rim]):
    if WANTED and make.__name__ not in WANTED: continue
    random.seed(40 + i)
    img, L_ = make()
    finish(img, L_, make.__name__, os.path.join(OUT_A, make.__name__ + ".png")); print(make.__name__)
