"""Packs each of a land's pictures once.

Blender writes every picture a model uses into its .glb, and Godot unpacks each
of those into a .png of its own. So a land's bark was in the game four times:
for the land and for each look of its marks. This points every repeat at one
.png beside the model instead, and takes the repeat out of the .glb.

Run it after exporting a land or its marks, then import the project again:
    python3 art/tools/share_textures.py            # every land
    python3 art/tools/share_textures.py pine_wood  # one land
tests/test_land_art.gd fails while a land has a picture twice.
"""

import hashlib
import json
import struct
import sys
from pathlib import Path

ART = Path(__file__).resolve().parents[2] / "assets" / "art"
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def read_glb(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20 : 20 + size])
    at = 20 + size
    body = b""
    if at < len(data):
        length = struct.unpack_from("<I", data, at)[0]
        body = data[at + 8 : at + 8 + length]
    return doc, body


def write_glb(path, doc, body):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body += b"\0" * (-len(body) % 4)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body))
        + struct.pack("<II", len(text), JSON_CHUNK)
        + text
        + struct.pack("<II", len(body), BIN_CHUNK)
        + body
    )


def drop_views(doc, body, gone):
    """Takes buffer views and their bytes out, and renumbers the rest."""
    views, out, moved = [], bytearray(), {}
    for i, view in enumerate(doc["bufferViews"]):
        if i in gone:
            continue
        start = view.get("byteOffset", 0)
        out += b"\0" * (-len(out) % 4)
        moved[i] = len(views)
        views.append({**view, "byteOffset": len(out)})
        out += body[start : start + view["byteLength"]]

    def renumber(node):
        if isinstance(node, dict):
            for key, value in node.items():
                if key == "bufferView":
                    node[key] = moved[value]
                else:
                    renumber(value)
        elif isinstance(node, list):
            for value in node:
                renumber(value)

    doc["bufferViews"] = []
    renumber(doc)
    doc["bufferViews"] = views
    doc["buffers"][0]["byteLength"] = len(out)
    return bytes(out)


def share(land):
    folder = ART / land
    owner = {}  # what a picture holds -> the .png that stays
    saved = 0
    # The land first, then its marks, so the land's own picture is the one kept.
    for path in sorted(folder.glob("*.glb"), key=lambda p: (len(p.stem), p.stem)):
        doc, body = read_glb(path)
        gone = set()
        for image in doc.get("images", []):
            if "bufferView" not in image:
                continue
            view = doc["bufferViews"][image["bufferView"]]
            start = view.get("byteOffset", 0)
            picture = body[start : start + view["byteLength"]]
            own = folder / f"{path.stem}_{image['name']}.png"
            kept = owner.setdefault(hashlib.sha256(picture).digest(), own)
            if kept == own:
                continue
            gone.add(image.pop("bufferView"))
            image.pop("mimeType", None)
            image["uri"] = kept.name
            saved += len(picture)
            for old in (own, own.with_name(own.name + ".import")):
                old.unlink(missing_ok=True)
            print(f"{path.name}: {image['name']} is now {kept.name}")
        if gone:
            write_glb(path, doc, drop_views(doc, body, gone))
    return saved


if __name__ == "__main__":
    lands = sys.argv[1:] or sorted(p.name for p in ART.iterdir() if p.is_dir())
    print(f"{sum(share(land) for land in lands) / 1e6:.1f} MB of repeats taken out")
