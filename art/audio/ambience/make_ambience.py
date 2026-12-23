"""Ambient loops for the nine lands, made by code.

Wind, water, birds, insects and the rest are synthesised here; a few knocks,
chimes and creaks use the CC0 samples from render_samples.py. Each loop is
72 seconds, stereo, and seamless: its tail is crossfaded into its start.

    python art/audio/ambience/make_ambience.py [land ...]
    # writes assets/audio/<land>/<key>_ambient.ogg
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "art", "audio", "main-theme", "sheet"))
import render_samples as rs  # noqa: E402

SR = rs.SR
LOOP = 72.0
TAIL = 4.0  # crossfaded into the start
N = int((LOOP + TAIL) * SR)
T = np.arange(N) / SR
rng = np.random.default_rng(0)


# ------------------------------------------------------------ noise beds

def band(lo, hi, tilt=0.5):
    """Noise between lo and hi Hz; tilt 0.5 is pinkish, 0 white."""
    X = np.fft.rfft(rng.standard_normal(N))
    f = np.fft.rfftfreq(N, 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) / np.maximum(f, 20) ** tilt
    x = np.fft.irfft(X * g, N)
    return (x / x.std()).astype(np.float32)


def slow(rate, lo, hi, power=1.0):
    """A smooth random curve moving `rate` times a second between lo and hi."""
    k = max(4, int((LOOP + TAIL) * rate) + 4)
    pts = rng.random(k) ** power
    u = np.linspace(0, k - 1.001, N)
    i = u.astype(int)
    e = 0.5 - 0.5 * np.cos(np.pi * (u - i))  # ease from each point to the next
    y = pts[i] * (1 - e) + pts[i + 1] * e
    return (lo + (hi - lo) * y).astype(np.float32)


def wind(strength=1.0, tone=500, gust=0.15):
    return 0.05 * strength * (band(80, tone) * slow(gust, 0.3, 1.0) + 0.35 * band(tone, tone * 5) * slow(gust, 0.0, 1.0, 2))


def stream(level=1.0):
    """A small stream: bright noise broken into quick babble."""
    babble = slow(18, 0.4, 1.0) * slow(7, 0.6, 1.0)
    return 0.03 * level * (band(700, 5000, 0.2) * babble + 0.5 * band(200, 900) * slow(5, 0.5, 1.0))


def waterfall(level=1.0):
    return 0.05 * level * (band(80, 7000, 0.45) + 0.4 * band(40, 250) * slow(0.4, 0.6, 1.0))


def waves(level=1.0, period=7.0):
    """Small waves lapping: noise swells with a hiss of foam as each one breaks."""
    env = np.zeros(N, np.float32)
    foam = np.zeros(N, np.float32)
    t = 0.0
    while t < LOOP + TAIL:
        d = period * rng.uniform(0.7, 1.3)
        a = np.arange(int(d * SR)) / (d * SR)
        s = int(t * SR)
        e = min(N, s + len(a))
        env[s:e] += np.sin(np.pi * a[: e - s]) ** 3
        foam[s:e] += np.clip(np.sin(np.pi * np.clip(a[: e - s] * 1.6 - 0.5, 0, 1)), 0, 1) ** 4
        t += d * 0.8
    return 0.06 * level * (band(60, 900) * (0.25 + env) + 0.3 * band(1500, 9000, 0.1) * foam)


# ------------------------------------------------------------ events

def lay(sig, x, at, gain=1.0, pan=0.0):
    """Add a sound at a time; gain is its peak level, whatever level it was made or recorded at."""
    x = x / (np.abs(x).max() + 1e-9)
    s = int(at * SR)
    if s >= N:
        return
    e = min(N, s + len(x))
    sig[0, s:e] += x[: e - s] * gain * np.sqrt((1 - pan) / 2) * 1.414
    sig[1, s:e] += x[: e - s] * gain * np.sqrt((1 + pan) / 2) * 1.414


def times(mean_gap, jitter=0.6):
    t, out = rng.uniform(0, mean_gap), []
    while t < LOOP + TAIL:
        out.append(t)
        t += mean_gap * rng.uniform(1 - jitter, 1 + jitter)
    return out


def tone(freq, dur, amp_env, harmonics=(1.0,)):
    n = int(dur * SR)
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(freq, (n,)) if np.ndim(freq) == 0 else freq[:n]) / SR
    x = sum(a * np.sin(h * ph) for h, a in enumerate(harmonics, 1))
    return (x * amp_env[:n]).astype(np.float32)


def sweep(f0, f1, dur, curve=1.0):
    a = np.linspace(0, 1, int(dur * SR)) ** curve
    return f0 * (f1 / f0) ** a


def bell_env(n, attack=0.2):
    a = np.linspace(0, 1, n)
    return np.minimum(a / attack, 1) * np.maximum(1 - a, 0) ** 1.5


def chirps(base=3200, spread=600, count=(3, 7), quick=0.07):
    """A little birdsong phrase: a few whistled notes that slide."""
    out, t = [], 0.0
    parts = []
    for _ in range(rng.integers(*count)):
        d = quick * rng.uniform(0.7, 1.8)
        f = base + rng.uniform(-spread, spread)
        n = int(d * SR)
        parts.append((t, tone(sweep(f, f * rng.uniform(0.8, 1.3), d), d, bell_env(n), (1, 0.15))))
        t += d + rng.uniform(0.02, 0.09)
    y = np.zeros(int((t + 0.2) * SR), np.float32)
    for at, p in parts:
        s = int(at * SR)
        y[s:s + len(p)] += p
    return y


def far(x, cutoff=1800):
    """Muffled by distance."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(X / (1 + (f / cutoff) ** 2), len(x)).astype(np.float32)


