"""Rough jungle field, mountain and waterfall over the empty-sky board, plus the repaint mask."""
import glob, os
from PIL import Image, ImageDraw, ImageFilter
d = os.path.expanduser("~/dev/ComfyUI/input/")
board = max(glob.glob(os.path.expanduser("~/dev/ComfyUI/output/xoria/players/board-clear_*.png")), key=os.path.getmtime)
im = Image.open(board).convert("RGB").resize((1344, 768), Image.LANCZOS)
g = ImageDraw.Draw(im)
field = [(532, 478), (812, 478), (832, 626), (508, 626)]
g.polygon(field, fill="#2f6b3f")
for x, y, r in [(720, 505, 30), (770, 525, 36), (790, 578, 30), (735, 570, 36), (690, 535, 28), (750, 605, 26), (690, 600, 30)]:
    g.ellipse([x - r, y - r * .8, x + r, y + r * .8], fill="#3f8a4a", outline="#1f4d2c", width=4)
# the mountain: two green-brown faces with a rocky tip, and a wide white fall down its front
g.polygon([(505, 596), (582, 372), (600, 372), (600, 596)], fill="#5c8a55")
g.polygon([(600, 372), (690, 596), (600, 596)], fill="#3a5f41")
g.polygon([(562, 430), (582, 372), (600, 372), (624, 436), (604, 424), (590, 440), (578, 426)], fill="#8d8478")
g.polygon([(586, 432), (600, 432), (612, 575), (580, 575)], fill="#eef9fc")
g.ellipse([545, 560, 660, 608], fill="#3fc0c4")
g.ellipse([572, 560, 624, 582], fill="#f4fcfd")
im.save(d + "xoria_jungle_layout.png")
m = Image.new("RGB", im.size, "black")
g = ImageDraw.Draw(m)
g.polygon(field, fill="white")
g.polygon([(492, 612), (572, 360), (610, 360), (700, 605)], fill="white")
m.filter(ImageFilter.GaussianBlur(6)).save(d + "xoria_jungle_mask.png")
