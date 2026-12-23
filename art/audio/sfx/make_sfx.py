"""Placing sounds and win, tie and lose stings for each land, made by code from CC0 samples.

Each placing sound is the land's material (a knock, a clink, a clang) under a
short note on the land's instrument. The note is one of the seven notes of
C major, so the game can pick the one that fits the chord playing at that
moment: cross notes sit higher and brighter, ring notes lower and rounder.

    python art/audio/sfx/make_sfx.py      # writes assets/audio/<land>/*.ogg

Uses render_samples.py (same folder of samples, XORIA_SAMPLES).
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "art", "audio", "main-theme", "sheet"))
import render_samples as rs  # noqa: E402

SR = rs.SR
SCALE = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
CROSS, RING = 72, 60  # cross notes from C5 up, ring notes from C4 up

# land key -> (folder name, pitched instrument, material hits, win phrase instrument, win phrase, extra win hits)
LANDS = {
    "pine": ("pine_wood", "strumstick", ["woodblock"], "flute", [60, 64, 67, 72], "chimes"),
    "snow": ("snowy_ridge", "vibes", ["triangle"], "vibes", [72, 76, 79, 84], "triangle"),
    "cliff": ("cliff_falls", "harp", ["claves"], "violins", [60, 62, 64, 65, 67, 69, 71, 72], None),
    "rust": ("rust_wastes", "guitar_lead", ["anvil", "brake"], "guitar_rhythm", [48, 48, 55, 60], "crash"),
    "village": ("village_green", "marimba", ["frame"], "recorder", [72, 67, 72, 76, 79], "bell"),
    "cove": ("pirate_cove", "violin_spic", ["cajon"], "harmonica", [67, 72, 71, 72, 74, 76], "tambourine"),
    "blossom": ("blossom_hills", "koto", ["shaker"], "alto_recorder", [67, 69, 72, 74, 76], "chimes"),
    "jungle": ("jungle_falls", "marimba", ["slit"], "ocarina", [72, 74, 76, 79, 84], "conga"),
    "stones": ("standing_stones", "glock", ["frame"], "choir", [60, 63, 67, 72], "gong"),
}

rs.H.update({
    "claves": lambda: rs.Hits(f"{rs.ST}/Claves", gain=0.6),
    "gong": lambda: rs.Hits(f"{rs.ST}/Gong 1", gain=0.5),
})
made = {}


def get(table, name):
    key = (id(table), name)
    if key not in made:
        made[key] = table[name]()
    return made[key]


def fresh(name):
    """Same random choices for a sound every run, whatever was made before it."""
    import zlib
    rs.rng = np.random.default_rng(zlib.crc32(name.encode()))
    for v in made.values():
        if isinstance(v, rs.Hits):
            v.i = 0


def place(x, sig, at, gain=1.0):
    s = int(at * SR)
    e = min(len(sig), s + len(x))
    sig[s:e] += x[: e - s] * gain


def finish(sig, peak=0.7):
    sig = sig[: np.nonzero(np.abs(sig) > 1e-4)[0][-1] + 1] if np.any(np.abs(sig) > 1e-4) else sig
    fade = min(len(sig), int(0.05 * SR))
    sig[-fade:] *= np.linspace(1, 0, fade)
    return sig * (peak / (np.abs(sig).max() + 1e-9))


def write_ogg(path, sig):
    import soundfile
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):  # Ogg files get a random stream id, so keep the old file if the sound is the same
        old, _ = soundfile.read(path, dtype="float32")
        n = min(len(old), len(sig))
        if abs(len(old) - len(sig)) < 4096 and np.sqrt(np.mean((old[:n] - sig[:n]) ** 2)) < 0.01:
            return
    soundfile.write(path, sig.astype(np.float32), SR, format="OGG", subtype="VORBIS")


def placing(land, who, pc):
    fresh(f"{land}_place_{who}_{pc}")
    _, inst, hits, *_ = LANDS[land]
    sig = np.zeros(int(1.6 * SR), np.float32)
    base = CROSS if who == "cross" else RING
    tone = get(rs.S, inst).render(base + pc, 92 if who == "cross" else 80, 0.35)
    # brighter, quicker cross; rounder ring with the material a touch louder
    for i, h in enumerate(hits):
        place(get(rs.H, h).render(90), sig, 0.0 + 0.02 * i, 0.55 if who == "cross" else 0.7)
    place(tone, sig, 0.03, 1.0)
    return finish(sig, 0.6 if who == "cross" else 0.55)


def lose(land):
    """Kind, not harsh: the win phrase turned downward in minor, ending soft on the low home note."""
    fresh(f"{land}_lose")
    _, inst, hits, win_inst, phrase, extra = LANDS[land]
    sig = np.zeros(int(4 * SR), np.float32)
    top = max(phrase)
    notes = [top, top - 2, top - 5, top - 9, top - 12]  # C Bb G Eb C: a gentle fall in C minor
    step = 0.22
    for i, p in enumerate(notes):
        last = i == len(notes) - 1
        place(get(rs.S, win_inst).render(p, 74 - 4 * i, 1.6 if last else step * 1.4), sig, i * step)
    for p in (48, 51, 55):  # a soft C minor chord under the last note
        place(get(rs.S, inst).render(p + (24 if inst in ("glock", "vibes") else 12), 60, 1.4), sig, (len(notes) - 1) * step, 0.35)
    return finish(sig, 0.5)


def sting(land, tie=False):
    fresh(f"{land}_{'tie' if tie else 'win'}")
    _, inst, hits, win_inst, phrase, extra = LANDS[land]
    sig = np.zeros(int(5 * SR), np.float32)
    step = 0.16
    notes = phrase if not tie else [p - 12 for p in phrase[:2]] + [phrase[0] - 10]  # a tie falls and does not land
    for i, p in enumerate(notes):
        last = i == len(notes) - 1
        x = get(rs.S, win_inst).render(p, 96 if not tie else 70, 1.4 if last else step * 1.3)
        place(x, sig, i * step, 1.0)
    if not tie:
        end = (len(notes) - 1) * step
        for p in (60, 64, 67):  # the home chord under the last note
            place(get(rs.S, inst).render(p if inst not in ("glock", "vibes") else p + 12, 80, 1.2), sig, end, 0.5)
        if extra:
            place(get(rs.H, extra).render(90), sig, end, 0.6)
    return finish(sig, 0.8 if not tie else 0.55)


def achievement(kind):
    """Unlock toasts, all from the theme's opening (C, E, E... up to G).

    unlock: the music box opening on glockenspiel with a triangle; every achievement.
    big:    the opening on strings and flute over a harp sweep and timpani; the hard ones
            (beating Thunderhead or Mirrow, the whole world).
    humble: a tuba sliding down, a little silly; the hidden Humble pie.
    """
    fresh(f"achievement_{kind}")
    sig = np.zeros(int(4 * SR), np.float32)
    if kind == "unlock":
        for i, p in enumerate((84, 88, 91, 96)):
            place(get(rs.S, "glock").render(p, 90, 0.9 if i == 3 else 0.2), sig, i * 0.11)
        place(get(rs.S, "kalimba").render(72, 70, 1.0), sig, 0.33, 0.5)
        place(get(rs.H, "triangle").render(80), sig, 0.33, 0.5)
        return finish(sig, 0.6)
    if kind == "big":
        for i, p in enumerate(range(48, 86, 3)):  # harp sweep up through C major-ish
            place(get(rs.S, "harp").render(p - p % 12 + min((0, 4, 7), key=lambda c: abs(c - p % 12)), 70, 1.2), sig, i * 0.035, 0.5)
        place(get(rs.H, "timpani").render(100), sig, 0.45)
        for i, (p, d) in enumerate(((72, 0.25), (76, 0.25), (79, 1.6))):
            t = 0.45 + i * 0.25
            place(get(rs.S, "violins").render(p, 96, d), sig, t, 0.9)
            place(get(rs.S, "flute_vib").render(p + 12, 80, d), sig, t, 0.5)
        for p in (48, 55, 64):
            place(get(rs.S, "cellos").render(p, 85, 1.8), sig, 0.95, 0.5)
        place(get(rs.S, "glock").render(96, 80, 1.5), sig, 0.95, 0.5)
        return finish(sig, 0.8)
    for i, p in enumerate((43, 42, 41, 36)):  # humble: wah, wah, wah, waaah
        place(get(rs.S, "tuba").render(p, 85, 0.9 if i == 3 else 0.28), sig, i * 0.32)
    place(get(rs.H, "woodblock").render(80), sig, 1.4, 0.5)
    return finish(sig, 0.6)


def main():
    ui = os.path.join(REPO, "assets", "audio", "ui")
    for kind in ("unlock", "big", "humble"):
        write_ogg(os.path.join(ui, f"achievement_{kind}.ogg"), achievement(kind))
    print("achievements ok")
    for land, (folder, *_) in LANDS.items():
        out = os.path.join(REPO, "assets", "audio", folder)
        for who in ("cross", "ring"):
            for name, pc in SCALE.items():
                write_ogg(os.path.join(out, f"{land}_place_{who}_{name}.ogg"), placing(land, who, pc))
        write_ogg(os.path.join(out, f"{land}_win.ogg"), sting(land))
        write_ogg(os.path.join(out, f"{land}_tie.ogg"), sting(land, tie=True))
        write_ogg(os.path.join(out, f"{land}_lose.ogg"), lose(land))
        print(land, "ok")


if __name__ == "__main__":
    main()
