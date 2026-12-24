"""Make the voices of the villagers and the animals (issue #59).

Every sound is synthesised here; no recordings and no AI audio. A voice is a
buzzing source (harmonics of a pitch that moves) shaped by a mouth (resonances
that move between vowels), with breath and roughness mixed in. The people have
no words. They share one set of sounds: the game gives each person their own
pitch, higher for the small ones.

    python art/audio/voices/make_voices.py [name ...]

Writes assets/audio/voices/<animal>.ogg and person_<sound>_<a, b or c>.ogg,
mono at 48 kHz.
"""

import os
import sys
import zlib

import numpy as np

SR = 48000
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
OUT = os.path.join(ROOT, "assets/audio/voices")
LOUD = 0.17  # RMS of the loudest fifth of a second
rng = np.random.default_rng(0)

# The mouth: three resonances (Hz) and how strong each is.
VOWELS = {
    "a": ((850, 1.0), (1350, 0.6), (2800, 0.25)),
    "o": ((520, 1.0), (920, 0.5), (2600, 0.12)),
    "u": ((360, 1.0), (820, 0.25), (2400, 0.05)),
    "e": ((530, 1.0), (1950, 0.5), (2700, 0.3)),
    "i": ((320, 1.0), (2450, 0.45), (3200, 0.3)),
    "m": ((270, 0.8), (1050, 0.08), (2200, 0.04)),
}


def curve(points, n):
    """A line through (when 0 to 1, value) points, or a constant."""
    if np.isscalar(points):
        return np.full(n, float(points))
    t, v = zip(*points)
    return np.interp(np.linspace(0, 1, n), t, v)


def env(n, attack=0.02, release=0.08):
    e = np.ones(n)
    a, r = min(int(attack * SR), n // 2), min(int(release * SR), n // 2)
    e[:a] = 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / max(a, 1))
    e[n - r:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(r) / max(r, 1))
    return e


def wander(n, rate):
    """Slow random movement from about -1 to 1, changing rate times a second."""
    k = max(int(n / SR * rate) + 2, 4)
    return np.interp(np.linspace(0, k - 1, n), np.arange(k), rng.uniform(-1, 1, k))


def noise(n, lo, hi):
    s = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    s *= 1 / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6)
    x = np.fft.irfft(s, n)
    return x / (np.abs(x).max() + 1e-9)


