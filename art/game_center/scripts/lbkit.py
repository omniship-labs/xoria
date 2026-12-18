# Leaderboard kit: a hero mark beside the computer player's cloud, plus a prop that says what the board counts.
from chars import *

def slate_x(d, cx, cy, L=S*0.1, Wd=S*0.036):
    def ends(d, ux, uy, vx, vy):
        for t in (-0.34, 0.33):
            d.line([(cx + ux*L + vx*Wd*t, cy + uy*L + vy*Wd*t), (cx - ux*L + vx*Wd*t, cy - uy*L + vy*Wd*t)], fill=(70, 80, 96, 255), width=int(S*0.004))
    cross(d, cx, cy, L, Wd, (104, 116, 134, 255), (52, 60, 74, 255), (168, 180, 196, 255), ends=ends)

def log_o(d, cx, cy, R1=S*0.095, R0=S*0.042):
    ring(d, cx, cy, R1, R0, (176, 116, 62, 255), (112, 70, 34, 255), (218, 160, 96, 255), seams=8, seam_w=0.005)
    rc = (R0 + R1)/2; w = (R1 - R0)/2
    for k in range(8):
        a = math.radians(k*45 + 22.5)
        if 60 < math.degrees(a) % 360 < 120: continue
        px, py = cx + math.cos(a)*rc, cy + math.sin(a)*rc
        d.ellipse(E(px, py, w*0.95, w*0.95), fill=(226, 180, 120, 255), outline=(112, 70, 34, 255), width=int(S*0.003))
        d.ellipse(E(px, py, w*0.5, w*0.5), outline=(112, 70, 34, 200), width=int(S*0.003))

HEROES = {  # draw, is_O, ink
    "log_x": (lambda d, x, y: log_x(d, x, y), False, (52, 32, 20, 255)),
    "log_o": (lambda d, x, y: log_o(d, x, y), True, (52, 32, 20, 255)),
    "slate_x": (lambda d, x, y: slate_x(d, x, y), False, (28, 26, 36, 255)),
    "ice_o": (lambda d, x, y: ice_o(d, x, y), True, (34, 44, 66, 255)),
}

def cloud(img_layer, d, x, y, k, body, rim, face_kind, eyes_cols=None):
    cl = Image.new("L", (S, S), 0); cd = ImageDraw.Draw(cl)
    for (dx, dy, r) in [(-0.1, 0.02, 0.065), (-0.05, -0.035, 0.08), (0.03, -0.045, 0.08), (0.1, 0.0, 0.065), (0.0, 0.035, 0.085), (-0.07, 0.05, 0.055), (0.07, 0.05, 0.06)]:
        cd.ellipse(E(x + S*dx*k, y + S*dy*k, S*r*k, S*r*k*0.88), fill=255)
    cl = cl.filter(ImageFilter.GaussianBlur(S*0.008))
    img_layer.paste(Image.new("RGBA", (S, S), rim), (int(S*0.004), int(S*0.008)), cl.point(lambda v: int(v*0.7)))
    img_layer.paste(Image.new("RGBA", (S, S), body), (0, 0), cl.point(lambda v: 255 if v > 150 else int(v*1.4)))
    d = ImageDraw.Draw(img_layer); ink = (30, 32, 46, 255)
    if face_kind == "dazed":
        for sx in (-1, 1):
            ex, ey = x + sx*S*0.045*k, y
            d.line([(ex - S*0.012*k, ey - S*0.012*k), (ex + S*0.012*k, ey + S*0.012*k)], fill=ink, width=int(S*0.007*k))
            d.line([(ex - S*0.012*k, ey + S*0.012*k), (ex + S*0.012*k, ey - S*0.012*k)], fill=ink, width=int(S*0.007*k))
        d.arc(E(x, y + S*0.05*k, S*0.022*k, S*0.01*k), 200, 340, fill=ink, width=int(S*0.007*k))
        for j in range(3):
            a = math.radians(210 + 60*j); d.ellipse(E(x + math.cos(a)*S*0.06*k, y - S*0.065*k + math.sin(a)*S*0.015, S*0.007, S*0.007), fill=(240, 226, 150, 255))
    elif face_kind == "squint":
        for sx in (-1, 1):
            ex, ey = x + sx*S*0.045*k, y
            d.line([(ex + sx*S*0.012*k, ey - S*0.01*k), (ex - sx*S*0.008*k, ey), (ex + sx*S*0.012*k, ey + S*0.01*k)], fill=ink, width=int(S*0.007*k))
        d.ellipse(E(x, y + S*0.04*k, S*0.008*k, S*0.011*k), outline=ink, width=int(S*0.006*k))
    elif face_kind == "pout":
        for sx in (-1, 1):
            ex, ey = x + sx*S*0.045*k, y
            d.chord(E(ex, ey, S*0.012*k, S*0.01*k), 0, 180, fill=ink)
        d.arc(E(x, y + S*0.05*k, S*0.02*k, S*0.01*k), 200, 340, fill=ink, width=int(S*0.007*k))
    elif face_kind == "happy":
        for sx in (-1, 1):
            d.arc(E(x + sx*S*0.045*k, y, S*0.012*k, S*0.01*k), 190, 350, fill=ink, width=int(S*0.007*k))
        d.arc(E(x, y + S*0.025*k, S*0.018*k, S*0.014*k), 20, 160, fill=ink, width=int(S*0.007*k))
    elif face_kind == "mirrow":
        for sx, col in ((-1, (70, 150, 235, 255)), (1, (236, 162, 52, 255))):
            ex, ey = x + sx*S*0.045*k, y
            d.ellipse(E(ex, ey, S*0.02*k, S*0.02*k), fill=(250, 250, 255, 255))
            d.ellipse(E(ex, ey + S*0.003*k, S*0.014*k, S*0.014*k), fill=col)
            d.ellipse(E(ex, ey + S*0.003*k, S*0.006*k, S*0.006*k), fill=ink)
        d.arc(E(x, y + S*0.04*k, S*0.016*k, S*0.008*k), 200, 340, fill=ink, width=int(S*0.006*k))
    for sx in (-1, 1):
        d.ellipse(E(x + sx*S*0.07*k, y + S*0.03*k, S*0.012*k, S*0.006*k), fill=(200, 130, 150, 200))

