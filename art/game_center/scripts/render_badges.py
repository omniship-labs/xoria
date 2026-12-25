# Renders Xoria's achievement badges (ported from game/ui/achievement_badge.gd)
# as 1024x1024 RGB PNGs for App Store Connect.
import math, sys
from PIL import Image, ImageDraw
OUT = sys.argv[1]
SS = 4; S = 1024 * SS
CREAM = (255, 231, 194)   # PRIMARY, dark theme
INK = (42, 26, 12)        # INK, dark theme
TAU, PI = math.tau, math.pi
IDS = ["first_win","win_online","every_land","beat_beginner","beat_casual","beat_strong","beat_expert",
       "beat_mirrow","clean_sweep","all_lands","no_land","ten_friends","full_tie","tie_expert","humble_pie",
       "first_steps","wanderer","top_of_world","old_pine","every_tree","swim_lands","round_rim"]

def render(id_):
    img = Image.new("RGB", (S, S), CREAM)
    d = ImageDraw.Draw(img)
    c = (S/2, S/2); r = S*0.30; w = max(1.6, S*0.05)
    # faint outer ring, as the earned badge's halo
    def V(x, y): return (c[0]+x*r, c[1]+y*r)
    def dot(p, rad):
        d.ellipse([p[0]-rad, p[1]-rad, p[0]+rad, p[1]+rad], fill=INK)
    def line(a, b, ww=w):
        d.line([a, b], fill=INK, width=int(ww)); dot(a, ww/2); dot(b, ww/2)
    def poly(pts, closed=True, ww=w):
        p = [V(*q) for q in pts]
        if closed: p.append(p[0])
        d.line(p, fill=INK, width=int(ww), joint="curve")
        for q in p: dot(q, ww/2)
    def arc(cc, rad, a0, a1, ww=w):
        R = rad + ww/2
        d.arc([cc[0]-R, cc[1]-R, cc[0]+R, cc[1]+R], math.degrees(a0), math.degrees(a1), fill=INK, width=int(ww))
        for a in (a0, a1): dot((cc[0]+rad*math.cos(a), cc[1]+rad*math.sin(a)), ww/2)
    if id_ == "first_win":
        poly([(-0.7,-0.8),(0.7,-0.8),(0.55,-0.1),(0,0.2),(-0.55,-0.1)])
        line(V(0,0.2), V(0,0.7)); line(V(-0.45,0.85), V(0.45,0.85))
    elif id_ == "win_online":
        arc(c, r*0.9, 0, TAU); line(V(-0.9,0), V(0.9,0)); arc(c, r*0.9, -PI*0.5, PI*0.5)
        poly([(0,-0.9),(-0.4,-0.45),(-0.45,0),(-0.4,0.45),(0,0.9)], False)
    elif id_ == "every_land":
        side = r*1.6; x0 = c[0]-side/2; y0 = c[1]-side/2
        d.rectangle([x0, y0, x0+side, y0+side], outline=INK, width=int(w))
        for i in (1, 2):
            t = side*i/3
            line((x0+t, y0), (x0+t, y0+side), w*0.8); line((x0, y0+t), (x0+side, y0+t), w*0.8)
    elif id_ == "beat_beginner": poly([(-0.9,0.6),(0,-0.2),(0.9,0.6)], False)
    elif id_ == "beat_casual": poly([(-0.9,0.6),(-0.35,-0.2),(0.1,0.3),(0.45,-0.05),(0.9,0.6)], False)
    elif id_ == "beat_strong": poly([(-0.95,0.7),(-0.1,-0.75),(0.3,-0.05),(0.5,-0.3),(0.95,0.7)], False)
    elif id_ == "beat_expert":
        pts = []
        for i in range(10):
            a = -PI*0.5 + TAU*i/10; k = 0.95 if i % 2 == 0 else 0.42
            pts.append((math.cos(a)*k, math.sin(a)*k))
        poly(pts)
    elif id_ == "beat_mirrow":
        arc(V(-0.4,0.1), r*0.42, PI*0.5, PI*1.6); arc(V(0.05,-0.15), r*0.5, PI*1.05, PI*1.95)
        arc(V(0.5,0.15), r*0.38, -PI*0.55, PI*0.5); line(V(-0.4,0.52), V(0.5,0.52))
    elif id_ == "clean_sweep":
        poly([(0,-0.9),(0.75,-0.6),(0.65,0.2),(0,0.9),(-0.65,0.2),(-0.75,-0.6)])
        poly([(-0.32,0),(-0.05,0.28),(0.38,-0.25)], False)
    elif id_ == "all_lands":
        arc(c, r*0.8, 0, TAU); line(V(-0.8,0), V(0.8,0)); arc(c, r*0.8, PI*0.5, PI*1.5); line(V(0,-0.8), V(0,0.8))
    elif id_ == "no_land":
        for i in range(8): arc(c, r*0.75, TAU*i/8, TAU*(i+0.55)/8)
    elif id_ == "ten_friends":
        arc(V(-0.35,-0.35), r*0.3, 0, TAU); arc(V(-0.35,0.75), r*0.55, PI*1.05, PI*1.95)
        arc(V(0.45,-0.2), r*0.24, 0, TAU); arc(V(0.5,0.75), r*0.45, PI*1.15, PI*1.9)
    elif id_ == "full_tie":
        line(V(-0.7,-0.3), V(0.7,-0.3), w*1.2); line(V(-0.7,0.3), V(0.7,0.3), w*1.2)
    elif id_ == "tie_expert":
        line(V(-0.7,0.2), V(0.7,0.2), w*1.2); line(V(-0.7,0.7), V(0.7,0.7), w*1.2)
        arc(V(-0.3,-0.35), r*0.35, PI*0.5, PI*1.6); arc(V(0.2,-0.55), r*0.42, PI*1.05, PI*1.95)
        arc(V(0.55,-0.3), r*0.3, -PI*0.55, PI*0.5)
    elif id_ == "humble_pie":
        poly([(-0.9,0.15),(0.9,0.15),(0.7,0.7),(-0.7,0.7)]); arc(V(0,0.15), r*0.85, PI, TAU)
        line(V(-0.2,-0.35), V(-0.05,-0.15)); line(V(0.25,-0.45), V(0.4,-0.25))
    elif id_ == "first_steps":
        poly([(-0.55,-0.8),(0.05,-0.8),(0.1,0.05),(0.75,0.35),(0.75,0.8),(-0.55,0.8)]); line(V(-0.55,0.45), V(0.75,0.45), w*0.8)
    elif id_ == "wanderer":
        arc(c, r*0.9, 0, TAU); poly([(0.42,-0.42),(0.16,0.16),(-0.42,0.42),(-0.16,-0.16)])
    elif id_ == "top_of_world":
        poly([(-0.95,0.8),(0,-0.15),(0.95,0.8)], False); line(V(0,-0.15), V(0,-0.95)); poly([(0,-0.95),(0.55,-0.72),(0,-0.5)])
    elif id_ == "old_pine":
        poly([(0,-0.95),(0.45,-0.3),(0.22,-0.3),(0.7,0.4),(-0.7,0.4),(-0.22,-0.3),(-0.45,-0.3)]); line(V(0,0.4), V(0,0.9))
    elif id_ == "every_tree":
        arc(V(-0.42,-0.35), r*0.45, 0, TAU); line(V(-0.42,0.1), V(-0.42,0.85))
        poly([(0.5,-0.45),(0.9,0.4),(0.1,0.4)]); line(V(0.5,0.4), V(0.5,0.85))
    elif id_ == "swim_lands":
        for y in (-0.5, 0.05, 0.6):
            poly([(-0.9,y),(-0.6,y-0.2),(-0.3,y),(0,y+0.2),(0.3,y),(0.6,y-0.2),(0.9,y)], False)
    elif id_ == "round_rim":
        arc(c, r*0.8, -PI*0.3, PI*1.4); poly([(-0.62,-0.95),(-0.18,-0.77),(-0.4,-0.35)], False)
    return img.resize((1024, 1024), Image.LANCZOS)

for i in IDS:
    render(i).save(f"{OUT}/{i}.png", dpi=(72, 72))
print("ok", len(IDS))