def frog():
    y = np.zeros(int(0.5 * SR), np.float32)
    for k, at in enumerate((0.0, 0.16)):
        d = 0.12
        n = int(d * SR)
        buzz = np.sign(np.sin(2 * np.pi * (28 + 4 * k) * np.arange(n) / SR)) * 0.5 + 0.5
        p = tone(rng.uniform(320, 480) * (1 + 0.15 * k), d, bell_env(n) * buzz, (1, 0.6, 0.3))
        y[int(at * SR):int(at * SR) + n] += p
    return y


def gull():
    d = rng.uniform(0.5, 0.9)
    n = int(d * SR)
    f = sweep(rng.uniform(1100, 1400), rng.uniform(750, 900), d, 0.6)
    f = f * (1 + 0.03 * np.sin(2 * np.pi * 9 * np.arange(n) / SR))
    return tone(f, d, bell_env(n, 0.1), (1, 0.7, 0.5, 0.3)) * 0.6


def swift():
    d = rng.uniform(0.25, 0.5)
    n = int(d * SR)
    f = sweep(5200, 6800, d) * (1 + 0.05 * np.sign(np.sin(2 * np.pi * 55 * np.arange(n) / SR)))
    return tone(f, d, bell_env(n, 0.3)) * 0.4


def creak(low=180, high=420, dur=(0.6, 1.4)):
    """Wood or metal under strain: a stick-slip rasp that rises and falls."""
    d = rng.uniform(*dur)
    n = int(d * SR)
    rate = sweep(rng.uniform(18, 30), rng.uniform(35, 60), d)
    ticks = (np.diff(np.floor(np.cumsum(rate) / SR), prepend=0) > 0).astype(np.float32)
    f = rng.uniform(low, high)
    ring = np.exp(-np.arange(int(0.02 * SR)) / SR * 220) * np.sin(2 * np.pi * f * np.arange(int(0.02 * SR)) / SR)
    return (np.convolve(ticks, ring)[:n] * np.hanning(n)).astype(np.float32)


def drip():
    d = 0.09
    n = int(d * SR)
    return tone(sweep(rng.uniform(900, 1500), rng.uniform(1800, 2600), d, 2), d, bell_env(n, 0.05)) * 0.6


