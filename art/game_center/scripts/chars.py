# Shared bits for the cute mark characters (an X or an O with a face), drawn at S=4096 and graded into the medal frame.
import math, os, sys, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_A = os.path.join(HERE, "..", "achievements")
OUT_L = os.path.join(HERE, "..", "leaderboards")
sys.argv = [sys.argv[0], REPO, "/tmp/unused"]
src = open(os.path.join(HERE, "render_painted.py")).read().split("for sub in")[0]
G = {"__file__": os.path.join(HERE, "render_painted.py")}; exec(src, G)
S = 4096
def E(cx, cy, rx, ry): return [cx-rx, cy-ry, cx+rx, cy+ry]
INK = (40, 30, 30, 255)

def bg(path, x, y, frac, blur=0.005, mood=None):
    return G["square"](G[path], x, y, frac, size=S, mood=mood).filter(ImageFilter.GaussianBlur(S*blur))

def ring(d, cx, cy, R1, R0, base, lo, hi, seams=10, skip_bottom=True, seam_w=0.008):
    d.ellipse(E(cx + S*0.008, cy + S*0.012, R1, R1), fill=lo)
    d.ellipse(E(cx, cy, R1, R1), fill=base)
    d.ellipse(E(cx, cy, R0, R0), fill=(0, 0, 0, 0))
    d.arc(E(cx, cy, R0 + S*0.004, R0 + S*0.004), 200, 380, fill=lo, width=int(S*0.01))
    d.arc(E(cx, cy, R1 - S*0.01, R1 - S*0.01), 190, 280, fill=hi, width=int(S*0.012))
    for k in range(seams):
        a = math.radians(k*360/seams + 18)
        if skip_bottom and 55 < math.degrees(a) % 360 < 125: continue
        d.line([(cx + math.cos(a)*R0, cy + math.sin(a)*R0), (cx + math.cos(a)*R1, cy + math.sin(a)*R1)], fill=lo, width=int(S*seam_w))

def cross(d, cx, cy, L, Wd, base, lo, hi, ends=None):
    for ang in (-45, 45):
        a = math.radians(ang); ux, uy = math.cos(a), math.sin(a); vx, vy = -uy, ux
        pts = [(cx + ux*L + vx*Wd, cy + uy*L + vy*Wd), (cx + ux*L - vx*Wd, cy + uy*L - vy*Wd),
               (cx - ux*L - vx*Wd, cy - uy*L - vy*Wd), (cx - ux*L + vx*Wd, cy - uy*L + vy*Wd)]
        d.polygon([(p[0]+S*0.008, p[1]+S*0.01) for p in pts], fill=lo)
        d.polygon(pts, fill=base)
        d.line([pts[0], pts[3]], fill=hi, width=int(S*0.007))
        if ends: ends(d, ux, uy, vx, vy)
    return

def legs(d, cx, top, foot, spread=0.03, boot=INK, col=INK, lw=0.012):
    w = int(S*lw)
    d.line([(cx - S*spread, top), (cx - S*(spread + 0.03), foot)], fill=col, width=w)
    d.line([(cx + S*spread, top), (cx + S*(spread + 0.025), foot)], fill=col, width=w)
    d.ellipse(E(cx - S*(spread + 0.043), foot + S*0.005, S*0.028, S*0.015), fill=boot)
    d.ellipse(E(cx + S*(spread + 0.038), foot + S*0.005, S*0.028, S*0.015), fill=boot)

def arm(d, x0, y0, x1, y1, col=INK, hand=None, lw=0.012):
    d.line([(x0, y0), (x1, y1)], fill=col, width=int(S*lw))
    d.ellipse(E(x1, y1, S*0.014, S*0.014), fill=hand or col)