def voice(seconds, pitch, mouth, size=1.0, tilt=1.0, vibrato=(0, 0), tremolo=(0, 0), rough=0.0,
          breath=0.05, attack=0.02, release=0.08):
    """One call. pitch in Hz and mouth (vowels) are constants or curves; size
    below 1 is a bigger head. vibrato and tremolo are (times a second, depth);
    rough adds the growl of a hoarse throat."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    f0 = curve(pitch, n) * (1 + vibrato[1] * np.sin(2 * np.pi * vibrato[0] * t)) * (1 + 0.008 * wander(n, 25))
    if rough:
        f0 = f0 * (1 + 0.05 * rough * wander(n, 180))
    phase = 2 * np.pi * np.cumsum(f0) / SR
    if isinstance(mouth, str):
        mouth = [(0, mouth), (1, mouth)]
    shape = [(curve([(p, VOWELS[v][i][0] * size) for p, v in mouth], n),
              curve([(p, VOWELS[v][i][1]) for p, v in mouth], n)) for i in range(3)]
    out = np.zeros(n)
    for h in range(1, int(15000 / f0.min()) + 1):
        f = h * f0
        if f.min() > 15000:
            break
        gain = sum(g / (1 + ((f - c) / (0.09 * c + 45)) ** 2) for c, g in shape) + 0.015
        out += np.sin(h * phase) * gain * h ** -tilt * np.clip((15000 - f) / 1500, 0, 1)
    out /= np.abs(out).max() + 1e-9
    if rough:
        throat = np.sin(phase * 0.5 + 2 * wander(n, 40))
        out *= 1 - 0.45 * rough * (0.5 + 0.5 * throat)
    if breath:
        out += breath * noise(n, 0.7 * shape[0][0].mean(), 1.4 * shape[1][0].mean())
    out *= 1 - tremolo[1] * (0.5 + 0.5 * np.sin(2 * np.pi * tremolo[0] * t))
    return out * env(n, attack, release)


def whistle(seconds, pitch, warble=(0, 0), attack=0.01, release=0.03, overtone=0.12):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    f = curve(pitch, n) * (1 + warble[1] * np.sin(2 * np.pi * warble[0] * t))
    p = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(p) + overtone * np.sin(2 * p)) * env(n, attack, release)


def burst(seconds, lo, hi, fall=6.0):
    n = int(seconds * SR)
    return noise(n, lo, hi) * np.exp(-fall * np.arange(n) / n) * env(n, 0.001, 0.01)


def line(*parts):
    """Puts (when in seconds, sound, level) together."""
    sig = np.zeros(max(int(at * SR) + len(x) for at, x, _ in parts))
    for at, x, g in parts:
        s = int(at * SR)
        sig[s:s + len(x)] += x * g
    return sig


def again(count, gap, make, fade=0.9):
    """The same call a few times, a little different each time."""
    return line(*[(i * gap * rng.uniform(0.92, 1.08), make(i), fade ** i) for i in range(count)])


# --- Animals -------------------------------------------------------------------

def sheep():
    return voice(0.95, [(0, 300), (0.15, 345), (0.8, 320), (1, 270)], [(0, "m"), (0.14, "e"), (0.4, "a"), (1, "e")],
                 vibrato=(8.5, 0.035), tremolo=(8.5, 0.55), rough=0.35, tilt=0.6, release=0.2)


def goat():
    return voice(0.8, [(0, 430), (0.12, 520), (0.7, 480), (1, 390)], [(0, "m"), (0.1, "e"), (1, "e")],
                 vibrato=(12, 0.04), tremolo=(12, 0.7), rough=0.4, tilt=0.5, release=0.18)


def deer():
    return voice(0.38, [(0, 520), (0.3, 640), (1, 470)], [(0, "m"), (0.3, "e"), (1, "m")], tilt=1.1, breath=0.12, release=0.15)


def fox():
    return again(3, 0.27, lambda i: voice(0.16, [(0, 650), (0.35, 1080), (1, 560)], [(0, "a"), (1, "o")], size=1.3,
                                          rough=0.5, tilt=0.7, breath=0.12, attack=0.008, release=0.06))


def squirrel():
    return again(7, 0.105, lambda i: line((0, burst(0.045, 1800, 6500, 5), 0.6),
                 (0, whistle(0.05, [(0, 3100), (1, 1900)], release=0.03), 0.6)), 0.96)


def jay():
    return again(2, 0.42, lambda i: voice(0.32, [(0, 1250), (0.3, 1550), (1, 1250)], "a", size=2.1, rough=1.0,
                                          tilt=0.3, breath=0.5, attack=0.01))


def owl():
    hoo = lambda s, hi: voice(s, [(0, hi * 0.93), (0.3, hi), (1, hi * 0.92)], "u", tilt=2.2, breath=0.03, attack=0.05, release=0.14)
    return line((0, hoo(0.42, 390), 0.9), (0.62, hoo(0.16, 385), 0.7), (0.84, hoo(0.6, 395), 1.0))


def snowy_owl():
    return again(2, 0.62, lambda i: voice(0.42, [(0, 290), (0.3, 310), (1, 270)], "u", tilt=1.7, rough=0.3, breath=0.05, attack=0.04, release=0.12))


def raven():
    return again(2, 0.46, lambda i: voice(0.34, [(0, 330), (0.2, 390), (1, 300)], [(0, "o"), (0.25, "a"), (1, "a")],
                                          size=1.25, rough=1.0, tilt=0.3, breath=0.25, attack=0.012))


def hare():
    thump = lambda i: line((0, whistle(0.11, [(0, 150), (1, 75)], attack=0.002, release=0.07), 1.0), (0, burst(0.03, 200, 1400), 0.35))
    return again(3, 0.13, thump, 0.85)


def seal():
    return again(3, 0.36, lambda i: voice(0.25, [(0, 300), (0.35, 420), (1, 260)], [(0, "o"), (0.3, "a"), (1, "o")], size=0.9,
                                          rough=0.7, tilt=0.4, breath=0.1, attack=0.015))


def marmot():
    return again(2, 0.36, lambda i: whistle(0.2, [(0, 2500), (0.2, 2950), (1, 2350)], release=0.08))


def heron():
    return voice(0.42, [(0, 230), (0.2, 290), (1, 190)], [(0, "a"), (1, "o")], size=1.15, rough=1.0, tilt=0.25, breath=0.35, attack=0.012)


def dog():
    return again(2, 0.34, lambda i: line((0, voice(0.17, [(0, 300), (0.3, 470), (1, 210)], [(0, "u"), (0.35, "a"), (1, "o")],
                 rough=0.55, tilt=0.6, breath=0.15, attack=0.008, release=0.07), 1.0), (0, burst(0.03, 500, 2500), 0.12)))


def cat():
    return voice(0.72, [(0, 480), (0.35, 760), (0.7, 690), (1, 470)], [(0, "m"), (0.12, "i"), (0.45, "a"), (1, "u")], size=1.25,
                 tilt=0.8, breath=0.05, attack=0.05, release=0.2)


def duck():
    quacks = again(4, 0.21, lambda i: voice(0.15, [(0, 260), (0.3, 285 - 12 * i), (1, 215)], [(0, "a"), (1, "e")], size=1.45,
                                          rough=0.8, tilt=0.15, breath=0.15, attack=0.008, release=0.05), 0.86)
    return line((0, quacks, 1.0), (0.85, ducklings(), 0.4))


def ducklings():
    return again(5, 0.17, lambda i: whistle(0.08, [(0, 2900), (0.4, 3900), (1, 3300)], release=0.03), 0.95)


def songbird():
    a = whistle(0.12, [(0, 3300), (1, 4300)])
    b = whistle(0.1, [(0, 4700), (1, 3700)])
    c = whistle(0.34, 4100, warble=(26, 0.09), release=0.1)
    return line((0, a, 0.8), (0.16, b, 0.8), (0.3, a, 0.9), (0.46, c, 1.0))


def capybara():
    return again(4, 0.19, lambda i: line((0, whistle(0.12, [(0, 850), (0.6, 1350 + 60 * i), (1, 1200)], overtone=0.35), 0.8),
                 (0, burst(0.012, 900, 4000), 0.2)))


def monkey():
    oo = lambda i: voice(0.15, [(0, 380), (0.6, 520 + 40 * i), (1, 480)], "u", size=1.25, tilt=1.0, breath=0.1)
    aa = lambda i: voice(0.13, [(0, 820), (0.4, 1000), (1, 720)], "a", size=1.4, rough=0.4, tilt=0.7, breath=0.1)
    return line((0, again(3, 0.21, oo, 1.0), 0.8), (0.68, again(3, 0.17, aa), 0.8))


def parrot():
    squawk = voice(0.3, [(0, 820), (0.25, 1180), (1, 760)], [(0, "a"), (1, "e")], size=1.8, rough=0.9, tilt=0.3, breath=0.25, attack=0.01)
    return line((0, squawk, 1.0), (0.42, whistle(0.16, [(0, 1700), (1, 2900)]), 0.45), (0.61, whistle(0.24, [(0, 3000), (0.5, 2100), (1, 2400)], release=0.08), 0.45))


def frog():
    rib = voice(0.13, [(0, 190), (1, 240)], "e", size=0.95, tremolo=(42, 0.9), tilt=0.3, breath=0.05)
    bit = voice(0.17, [(0, 270), (1, 340)], [(0, "a"), (1, "e")], size=1.05, tremolo=(48, 0.85), tilt=0.3, breath=0.05)
    return again(2, 0.52, lambda i: line((0, rib, 0.75), (0.15, bit, 1.0)))


def dolphin():
    clicks = line(*[(0.028 * i * (1 - 0.015 * i), burst(0.008, 2500, 11000), 0.5) for i in range(16)])
    sing = whistle(0.5, [(0, 5200), (0.3, 8200), (0.6, 6100), (1, 8800)], warble=(9, 0.03), release=0.12)
    return line((0, splash(), 0.8), (0.4, clicks, 0.7), (0.82, sing, 0.6))


def pink_dolphin():
    chirps = again(3, 0.24, lambda i: whistle(0.16, [(0, 3300 + 300 * i), (0.5, 4900), (1, 3800)], overtone=0.3, release=0.05))
    return line((0, splash(), 0.7), (0.45, chirps, 0.7))


def otter():
    return again(4, 0.17, lambda i: voice(0.1, [(0, 1300), (0.5, 2000), (1, 1550)], "i", size=1.5, tilt=1.0, breath=0.08, attack=0.008, release=0.04))


def octopus():
    return line(*[(0.13 * i + rng.uniform(0, 0.05), whistle(0.09, [(0, f), (1, f * 2.1)], release=0.04), g)
                  for i, (f, g) in enumerate([(260, 1.0), (340, 0.8), (300, 0.9), (460, 0.6), (390, 0.7)])])


def crab():
    snap = lambda i: line((0, burst(0.02, 1500, 5500, 8), 1.0), (0, whistle(0.025, [(0, 2100), (1, 1500)], attack=0.001, release=0.02), 0.5))
    return line((0, again(2, 0.11, snap), 1.0), (0.36, again(3, 0.09, snap), 0.9))


def gull():
    return again(3, 0.44, lambda i: voice(0.36, [(0, 950), (0.25, 1450 - 60 * i), (1, 900)], [(0, "i"), (0.3, "a"), (1, "a")], size=1.7,
                                          rough=0.25, tilt=0.7, breath=0.08, attack=0.015, release=0.12))


def pelican():
    grunt = voice(0.3, [(0, 150), (0.3, 175), (1, 120)], "o", rough=0.9, tilt=0.3, breath=0.2)
    return line((0, grunt, 1.0), (0.42, burst(0.05, 350, 1900, 7), 0.8), (0.55, burst(0.05, 350, 1900, 7), 0.6))


def whale():
    song = voice(2.4, [(0, 170), (0.3, 300), (0.55, 235), (0.8, 390), (1, 250)], [(0, "u"), (0.5, "o"), (1, "u")], size=0.9,
                 vibrato=(3.5, 0.02), tilt=1.3, breath=0.02, attack=0.35, release=0.6)
    spout = burst(1.1, 500, 4200, 4)
    return line((0, spout, 0.5), (0.7, song, 1.0), (1.15, song, 0.3), (1.65, song, 0.14))


def bees():
    return voice(1.1, [(0, 190), (0.3, 225), (0.7, 205), (1, 235)], "e", tilt=0.7, tremolo=(27, 0.25), breath=0.04,
                 attack=0.3, release=0.4)


def swifts():
    scream = lambda i: whistle(0.42, [(0, 5200), (0.3, 6300), (1, 5000)], warble=(38, 0.05), attack=0.06, release=0.15)
    return again(4, 0.23, scream, 0.85)


def hawk():
    return voice(1.0, [(0, 1900), (0.12, 2650), (0.6, 2300), (1, 1650)], "i", size=1.5, rough=0.6, tilt=0.6, breath=0.3,
                 attack=0.02, release=0.35)


def splash():
    drops = [(0.2 + 0.07 * i, whistle(0.05, [(0, 700 + 160 * i), (1, 1500 + 160 * i)], release=0.03), 0.16) for i in range(5)]
    return line((0, burst(0.75, 350, 5200, 5.5), 1.0), (0.02, burst(0.3, 120, 700, 4), 0.7), *drops)


ANIMALS = [sheep, goat, deer, fox, squirrel, jay, owl, snowy_owl, raven, hare, seal, marmot, swifts, hawk, heron, dog, cat,
           duck, songbird, capybara, monkey, parrot, frog, dolphin, pink_dolphin, otter, octopus, crab, gull, pelican,
           whale, bees]


# --- People --------------------------------------------------------------------

BASE = 235  # the middle person's speaking pitch; the game moves it


def say(steps, size=1.18, **how):
    """Syllables run together: (vowel, seconds, pitch from, pitch to), with
    their onsets softened as by lips that never make a word."""
    parts, at = [], 0.0
    for v, s, a, b in steps:
        x = voice(s + 0.05, [(0, a * BASE * 0.97), (0.3, (a + b) / 2 * BASE), (1, b * BASE)],
                  [(0, "m"), (0.25, v), (0.8, v), (1, "m")], size=size,
                  **{"tilt": 0.9, "breath": 0.06, "attack": 0.025, "release": 0.06, **how})
        parts.append((at, x, rng.uniform(0.8, 1.0)))
        at += s
    return line(*parts)


def murmur():
    count = int(rng.integers(4, 7))
    tune = rng.uniform(0.92, 1.22, count + 1)
    tune[-1] = rng.choice([0.85, 1.3])  # ends falling, or up like a question
    return say([(rng.choice(list("aoeiu")), rng.uniform(0.09, 0.17), tune[i], tune[i + 1]) for i in range(count)])


def cheer():
    top = rng.uniform(1.75, 2.0)
    return voice(rng.uniform(0.6, 0.8), [(0, BASE * 1.2), (0.3, BASE * top), (0.75, BASE * top * 0.96), (1, BASE * 1.35)],
                 [(0, "i"), (0.18, "e"), (0.45, "a"), (1, "a")], size=1.2, tilt=0.65, breath=0.12, vibrato=(6, 0.012), attack=0.04, release=0.18)


def groan():
    return voice(rng.uniform(0.7, 0.85), [(0, BASE * 1.2), (0.25, BASE * 1.28), (1, BASE * 0.72)], [(0, "a"), (0.4, "o"), (1, "u")],
                 size=1.15, tilt=1.0, breath=0.12, attack=0.05, release=0.25)


def laugh():
    v = rng.choice(["a", "e", "i"])
    return again(5, 0.135, lambda i: voice(0.1, [(0, BASE * (1.65 - 0.09 * i)), (1, BASE * (1.35 - 0.08 * i))], v, size=1.2,
                 tilt=0.8, breath=0.25, attack=0.015, release=0.04), 0.88)


def hum():
    notes = [[1, 1.26, 1.5, 1.26], [1.5, 1.33, 1.26, 1], [1, 1.12, 1.26, 1.5]][int(rng.integers(3))]
    return line(*[(0.3 * i, voice(0.34, n * BASE, "m", size=1.1, tilt=1.2, breath=0.03, vibrato=(5, 0.01), attack=0.05, release=0.1), 0.9)
                  for i, n in enumerate(notes)])


def hello():
    return say([("e", 0.13, 1.1, 1.25), ("o", 0.3, 1.6, 1.15)], tilt=0.8)


def gasp():
    n = int(0.28 * SR)
    air = noise(n, 900, 3800) * np.linspace(0.2, 1, n) ** 2 * env(n, 0.05, 0.03)
    return line((0, air, 0.5), (0.3, voice(0.34, [(0, BASE * 1.6), (1, BASE * 1.25)], [(0, "o"), (1, "u")], size=1.2, breath=0.12, release=0.14), 0.9))


def snore():
    n = int(0.9 * SR)
    draw = noise(n, 180, 900) * (0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 31 * np.arange(n) / SR))) * np.linspace(0.3, 1, n) * env(n, 0.2, 0.12)
    return line((0, draw, 0.8), (1.05, whistle(0.5, [(0, 1050), (1, 780)], attack=0.12, release=0.25), 0.16), (1.05, noise(int(0.5 * SR), 500, 2500) * env(int(0.5 * SR), 0.1, 0.3), 0.14))


def grumble():
    return say([("u", 0.14, 0.8, 0.74), ("o", 0.12, 0.78, 0.72), ("u", 0.24, 0.76, 0.6)], size=1.05, rough=0.5)


def clap():
    return again(4, 0.36, lambda i: line((0, burst(0.05, 700, 2600, 9), 1.0), (0.004, burst(0.07, 250, 900, 8), 0.6)), 1.0)


PEOPLE = [murmur, cheer, groan, laugh, hum, hello, gasp, snore, grumble, clap]


# --- Files ---------------------------------------------------------------------

def finish(sig):
    sig = sig - sig.mean()
    w = min(SR // 5, len(sig))
    power = np.convolve(sig ** 2, np.ones(w) / w, "valid").max()
    sig = sig * min(LOUD / np.sqrt(power), 0.8 / np.abs(sig).max())
    sig = np.concatenate([sig, np.zeros(int(0.03 * SR))])
    k = SR // 200
    sig[-k:] = 0
    return sig.astype(np.float32)


def write(name, sig):
    import soundfile
    path = os.path.join(OUT, name + ".ogg")
    mark = "sound %08x" % zlib.crc32(np.round(sig * 32767).astype("<i2").tobytes())
    if os.path.exists(path):  # Ogg gets a random stream id: keep the old file if the sound is the same
        with soundfile.SoundFile(path) as old:
            if old.comment == mark:
                return
    with soundfile.SoundFile(path, "w", samplerate=SR, channels=1, format="OGG", subtype="VORBIS") as f:
        f.comment = mark
        f.write(sig)
    print(f"{name} {len(sig) / SR:.2f} s, peak {np.abs(sig).max():.2f}")


def main():
    global rng
    os.makedirs(OUT, exist_ok=True)
    jobs = [(f.__name__, f) for f in ANIMALS]
    jobs += [(f"person_{f.__name__}_{v}", f) for f in PEOPLE for v in "abc"]
    for name, make in jobs:
        if len(sys.argv) > 1 and name not in sys.argv[1:]:
            continue
        rng = np.random.default_rng(zlib.crc32(name.encode()))
        write(name, finish(make()))


if __name__ == "__main__":
    main()