def star(d, px, py, r):
    pts = []
    for k in range(10):
        a = math.radians(-90 + k*36); rr = r if k % 2 == 0 else r*0.45
        pts.append((px + math.cos(a)*rr, py + math.sin(a)*rr))
    d.polygon([(a + S*0.004, b + S*0.005) for a, b in pts], fill=(170, 120, 30, 255))
    d.polygon(pts, fill=(255, 206, 70, 255), outline=(255, 240, 170, 255))

def p_stars(d, hx, hy):
    for (dx, dy, r) in [(-0.12, -0.17, 0.035), (0.0, -0.22, 0.04), (0.12, -0.17, 0.032)]:
        star(d, hx + S*dx, hy + S*dy, S*r)
    for k in range(6): sparkle(d, hx + S*random.uniform(-0.18, 0.18), hy + S*random.uniform(-0.28, -0.1), random.uniform(0.01, 0.02))

def p_meter(d, mx, my, frac=0.75, r=S*0.085):
    d.ellipse(E(mx + S*0.006, my + S*0.008, r, r), fill=(60, 50, 40, 200))
    d.ellipse(E(mx, my, r, r), fill=(250, 244, 226, 255))
    d.pieslice(E(mx, my, r*0.92, r*0.92), -90, -90 + 360*frac, fill=(80, 170, 110, 255))
    d.ellipse(E(mx, my, r*0.45, r*0.45), fill=(250, 244, 226, 255))
    d.ellipse(E(mx, my, r, r), outline=(150, 110, 60, 255), width=int(S*0.008))

def p_stopwatch(d, mx, my, r=S*0.085):
    d.rectangle(E(mx, my - r - S*0.02, S*0.014, S*0.02), fill=(150, 150, 160, 255))
    d.ellipse(E(mx, my - r - S*0.04, S*0.022, S*0.012), fill=(170, 170, 180, 255))
    d.ellipse(E(mx + S*0.006, my + S*0.008, r, r), fill=(60, 50, 40, 200))
    d.ellipse(E(mx, my, r, r), fill=(200, 200, 210, 255))
    d.ellipse(E(mx, my, r*0.86, r*0.86), fill=(252, 250, 244, 255))
    for k in range(12):
        a = math.radians(k*30); d.line([(mx + math.cos(a)*r*0.72, my + math.sin(a)*r*0.72), (mx + math.cos(a)*r*0.82, my + math.sin(a)*r*0.82)], fill=(80, 80, 90, 255), width=int(S*0.004))
    d.pieslice(E(mx, my, r*0.7, r*0.7), -90, -30, fill=(250, 210, 120, 255))
    d.line([(mx, my), (mx + math.cos(math.radians(-30))*r*0.68, my + math.sin(math.radians(-30))*r*0.68)], fill=(210, 70, 60, 255), width=int(S*0.007))
    d.ellipse(E(mx, my, S*0.008, S*0.008), fill=(60, 60, 70, 255))
    for k in range(3):   # speed lines
        d.line([(mx - r - S*0.03 - k*S*0.01, my - S*0.03 + k*S*0.03), (mx - r - S*0.08 - k*S*0.01, my - S*0.03 + k*S*0.03)], fill=(255, 255, 255, 220), width=int(S*0.006))