def face(d, fx, fy, k=1.0, eyes="dot", mouth="grin", brows=None, blush=True, ink=INK):
    for sx in (-1, 1):
        ex = fx + sx*S*0.03*k
        if eyes == "dot":
            d.ellipse(E(ex, fy - S*0.01*k, S*0.01*k, S*0.013*k), fill=ink)
            d.ellipse(E(ex + S*0.0035*k, fy - S*0.016*k, S*0.0035*k, S*0.0035*k), fill=(255, 255, 255, 255))
        elif eyes == "happy":
            d.arc(E(ex, fy - S*0.006*k, S*0.014*k, S*0.012*k), 190, 350, fill=ink, width=int(S*0.009*k))
        if brows == "worried":
            d.line([(ex - sx*S*0.004*k, fy - S*0.04*k), (ex + sx*S*0.016*k, fy - S*0.032*k)], fill=ink, width=int(S*0.007*k))
        if blush:
            d.ellipse(E(fx + sx*S*0.048*k, fy + S*0.018*k, S*0.014*k, S*0.007*k), fill=(236, 130, 110, 210))
    if mouth == "grin":
        d.chord(E(fx, fy + S*0.008*k, S*0.024*k, S*0.024*k), 0, 180, fill=ink)
        d.chord(E(fx, fy + S*0.02*k, S*0.014*k, S*0.009*k), 0, 180, fill=(220, 100, 100, 255))
    elif mouth == "smile":
        d.arc(E(fx, fy + S*0.004*k, S*0.02*k, S*0.016*k), 20, 160, fill=ink, width=int(S*0.008*k))
    elif mouth == "wobbly":
        pts = [(fx - S*0.02*k + i*S*0.008*k, fy + S*0.02*k + (S*0.004*k if i % 2 else -S*0.002*k)) for i in range(6)]
        d.line(pts, fill=ink, width=int(S*0.007*k))

def sparkle(d, px, py, r, col=(255, 240, 170, 255)):
    d.polygon([(px, py - r*S), (px + r*S*0.28, py), (px, py + r*S), (px - r*S*0.28, py)], fill=col)
    d.polygon([(px - r*S, py), (px, py + r*S*0.28), (px + r*S, py), (px, py - r*S*0.28)], fill=col)

def shadow(img, cx, y, rx=0.13, col=(40, 40, 40)):
    sh = Image.new("L", (S, S), 0); ImageDraw.Draw(sh).ellipse(E(cx, y, S*rx, S*0.022), fill=110)
    img.paste(Image.new("RGB", (S, S), col), (0, 0), sh.filter(ImageFilter.GaussianBlur(S*0.015)))

def finish(img, layer, id_, out):
    layer = layer.filter(ImageFilter.GaussianBlur(S*0.0012))
    img.paste(layer, (0, 0), layer)
    noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
    img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.18)
    art = G["grade"](img.resize((1024, 1024), Image.LANCZOS))
    G["ACH"][id_] = lambda: art
    G["achievement"](id_).save(out, dpi=(72, 72))

def lb_finish(img, layer, kind, out):
    layer = layer.filter(ImageFilter.GaussianBlur(S*0.0012))
    img.paste(layer, (0, 0), layer)
    noise = Image.effect_noise((S//4, S//4), 24).resize((S, S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
    img = Image.blend(img, ImageChops.overlay(img, Image.merge("RGB", (noise, noise, noise))), 0.18)
    art = G["vignette"](G["grade"](img.resize((1024, 1024), Image.LANCZOS)), 0.4)
    G["seal"](art, kind, 512, 1024*0.78, 1024*0.13).save(out, dpi=(72, 72))

def log_x(d, cx, cy, L=S*0.1, Wd=S*0.035):
    WOOD, WOOD_LO, WOOD_HI = (176, 116, 62, 255), (112, 70, 34, 255), (218, 160, 96, 255)
    def ends(d, ux, uy, vx, vy):
        for e in (1, -1):
            ex, ey = cx + e*ux*L, cy + e*uy*L
            d.ellipse(E(ex, ey, Wd, Wd), fill=(226, 180, 120, 255))
            for rr in (0.68, 0.35): d.ellipse(E(ex, ey, Wd*rr, Wd*rr), outline=WOOD_LO, width=int(S*0.003))
    cross(d, cx, cy, L, Wd, WOOD, WOOD_LO, WOOD_HI, ends=ends)

def ice_o(d, cx, cy, R1=S*0.095, R0=S*0.04):
    ring(d, cx, cy, R1, R0, (182, 218, 240, 255), (92, 144, 186, 255), (244, 252, 255, 255), seams=9, seam_w=0.007)
