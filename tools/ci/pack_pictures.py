"""Packs the lands' pictures for the graphics chip, for the app builds.

The repository keeps the pictures small to download, and the game unpacks them
in full as it loads: four bytes for every pixel. This has Godot import them as
Basis Universal instead, which stays packed in the graphics chip's memory at a
quarter of the size (ASTC on phones and Apple's chips, BC7 on other
computers). The files are larger, so the website keeps the small ones, and the
app builds run this after the web export and import the project again
(.github/workflows/build-xoria.yml).

    python3 tools/ci/pack_pictures.py [project folder]          # then import
    python3 tools/ci/pack_pictures.py --check [project folder]  # after it

It changes the pictures' .import files: never commit those. A picture qualifies
when it is art the world draws (assets/art, with smaller copies of itself for
the distance) and its sides divide by the 4 pixels of a block.
"""

import re
import struct
import sys
from pathlib import Path

# The quality measured the same as the lossy pictures it replaces (about 41 dB
# against the originals). No loss made the files over half as large again, and
# level 2 took twice as long for nothing measurable.
SETTINGS = {
    "compress/mode": "4",
    "compress/uastc_level": "1",
    "compress/rdo_quality_loss": "4.0",
}
# How Godot marks Basis Universal data in an imported picture.
BASIS = 3
# The players' portraits are for the menus.
NOT_IN = ("players",)


def png_size(path):
    with path.open("rb") as f:
        head = f.read(24)
    return struct.unpack(">II", head[16:24])


def qualifies(settings, size):
    return "\nmipmaps/generate=true\n" in settings and size[0] % 4 == 0 and size[1] % 4 == 0


def packed(settings):
    for key, value in SETTINGS.items():
        settings, found = re.subn(rf"(?m)^{re.escape(key)}=.*$", f"{key}={value}", settings)
        if found != 1:
            raise SystemExit(f"No single {key} in the import settings")
    return settings


def pictures(project):
    """Each picture to pack, with its import settings' file."""
    art = Path(project) / "assets" / "art"
    for path in sorted(art.rglob("*.png.import")):
        picture = path.with_suffix("")
        if picture.relative_to(art).parts[0] in NOT_IN:
            continue
        if qualifies(path.read_text(), png_size(picture)):
            yield picture, path


def imported(project, path):
    """Where Godot keeps the picture it made with these settings."""
    found = re.search(r'(?m)^path="res://(.+)"$', path.read_text())
    return Path(project) / found[1] if found else None


def is_packed(texture):
    """Whether an imported picture (.ctex) holds Basis Universal data."""
    with texture.open("rb") as f:
        head = f.read(40)
    return head[:4] == b"GST2" and struct.unpack_from("<I", head, 36)[0] == BASIS


def check(project):
    """Fails when the import left a picture as it was."""
    left = []
    for picture, path in pictures(project):
        texture = imported(project, path)
        if texture is None or not texture.exists() or not is_packed(texture):
            left.append(picture.name)
    if left:
        raise SystemExit(f"{len(left)} pictures aren't packed: {', '.join(left)}")
    print("Every picture is packed")


def main(project):
    done = 0
    for _picture, path in pictures(project):
        path.write_text(packed(path.read_text()))
        # Without its old copy, Godot has to import it again.
        texture = imported(project, path)
        if texture:
            texture.unlink(missing_ok=True)
        done += 1
    if not done:
        raise SystemExit(f"No pictures to pack in {project}")
    print(f"{done} pictures to pack")


if __name__ == "__main__":
    args = sys.argv[1:]
    run = main
    if args[:1] == ["--check"]:
        run, args = check, args[1:]
    run(args[0] if args else ".")
