"""Placing sounds and win, tie and lose stings for each land, made by code from CC0 samples.

Every land's sounds are played by the instruments of its music and bent the
way its music bends the tune (minor, pentatonic, bluesy...). A placing is the
land's material, a note on its plucked instrument and a touch of its feel
(wind, crickets, bubbles); there is one for each of the seven notes of C major
so the game can play the one that fits the chord of the moment, cross an
octave above ring. Win, tie and lose stings all play the theme's opening:
in full for a win, cut off on an open chord for a tie, falling in minor for
a loss.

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

# Each land's sounds are played by the instruments of its music, in the colour of its music.
#   lead:    the instrument that plays the motif in the stings and the note of a placing
#   chord:   the instrument holding the final chord
#   bass:    the low note under the final chord (None for none)
#   hits:    the land's material, struck with every placing
#   garnish: extra sounds that give the land its feel (see GARNISH)
#   colour:  how the land bends the C major notes (as in its music)
LANDS = {
    "pine": dict(folder="pine_wood", lead="flute", pluck="strumstick", chord="strumstick", bass="contrabass_pizz",
                 hits=["woodblock"], garnish=["wind"], end=["chimes"], colour=None),
    "snow": dict(folder="snowy_ridge", lead="vibes", pluck="glock", chord="glass_pad", bass=None,
                 hits=["triangle"], garnish=["shimmer"], end=["triangle"], colour=None, up=12),
    "cliff": dict(folder="cliff_falls", lead="violins", pluck="harp", chord="cellos", bass="cellos",
                  hits=["claves"], garnish=["harp_sweep"], end=["timpani"], colour=None),
    "rust": dict(folder="rust_wastes", lead="guitar_lead", pluck="guitar_rhythm", chord="guitar_rhythm", bass="electric_bass",
                 hits=["anvil"], garnish=["power"], end=["crash", "kick", "anvil"], colour="bluesy"),
    "blossom": dict(folder="blossom_hills", lead="alto_recorder", pluck="koto", chord="koto", bass="contrabass_pizz",
                    hits=["shaker"], garnish=["chimes_soft", "grace"], end=["chimes"], colour="pentatonic"),
    "village": dict(folder="village_green", lead="recorder", pluck="strumstick", chord="strumstick", bass="tuba",
                    hits=["clap"], garnish=["banjo_roll"], end=["bell", "cowbell", "clap"], colour=None),
    "cove": dict(folder="pirate_cove", lead="harmonica", pluck="violin_spic", chord="harmonica", bass="tuba",
                 hits=["cajon"], garnish=["stomp"], end=["tambourine", "cajon"], colour=None),
    "jungle": dict(folder="jungle_falls", lead="ocarina", pluck="marimba", chord="marimba", bass="contrabass_pizz",
                   hits=["slit"], garnish=["crickets"], end=["conga", "rainstick"], colour="lydian"),
    "stones": dict(folder="standing_stones", lead="glock", pluck="glock", chord="choir", bass="violins_pizz",
                   hits=["frame"], garnish=["bubbles", "choir_breath"], end=["gong", "frame"], colour="harmonic_minor", up=12),
}

rs.H.update({
    "claves": lambda: rs.Hits(f"{rs.ST}/Claves", gain=0.6),
    "gong": lambda: rs.Hits(f"{rs.ST}/Gong 1", gain=0.5),
})
made = {}

# The theme's opening, C E E | F F | G (one bar of 3/4 = 6 eighths at 84 bpm).
EIGHTH = 60 / 84 / 2
MOTIF = [(72, 0, 1), (76, 2, 1), (76, 3, 2), (77, 6, 1), (77, 8, 1), (79, 9, 3)]  # pitch, start, length in eighths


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


import arrange_lands as al  # noqa: E402  (the same colour functions as the music)


def colour(land, p, i=0):
    c = LANDS[land]["colour"]
    return {"minor": al.minor, "pentatonic": al.pentatonic, "lydian": al.lydian,
            "harmonic_minor": al.harmonic_minor}.get(c, lambda q: q)(p) if c != "bluesy" else al.bluesy(p, i)


def garnish(land, sig, at, who, strong):
    """The small extra sounds that tell you which land you are in."""
    L = LANDS[land]
    for g in L["garnish"]:
        if g == "wind":
            place(get(rs.S, "wind").render(60, 60 if strong else 34, 0.5 if strong else 0.25), sig, at, 0.35)
        elif g == "shimmer":
            for k, p in enumerate((96, 103, 108)):
                place(get(rs.S, "glock").render(p, 50, 0.4), sig, at + 0.05 + k * 0.06, 0.25 if strong else 0.15)
        elif g == "harp_sweep":
            for k, p in enumerate((60, 64, 67, 72, 76, 79) if strong else (67, 72)):
                place(get(rs.S, "harp").render(p, 60, 0.8), sig, max(0, at - 0.03 * (6 - k)), 0.3)
        elif g == "power":
            pass  # the placing itself is a power chord, below
        elif g == "chimes_soft":
            place(get(rs.H, "chimes").render(60 if strong else 40), sig, at + 0.05, 0.25)
        elif g == "banjo_roll" and strong:
            for k, p in enumerate((60, 64, 67, 72, 67, 64)):
                place(get(rs.S, "strumstick").render(p, 60, 0.2), sig, at + k * EIGHTH * 0.5, 0.3)
        elif g == "stomp":
            place(get(rs.H, "kick").render(80), sig, at, 0.4 if who != "cross" else 0.25)
        elif g == "crickets":
            for k in range(3):
                place(get(rs.H, "cricket").render(70), sig, at + 0.25 + k * 0.08, 0.3)
        elif g == "bubbles":
            for k in range(3 if strong else 2):
                place(get(rs.H, "bubble").render(70), sig, at + 0.15 + k * 0.12, 0.35)
        elif g == "choir_breath" and strong:
            place(get(rs.S, "choir").render(48, 60, 1.0), sig, at, 0.3)


def placing(land, who, pc):
    """The land's material, a note on its plucked instrument (in the land's colour), and its garnish.

    The note is the chord tone the game asks for; cross sits an octave above ring."""
    fresh(f"{land}_place_{who}_{pc}")
    L = LANDS[land]
    sig = np.zeros(int(1.8 * SR), np.float32)
    base = (CROSS if who == "cross" else RING) + L.get("up", 0) - (12 if land == "rust" else 0)
    p = colour(land, base + pc, pc)
    vel = 96 if who == "cross" else 82
    for i, h in enumerate(L["hits"]):
        place(get(rs.H, h).render(90 if who == "ring" else 75), sig, 0.0 + 0.015 * i, 0.5 if who == "cross" else 0.65)
    if "grace" in L["garnish"]:  # a koto bend-up into the note
        place(get(rs.S, L["pluck"]).render(colour(land, p - 2), 60, 0.06), sig, 0.0, 0.5)
    if land == "rust":  # a palm-muted power chord
        for q in (p, p + 7, p + 12):
            place(get(rs.S, "guitar_rhythm").render(q, vel, 0.28), sig, 0.02, 0.6)
    else:
        place(get(rs.S, L["pluck"]).render(p, vel, 0.4 if who == "cross" else 0.55), sig, 0.03)
        if who == "cross":  # a brighter, quieter octave on top
            place(get(rs.S, L["pluck"]).render(p + 12, 70, 0.3), sig, 0.04, 0.25)
    garnish(land, sig, 0.0, who, strong=False)
    return finish(sig, 0.62 if who == "cross" else 0.58)


def phrase(land, kind):
    """The theme's opening played on the land's lead instrument: in full for a win,
    cut short on an open chord for a tie, falling in minor for a loss."""
    fresh(f"{land}_{kind}")
    L = LANDS[land]
    up = L.get("up", 0) - (12 if land == "rust" else 0)
    sig = np.zeros(int(6 * SR), np.float32)
    if kind == "win":
        notes = [(colour(land, p + up, i), s, n) for i, (p, s, n) in enumerate(MOTIF)] + [(colour(land, 84 + up), 12, 6)]
        chord, vel = [60, 64, 67], 96
    elif kind == "tie":
        notes = [(colour(land, p + up, i), s, n) for i, (p, s, n) in enumerate(MOTIF[:5])]
        notes.append((colour(land, 79 + up), 9, 5))
        chord, vel = [60, 65, 67], 78  # C F G: open, unresolved
    else:  # lose: the opening turned down, in minor, slower and softer
        notes = [(79 + up, 0, 2), (75 + up, 2, 1), (75 + up, 3, 2), (74 + up, 6, 1), (74 + up, 8, 1), (72 + up, 9, 6)]
        chord, vel = [60, 63, 67], 70
    stretch = 1.25 if kind == "lose" else 1.0
    end = max(s for _, s, _ in notes) * EIGHTH * stretch
    for i, (p, s, n) in enumerate(notes):
        last = s * EIGHTH * stretch >= end
        place(get(rs.S, L["lead"]).render(p, vel - (6 * i if kind == "lose" else 0), (n * EIGHTH * stretch) + (0.9 if last else 0)),
              sig, s * EIGHTH * stretch)
    lift = L.get("up", 0) if L["chord"] in ("glock", "vibes") else 0
    for q in chord:  # the closing chord, rolled
        cq = colour(land, q, 0) if kind == "win" else q
        place(get(rs.S, L["chord"]).render(cq + lift, vel - 14, 1.6), sig, end + 0.02 * chord.index(q), 0.45)
    if L["bass"]:
        place(get(rs.S, L["bass"]).render(36 if L["bass"] not in ("tuba", "electric_bass") else 36, vel - 10, 1.4), sig, end, 0.6)
    if kind == "win":  # the land's pulse under the motif, its garnish, and its ending hits
        for b in range(2):
            for h in L["hits"]:
                place(get(rs.H, h).render(70), sig, b * 6 * EIGHTH, 0.3)
        garnish(land, sig, end - 0.1, "cross", strong=True)
        for h in L["end"]:
            place(get(rs.H, h).render(95), sig, end, 0.55)
    elif kind == "tie":
        garnish(land, sig, end, "ring", strong=False)
    else:
        if land == "stones":
            garnish(land, sig, end, "ring", strong=True)
    return finish(sig, {"win": 0.82, "tie": 0.6, "lose": 0.55}[kind])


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
    for land, L in LANDS.items():
        out = os.path.join(REPO, "assets", "audio", L["folder"])
        for who in ("cross", "ring"):
            for name, pc in SCALE.items():
                write_ogg(os.path.join(out, f"{land}_place_{who}_{name}.ogg"), placing(land, who, pc))
        for kind in ("win", "tie", "lose"):
            write_ogg(os.path.join(out, f"{land}_{kind}.ogg"), phrase(land, kind))
        print(land, "ok")


if __name__ == "__main__":
    main()
