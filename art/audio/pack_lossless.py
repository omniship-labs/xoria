"""Make the game's sound files smaller without changing the sound.

Runs OptiVorbis (https://github.com/OptiVorbis/OptiVorbis, a development tool
that is not shipped) on every Ogg in assets/audio. A file is replaced only when
the new one is smaller and decodes to exactly the same samples, with the same
fingerprint comment. Files already packed stay as they are, so run it after any
script that writes sounds:

    OPTIVORBIS=/path/to/optivorbis python art/audio/pack_lossless.py [folder]
"""

import glob
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import soundfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
TOOL = os.environ.get("OPTIVORBIS", "optivorbis")


def sound(path):
    with soundfile.SoundFile(path) as f:
        return f.samplerate, f.comment, f.read(dtype="float32", always_2d=True)


def pack(path):
    """Returns the size before and after."""
    before = os.path.getsize(path)
    with tempfile.TemporaryDirectory(dir=os.path.dirname(path), prefix=".pack") as tmp:
        new = os.path.join(tmp, "new.ogg")
        subprocess.run([TOOL, "-q", "--remuxer_option", "randomize_stream_serials=false", path, new], check=True)
        if os.path.getsize(new) >= before:
            return before, before
        (rate, comment, old), (new_rate, new_comment, packed) = sound(path), sound(new)
        if rate != new_rate or comment != new_comment or not np.array_equal(old, packed):
            raise SystemExit(f"{path}: the packed file differs, nothing replaced")
        after = os.path.getsize(new)
        os.replace(new, path)
    return before, after


def main():
    folder = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "audio")
    files = sorted(glob.glob(os.path.join(folder, "**", "*.ogg"), recursive=True))
    with ThreadPoolExecutor(4) as pool:
        sizes = list(pool.map(pack, files))
    before, after = (sum(s[i] for s in sizes) for i in (0, 1))
    print(f"{len(files)} files, {sum(a < b for b, a in sizes)} packed: {before / 1e6:.2f} MB to {after / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
