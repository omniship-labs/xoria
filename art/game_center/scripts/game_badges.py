# The in-game copies of the achievement medals: each 1024 x 1024 medal in ../achievements/ cut round
# (transparent outside its gold rim) and shrunk to 192 x 192, written to assets/ui/achievements/<id>.png.
# The achievements screen and the unlock toast draw these (game/ui/achievement_badge.gd), so the game
# and Game Center show the same picture. Run again after redrawing a medal: python3 -I game_badges.py
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "achievements")
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "ui", "achievements"))
SIZE = 192
RIM = 1024 * 0.47 + 7     # the gold rim's outer edge (render_painted.achievement draws it at r + 6)

os.makedirs(OUT, exist_ok=True)
big = 1024 * 4
mask = Image.new("L", (big, big), 0)
c = big / 2
ImageDraw.Draw(mask).ellipse([c - RIM * 4, c - RIM * 4, c + RIM * 4, c + RIM * 4], fill=255)
mask = mask.resize((1024, 1024), Image.LANCZOS)
for name in sorted(os.listdir(SRC)):
    if not name.endswith(".png"):
        continue
    medal = Image.open(os.path.join(SRC, name)).convert("RGBA")
    medal.putalpha(mask)
    medal.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, name), optimize=True)
    print(name)
