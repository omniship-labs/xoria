"""Make the island's edge textures.

    python3 -I art/island/scripts/island_textures.py   (needs Pillow)

Each is one Z-Image-Turbo picture from prompts/island.batch.json (ComfyUI's output folder,
xoria/island/, seed 101): a strip of cliff face seen straight on, from the land's rim at the top
down to the foot of its edge. island_edges.py wraps them round the island, so each is made to
repeat from side to side by fading its right end into its left.
"""
import os
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "textures"
SRC = Path(os.environ.get("PICTURES", Path.home() / "dev/ComfyUI/output/xoria/island"))
OUT.mkdir(parents=True, exist_ok=True)
NAMES = ["pine", "snow", "slate", "sandstone", "limestone", "blossom", "underside"]
OVERLAP = 192  # pixels faded across the seam

for name in NAMES:
    src = sorted(SRC.glob(f"edge-{name}_s101_*.png"))[-1]
    im = Image.open(src).convert("RGB")
    w, h = im.size
    im = im.crop((0, 12, w, h - 4)).resize((w, h))  # trim the pale margin some pictures have along the top
    body = im.crop((0, 0, w - OVERLAP, h))
    tail = im.crop((w - OVERLAP, 0, w, h))
    mask = Image.linear_gradient("L").rotate(-90, expand=True).resize((OVERLAP, h))  # 255 at the left
    head = body.crop((0, 0, OVERLAP, h))
    body.paste(Image.composite(tail, head, mask), (0, 0))
    body.resize((1024, 384), Image.LANCZOS).save(OUT / f"edge_{name}.png")
    print("wrote", OUT / f"edge_{name}.png")
