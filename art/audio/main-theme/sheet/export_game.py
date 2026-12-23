"""Turn the rendered music into the game's files.

Each looping piece is rendered twice round (render_samples.py). The second
round already carries the ring of the first, so cut out on its own it loops
end to start. Every loop is the same length, so the game can crossfade any two
bar for bar. The win and lose pieces play once.

    python art/audio/main-theme/sheet/export_game.py [piece ...]

Writes assets/audio/<land>/<key>_music.ogg and assets/audio/music/<piece>.ogg.
"""

import os
import sys
import zlib

import numpy as np
import soundfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "../../../.."))
SR = 48000
LOOP = round(48 * 60 / 84 * SR)  # 16 bars of 3 beats at 84 bpm
LEVEL = 0.1  # RMS, about -20 dBFS
KEYS = {"pine_wood": "pine", "snowy_ridge": "snow", "cliff_falls": "cliff", "rust_wastes": "rust",
        "village_green": "village", "pirate_cove": "cove", "blossom_hills": "blossom",
        "jungle_falls": "jungle", "standing_stones": "stones"}
LOOPS = [*KEYS, "whole_world", "title", "menus"]
ONCE = ["win", "lose"]


def export(piece):
    sig, sr = soundfile.read(os.path.join(HERE, "rendered", piece + ".wav"), dtype="float32", always_2d=True)
    assert sr == SR, piece
    if piece in LOOPS:
        assert len(sig) >= 2 * LOOP, piece
        sig = sig[LOOP:2 * LOOP]
    sig = sig * min(LEVEL / np.sqrt(np.mean(sig ** 2)), 0.89 / np.abs(sig).max())
    name = f"{piece}/{KEYS[piece]}_music.ogg" if piece in KEYS else f"music/{piece}.ogg"
    path = os.path.join(ROOT, "assets/audio", name)
    mark = "sound %08x" % zlib.crc32(np.round(sig * 32767).astype("<i2").tobytes())
    if os.path.exists(path):  # Ogg gets a random stream id: keep the old file if the sound is the same
        with soundfile.SoundFile(path) as old:
            if old.comment == mark:
                print(piece, "unchanged")
                return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with soundfile.SoundFile(path, "w", samplerate=SR, channels=2, format="OGG", subtype="VORBIS") as f:
        f.comment = mark
        for i in range(0, len(sig), SR):  # a long single write can crash libsndfile
            f.write(sig[i:i + SR])
    seam = np.abs(sig[0] - sig[-1]).max()
    step = np.quantile(np.abs(np.diff(sig, axis=0)), 0.999)
    print(f"{piece} {len(sig) / SR:.2f} s, peak {np.abs(sig).max():.2f}, seam {seam:.4f} (usual big step {step:.4f})")


if __name__ == "__main__":
    for p in sys.argv[1:] or LOOPS + ONCE:
        export(p)