def p_calendar(d, x0, y0, w=S*0.3, h=S*0.1):
    d.rectangle([x0 + S*0.006, y0 + S*0.008, x0 + w + S*0.006, y0 + h + S*0.008], fill=(60, 50, 40, 200))
    d.rectangle([x0, y0, x0 + w, y0 + h], fill=(252, 248, 236, 255), outline=(150, 110, 60, 255), width=int(S*0.006))
    d.rectangle([x0, y0, x0 + w, y0 + S*0.028], fill=(210, 80, 70, 255))
    for i in range(7):
        cx_ = x0 + w*(i + 0.5)/7; cy_ = y0 + S*0.065
        if i: d.line([(x0 + w*i/7, y0 + S*0.028), (x0 + w*i/7, y0 + h)], fill=(220, 210, 190, 255), width=int(S*0.003))
        if i < 5: d.line([(cx_ - S*0.011, cy_), (cx_ - S*0.002, cy_ + S*0.009), (cx_ + S*0.012, cy_ - S*0.011)], fill=(60, 150, 90, 255), width=int(S*0.006))
    for i in range(2): d.ellipse(E(x0 + w*(0.25 + 0.5*i), y0, S*0.007, S*0.012), outline=(120, 120, 130, 255), width=int(S*0.004))

def board(bgspec, hero, cloudspec, prop, kind, out, fog=None, seed=40):
    random.seed(seed)
    img = bg(*bgspec)
    if fog:
        m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).rectangle([0, 0, S, S*0.35], fill=fog[1])
        img = Image.composite(Image.new("RGB", (S, S), fog[0]), img, m.filter(ImageFilter.GaussianBlur(S*0.07)))
    L_ = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(L_)
    hx, hy = S*0.3, S*0.42
    cx_, cy_, ck, body, rim, fk = cloudspec[:6]
    cloud(L_, d, cx_, cy_, ck, body, rim, fk); d = ImageDraw.Draw(L_)
    draw, is_o, ink = HEROES[hero]
    legs(d, hx, hy + (S*0.085 if is_o else S*0.07), hy + S*0.15, spread=0.022)
    # the prop, and the hero's arm reaching to it
    if prop == "stars":
        p_stars(d, hx, hy); arm(d, hx + S*0.06, hy - S*0.01, hx + S*0.12, hy - S*0.11); arm(d, hx - S*0.06, hy - S*0.01, hx - S*0.12, hy - S*0.11)
    elif prop == "meter":
        p_meter(d, S*0.5, S*0.2, frac=cloudspec[6] if len(cloudspec) > 6 else 0.75); arm(d, hx + S*0.06, hy - S*0.01, S*0.5 - S*0.08, S*0.25)
    elif prop == "stopwatch":
        p_stopwatch(d, S*0.46, S*0.2, r=S*0.07); arm(d, hx + S*0.06, hy - S*0.01, S*0.46 - S*0.07, S*0.24)
    elif prop == "calendar":
        p_calendar(d, S*0.17, S*0.12); arm(d, hx + S*0.04, hy - S*0.04, hx + S*0.02, S*0.22); arm(d, hx - S*0.06, hy - S*0.02, hx - S*0.1, S*0.22)
    draw(d, hx, hy)
    if is_o: face(d, hx, hy + S*0.067, k=0.75, eyes="happy", mouth="grin", ink=ink)
    else: face(d, hx, hy - S*0.004, k=0.8, eyes="happy", mouth="grin", ink=ink)
    shadow(img, hx, hy + S*0.17, rx=0.09)
    lb_finish(img, L_, kind, out)
