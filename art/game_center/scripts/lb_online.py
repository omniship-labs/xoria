# The three online boards: a log X and an ice O, friends who play online, over the key art world.
from chars import *
import copy
def scene(prop, out, kind):
    random.seed(31)
    img = bg("KEY", 0.5, 0.5, 0.95, blur=0.006)
    L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
    xc, oc, cy = S*0.3, S*0.7, S*0.42
    prop(d, xc, oc, cy)
    legs(d, xc, cy + S*0.07, cy + S*0.15, spread=0.022)
    legs(d, oc, cy + S*0.085, cy + S*0.15, spread=0.022)
    log_x(d, xc, cy); ice_o(d, oc, cy)
    face(d, xc, cy - S*0.004, k=0.8, eyes="happy", mouth="grin", ink=(52, 32, 20, 255))
    face(d, oc, cy + S*0.067, k=0.75, eyes="happy", mouth="grin", ink=(34, 44, 66, 255))
    shadow(img, xc, cy + S*0.17, rx=0.09); shadow(img, oc, cy + S*0.17, rx=0.09)
    lb_finish(img, L_, kind, out)

def wins(d, xc, oc, cy):   # both cheer, a shower of gold stars between them
    for (x0, x1) in ((xc, xc - S*0.12), (oc, oc + S*0.12)):
        d.line([(x0 + (S*0.06 if x1 < x0 else -S*0.06)*-1, cy - S*0.01), (x1, cy - S*0.12)], fill=INK, width=int(S*0.011))
        d.ellipse(E(x1, cy - S*0.12, S*0.013, S*0.013), fill=INK)
    for k in range(14):
        px = S*random.uniform(0.38, 0.62); py = S*random.uniform(0.12, 0.5); r = random.uniform(0.012, 0.026)
        sparkle(d, px, py, r, col=(255, 214, 90, 255))
    for (px, py) in ((0.5, 0.3), (0.44, 0.2), (0.56, 0.42)):
        star(d, S*px, S*py, S*0.04)

def star(d, px, py, r):
    pts = []
    for k in range(10):
        a = math.radians(-90 + k*36); rr = r if k % 2 == 0 else r*0.45
        pts.append((px + math.cos(a)*rr, py + math.sin(a)*rr))
    d.polygon([(a + S*0.004, b + S*0.005) for a, b in pts], fill=(170, 120, 30, 255))
    d.polygon(pts, fill=(255, 206, 70, 255), outline=(255, 240, 170, 255))

def rate(d, xc, oc, cy):   # a big round meter between them, three quarters full, both pointing at it
    mx, my, r = S*0.5, S*0.2, S*0.11
    d.ellipse(E(mx + S*0.006, my + S*0.008, r, r), fill=(90, 70, 50, 200))
    d.ellipse(E(mx, my, r, r), fill=(250, 244, 226, 255))
    d.pieslice(E(mx, my, r*0.92, r*0.92), -90, 180, fill=(80, 170, 110, 255))
    d.ellipse(E(mx, my, r*0.45, r*0.45), fill=(250, 244, 226, 255))
    d.ellipse(E(mx, my, r, r), outline=(150, 110, 60, 255), width=int(S*0.008))
    d.line([(xc + S*0.06, cy - S*0.01), (mx - r*0.9, my + r*0.6)], fill=INK, width=int(S*0.011))
    d.ellipse(E(mx - r*0.9, my + r*0.6, S*0.013, S*0.013), fill=INK)
    d.line([(oc - S*0.08, cy - S*0.0), (mx + r*0.9, my + r*0.6)], fill=INK, width=int(S*0.011))
    d.ellipse(E(mx + r*0.9, my + r*0.6, S*0.013, S*0.013), fill=INK)
    sparkle(d, mx + r*1.1, my - r*0.9, 0.018)

def week(d, xc, oc, cy):   # a seven-day calendar strip held up between them, a tick on most days
    x0, y0, w, h = S*0.29, S*0.13, S*0.42, S*0.13
    d.rectangle([x0 + S*0.006, y0 + S*0.008, x0 + w + S*0.006, y0 + h + S*0.008], fill=(90, 70, 50, 200))
    d.rectangle([x0, y0, x0 + w, y0 + h], fill=(252, 248, 236, 255), outline=(150, 110, 60, 255), width=int(S*0.006))
    d.rectangle([x0, y0, x0 + w, y0 + S*0.035], fill=(210, 80, 70, 255))
    for i in range(7):
        cx_ = x0 + w*(i + 0.5)/7; cy_ = y0 + S*0.085
        if i: d.line([(x0 + w*i/7, y0 + S*0.035), (x0 + w*i/7, y0 + h)], fill=(220, 210, 190, 255), width=int(S*0.003))
        if i < 5:
            d.line([(cx_ - S*0.014, cy_), (cx_ - S*0.003, cy_ + S*0.012), (cx_ + S*0.016, cy_ - S*0.014)], fill=(60, 150, 90, 255), width=int(S*0.007))
    for i in range(2):   # rings on top
        d.ellipse(E(x0 + w*(0.25 + 0.5*i), y0, S*0.008, S*0.014), outline=(120, 120, 130, 255), width=int(S*0.004))
    d.line([(xc + S*0.05, cy - S*0.03), (x0 + S*0.02, y0 + h)], fill=INK, width=int(S*0.011))
    d.line([(oc - S*0.07, cy - S*0.03), (x0 + w - S*0.02, y0 + h)], fill=INK, width=int(S*0.011))

scene(wins, os.path.join(OUT_L, "online_wins.png"), "star")
scene(rate, os.path.join(OUT_L, "online_win_rate.png"), "percent")
scene(week, os.path.join(OUT_L, "online_wins.weekly.png"), "weekly")
print("ok")
