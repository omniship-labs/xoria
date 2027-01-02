"""The sounds of the drone going under the cove's water and coming up again, made
by code alone: no samples, so there is nothing to credit.

A splash is a slap of low noise, a hiss of spray that dies away, and a few dozen
bubbles, each a short tone that rises as the bubble shrinks (as real ones do).

    python art/audio/sfx/make_splash.py   # writes assets/audio/ui/splash_*.ogg

Needs numpy, scipy and ffmpeg.
"""
import os
import subprocess

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "assets", "audio", "ui"))


def band(sig, lo, hi):
    return sosfilt(butter(2, [lo, hi], "bandpass", fs=SR, output="sos"), sig)


def noise(rng, seconds, lo, hi, attack, dies):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    left = band(rng.standard_normal(n), lo, hi)
    right = band(rng.standard_normal(n), lo, hi)
    shape = np.minimum(t / attack, 1.0) * np.exp(-t / dies)
    return np.stack([left, right], 1) * shape[:, None]


def bubbles(rng, seconds, count, lo, hi, first, spread):
    n = int(seconds * SR)
    out = np.zeros((n, 2))
    for _ in range(count):
        start = first + rng.exponential(spread)
        pitch = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        long = rng.uniform(0.02, 0.07) * (600 / pitch) ** 0.4
        t = np.arange(int(long * 6 * SR)) / SR
        rises = pitch * (1 + rng.uniform(0.5, 2.5) * t)
        tone = np.sin(2 * np.pi * np.cumsum(rises) / SR) * np.exp(-t / long) * np.minimum(t / 0.002, 1)
        at = int(start * SR)
        end = min(at + len(tone), n)
        if end <= at:
            continue
        side = rng.uniform(0.2, 0.8)
        gain = rng.uniform(0.2, 1.0) * (600 / pitch) ** 0.3
        out[at:end] += tone[: end - at, None] * np.array([1 - side, side]) * gain
    return out


def write(name, sig, peak):
    fade = int(0.25 * SR)
    sig[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 2
    sig = sig / np.abs(sig).max() * peak
    pcm = (sig * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", "-fflags", "+bitexact", "-flags:a", "+bitexact",
                    os.path.join(OUT, name)], input=pcm, check=True)


def main():
    # In: a deep plunge, then bubbles streaming past. Heard through the muffling.
    rng = np.random.default_rng(24)
    into = 1.6 * noise(rng, 2.6, 60, 420, 0.006, 0.16)
    into += 0.8 * noise(rng, 2.6, 500, 3800, 0.01, 0.14)
    into += 0.25 * noise(rng, 2.6, 120, 700, 0.15, 0.7)
    into += 0.5 * bubbles(rng, 2.6, 90, 180, 900, 0.05, 0.45)
    write("splash_in.ogg", into, 0.75)
    # Out: a bright burst, spray raining back and the last drops.
    rng = np.random.default_rng(25)
    out = 0.9 * noise(rng, 2.0, 120, 700, 0.02, 0.12)
    out += 1.0 * noise(rng, 2.0, 900, 7000, 0.03, 0.22)
    out += 0.3 * noise(rng, 2.0, 2500, 9000, 0.1, 0.45)
    out += 0.3 * bubbles(rng, 2.0, 40, 700, 2600, 0.12, 0.4)
    write("splash_out.ogg", out, 0.65)


if __name__ == "__main__":
    main()