def bee(dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 210 + 15 * np.sin(2 * np.pi * 0.7 * t) + 6 * np.sin(2 * np.pi * 11 * t)
    x = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.4 + 0.6 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    return far((x * np.hanning(n)).astype(np.float32), 1500)


def murmur(dur):
    """Far-off voices with no words: two formant bands moving at talking speed."""
    n = int(dur * SR)
    x = np.zeros(n, np.float32)
    for _ in range(3):
        syl = np.interp(np.arange(n) / SR, np.linspace(0, dur, int(dur * 5) + 2), rng.random(int(dur * 5) + 2))
        f0 = rng.uniform(110, 210)
        pulse = np.sign(np.sin(2 * np.pi * f0 * np.arange(n) / SR + 0.8 * np.sin(2 * np.pi * 1.3 * np.arange(n) / SR)))
        x += far((pulse * syl ** 2).astype(np.float32), rng.uniform(500, 900))
    return x * np.hanning(n)


# ------------------------------------------------------------ lands

def H(name):
    return rs.H[name]()


def pine_wood(sig):
    sig += np.stack([wind(1.1, 450), wind(1.1, 450)])
    st = stream(0.5)
    sig += np.stack([st * 0.6, st * 1.0])
    for t in times(9):
        lay(sig, far(chirps(3600, 700), 5000), t, 0.04, rng.uniform(-0.8, 0.8))
    knock = H("woodblock")
    for t in times(19):  # a woodpecker far off: a quick drum roll
        pan = rng.uniform(-0.7, 0.7)
        for k in range(int(rng.integers(8, 14))):
            lay(sig, far(knock.render(60), 1200), t + k * 0.055, 0.12, pan)


def snowy_ridge(sig):
    sig += np.stack([wind(0.9, 700, 0.1), wind(0.9, 700, 0.1)])
    for ch in range(2):  # snow sifting: the softest high hiss
        sig[ch] += 0.012 * band(5000, 14000, 0.0) * slow(0.3, 0.1, 1.0, 2)
    chime = rs.S["glock"]()
    for t in times(14):  # ice ticking now and then
        lay(sig, chime.render(int(rng.choice([96, 98, 103, 108])), 30, 0.3), t, 0.06, rng.uniform(-0.8, 0.8))


def cliff_falls(sig):
    sig += np.stack([waterfall(1.0), waterfall(1.0)])
    sig += np.stack([wind(0.5, 900), wind(0.5, 900)])
    for t in times(5):  # swifts passing, high and quick
        lay(sig, swift(), t, 0.07, rng.uniform(-0.9, 0.9))


def rust_wastes(sig):
    sig += np.stack([wind(1.2, 350, 0.08), wind(1.2, 350, 0.08)])
    rumble = band(30, 110) * slow(0.1, 0.3, 1.0)
    hum = tone(52 + 0 * T, len(T) / SR, slow(0.15, 0.2, 1.0), (1, 0.5, 0.25))
    sig += 0.03 * rumble + 0.02 * hum  # engines far off
    for t in times(8):
        lay(sig, far(creak(260, 700), 2500), t, 0.06, rng.uniform(-0.8, 0.8))
    clank = H("anvil")
    for t in times(22):
        lay(sig, far(clank.render(50), 1500), t, 0.09, rng.uniform(-0.8, 0.8))


def village_green(sig):
    st = stream(0.35)
    sig += np.stack([st, st[::-1]])
    sig += np.stack([wind(0.4, 600), wind(0.4, 600)])
    for t in times(4.5):
        lay(sig, chirps(4000, 900), t, 0.05, rng.uniform(-0.8, 0.8))
    for t in times(13):
        lay(sig, murmur(rng.uniform(2, 5)), t, 0.07, rng.uniform(-0.6, 0.6))
    knock = H("woodblock")
    for t in np.arange(0.0, LOOP + TAIL, 1.5):  # the mill wheel turning, a soft paced knock
        lay(sig, far(knock.render(40), 700), t, 0.07, -0.4)


def pirate_cove(sig):
    sig += np.stack([waves(1.0), waves(1.0, 6.3)])
    sig += np.stack([wind(0.5, 500), wind(0.5, 500)])
    for t in times(6):
        lay(sig, creak(140, 300), t, 0.16, rng.uniform(-0.6, 0.6))
    for t in times(11):
        pan = rng.uniform(-0.8, 0.8)
        for k in range(int(rng.integers(1, 4))):
            lay(sig, far(gull(), 4000), t + k * 0.7, 0.05, pan)


def blossom_hills(sig):
    sig += np.stack([wind(0.6, 700, 0.1), wind(0.6, 700, 0.1)])
    st = stream(0.3)
    sig += np.stack([st, st * 0.6])
    for t in times(9):
        lay(sig, bee(rng.uniform(2.5, 5)), t, 0.03, rng.uniform(-0.9, 0.9))
    for t in times(12):
        lay(sig, chirps(4400, 600, (2, 5)), t, 0.04, rng.uniform(-0.8, 0.8))
    chimes = H("chimes")
    glock = rs.S["glock"]()
    for t in times(16):  # lantern chimes in the breeze, in the five-note scale
        lay(sig, chimes.render(40), t, 0.05, 0.3)
        for k in range(int(rng.integers(2, 5))):
            lay(sig, glock.render(int(rng.choice([84, 86, 88, 91, 93])), 35, 0.5), t + rng.uniform(0, 1.5), 0.05, rng.uniform(-0.5, 0.5))


def jungle_falls(sig):
    wf = waterfall(0.55)
    sig += np.stack([wf, wf[::-1]])
    for t in times(1.3):
        lay(sig, drip(), t, 0.06, rng.uniform(-0.9, 0.9))
    for t in times(2.2):
        lay(sig, frog(), t, 0.11, rng.uniform(-0.9, 0.9))
    for t in times(5):
        lay(sig, chirps(2200, 900, (2, 6), 0.14), t, 0.05, rng.uniform(-0.8, 0.8))
    cr = np.zeros(int(1.0 * SR), np.float32)
    for k in range(8):
        c = rs.cricket(80)
        cr[int(k * 0.11 * SR):int(k * 0.11 * SR) + len(c)] += c
    for t in times(3):
        lay(sig, cr, t, 0.03, rng.uniform(-0.9, 0.9))


def standing_stones(sig):
    hum = tone(55 + 0 * T, len(T) / SR, slow(0.1, 0.5, 1.0), (1, 0.5, 0.3)) + tone(55.3 + 0 * T, len(T) / SR, slow(0.12, 0.3, 1.0), (1, 0.4))
    sig += 0.025 * hum
    sig += np.stack([wind(0.4, 300, 0.07), wind(0.4, 300, 0.07)])
    cr = np.zeros(int(0.7 * SR), np.float32)
    for k in range(6):
        c = rs.cricket(70)
        cr[int(k * 0.1 * SR):int(k * 0.1 * SR) + len(c)] += c
    for side in (-0.8, 0.8):  # night insects answering each other
        for t in times(1.9, 0.3):
            lay(sig, cr, t + (0.9 if side > 0 else 0), 0.012, side)
    for t in times(17):  # now and then a low bubble, for the witchy music
        lay(sig, rs.bubble(60), t, 0.03, rng.uniform(-0.6, 0.6))


KEYS = {"pine_wood": "pine", "snowy_ridge": "snow", "cliff_falls": "cliff", "rust_wastes": "rust", "village_green": "village",
        "pirate_cove": "cove", "blossom_hills": "blossom", "jungle_falls": "jungle", "standing_stones": "stones"}


def main():
    global rng
    import soundfile
    import zlib
    for land in sys.argv[1:] or KEYS:
        rng = np.random.default_rng(zlib.crc32(land.encode()))
        rs.rng = np.random.default_rng(zlib.crc32(land.encode()) + 1)
        sig = np.zeros((2, N), np.float32)
        globals()[land](sig)
        n, x = int(LOOP * SR), int(TAIL * SR)
        out = sig[:, :n].copy()
        a = np.linspace(0, np.pi / 2, x)
        out[:, :x] = out[:, :x] * np.sin(a) + sig[:, n:n + x] * np.cos(a)  # the tail runs on into the start
        out *= 0.08 / np.sqrt((out ** 2).mean())  # quiet bed, about -22 dBFS RMS
        out *= min(1.0, 0.9 / np.abs(out).max())
        path = os.path.join(REPO, "assets", "audio", land, f"{KEYS[land]}_ambient.ogg")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        pcm = out.T.astype(np.float32)
        mark = "sound %08x" % zlib.crc32(np.round(pcm * 32767).astype("<i2").tobytes())
        if os.path.exists(path):  # Ogg gets a random stream id: keep the old file if the sound is the same
            with soundfile.SoundFile(path) as old:
                if old.comment == mark:
                    print(land, "unchanged", flush=True)
                    continue
        with soundfile.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS") as f:
            f.comment = mark
            for i in range(0, len(pcm), SR):  # a second at a time: one long Vorbis write crashes libsndfile
                f.write(pcm[i:i + SR])
        print(land, "ok, seam step %.4f" % abs(float(out[0, -1] - out[0, 0])), flush=True)


if __name__ == "__main__":
    main()
