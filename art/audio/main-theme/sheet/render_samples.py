"""Render each land's MIDI with open (CC0) instrument samples.

Samples come from VCSL and VSCO 2 Community Edition (Versilian Studios, CC0)
and, where present, FreePats (CC0). A few sounds no CC0 library has (choir,
wind, crickets, a glassy pad, a cauldron) are synthesised here.

    python render_samples.py [land ...]      # default: all nine
    XORIA_SAMPLES=~/dev/_git/omniship-labs/tools/samples (default)

Writes sheet/rendered/<land>.wav (48 kHz stereo, two loops plus a tail).
"""
import glob
import os
import re
import sys
import wave

import numpy as np
import pretty_midi as pm

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.expanduser(os.environ.get("XORIA_SAMPLES", "~/dev/_git/omniship-labs/tools/samples"))
SR = 48000
LOOP_S = 48 * 60 / 84  # 16 bars of 3 beats at 84 bpm
LOOPS = 2
rng = np.random.default_rng(7)

# ---------------------------------------------------------------- samples

def read_wav(path):
    if path.endswith(".flac"):
        import soundfile
        a, sr = soundfile.read(path, dtype="float32", always_2d=True)
        return a.mean(axis=1), sr
    with wave.open(path) as w:
        ch, sw, sr, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if sw == 3:
        b = np.frombuffer(raw, np.uint8).reshape(-1, 3)
        a = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
        a = np.where(a >= 1 << 23, a - (1 << 24), a) / float(1 << 23)
    elif sw == 2:
        a = np.frombuffer(raw, np.int16) / 32768.0
    elif sw == 4:
        a = np.frombuffer(raw, np.int32) / float(1 << 31)
    else:
        a = (np.frombuffer(raw, np.uint8) - 128) / 128.0
    a = a.reshape(-1, ch).mean(axis=1).astype(np.float32)
    return a, sr


NOTE_RE = re.compile(r"(?:^|[_\s-])([A-Ga-g])([#b]?)(-?\d)(?=[_\s.-]|$)")
PC = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def parse_note(name):
    m = list(NOTE_RE.finditer(name))
    if not m:
        return None
    m = m[-1]
    return PC[m.group(1).lower()] + {"#": 1, "b": -1, "": 0}[m.group(2)] + 12 * (int(m.group(3)) + 1)


def sfz_regions(path):
    """(key centre, sample path) for each region of a simple SFZ file."""
    base, out, group, region = os.path.dirname(path), [], {}, None
    def flush():
        if region is not None and "sample" in region:
            k = region.get("pitch_keycenter", region.get("key"))
            if k is not None:
                out.append((int(k), os.path.join(base, region["sample"].replace("\\", "/"))))
    for line in open(path, errors="ignore"):
        line = line.split("//")[0].strip()
        for tok in re.split(r"(<\w+>)", line):
            tok = tok.strip()
            if tok in ("<group>", "<region>"):
                flush()
                if tok == "<group>":
                    group, region = {}, None
                else:
                    region = dict(group)
            elif "=" in tok:
                for k, v in re.findall(r"(\w+)=(\S+(?: (?!\w+=)\S+)*)", tok):
                    (region if region is not None else group)[k] = v
    flush()
    return out


def f0(a, sr):
    """Rough pitch of a sample's steady part, by autocorrelation."""
    s = a[int(0.08 * sr): int(0.08 * sr) + 4096]
    if len(s) < 2048:
        s = a[:4096]
    s = s - s.mean()
    c = np.fft.irfft(np.abs(np.fft.rfft(s, 8192)) ** 2)[:2000]
    neg = np.nonzero(c[1:] < 0)[0]  # skip the lobe round lag 0, then take the strongest repeat
    lo = int(neg[0]) + 1 if len(neg) else int(sr / 2000)
    k = lo + int(np.argmax(c[lo:]))
    return 69 + 12 * np.log2(sr / k / 440) if k else None


class Sampler:
    """Pitched instrument from a folder of WAVs named with their notes."""

    def __init__(self, folder, filt="", avoid=(), gain=1.0, release=0.25, octave=None, hold=False, sfz=None):
        root = os.path.join(LIB, folder)
        files = [f for f in glob.glob(root + "/**/*.*", recursive=True) if f.endswith((".wav", ".flac"))
                 and filt.lower() in f.lower() and not any(x.lower() in f.lower() for x in avoid)]
        self.map = {}
        if sfz:  # take each sample's note from the instrument's SFZ map
            for n, f in sfz_regions(os.path.join(root, sfz)):
                if f in files:
                    self.map.setdefault(n, []).append(f)
            octave = 0 if octave is None else octave
        else:
            for f in sorted(files):
                n = parse_note(os.path.splitext(os.path.basename(f))[0])
                if n is not None:
                    self.map.setdefault(n, []).append(f)
        if not self.map:
            raise SystemExit(f"no samples in {root} ({filt})")
        self.gain, self.release, self.hold = gain, release, hold
        self.cache = {}
        if octave is None:  # libraries disagree on octave numbering: measure one sample
            mid = sorted(self.map)[len(self.map) // 2]
            a, sr = self.load(self.map[mid][0])
            p = f0(a, sr)
            octave = 12 * round((p - mid) / 12) if p else 0
            octave = octave if abs(octave) <= 12 else 0  # a harmonic fooled the estimate
        self.shift = octave

    def load(self, f):
        if f not in self.cache:
            self.cache[f] = read_wav(f)
        return self.cache[f]

    def render(self, pitch, vel, dur):
        roots = np.array(sorted(self.map))
        r = int(roots[np.argmin(np.abs(roots + self.shift - pitch))])
        opts = self.map[r]
        a, sr = self.load(opts[rng.integers(len(opts))])
        ratio = 2 ** ((pitch - r - self.shift) / 12) * sr / SR
        n = int(min(len(a) / ratio, (dur + self.release) * SR)) if not self.hold else int(len(a) / ratio)
        x = np.interp(np.arange(n) * ratio, np.arange(len(a)), a).astype(np.float32)
        x = x[np.argmax(np.abs(x) > 1e-3):]  # trim leading silence
        rel = int(self.release * SR)
        end = int(dur * SR)
        if not self.hold and len(x) > end:
            x = x[: end + rel]
            t = len(x) - end
            if t > 0:
                x[end:] *= np.linspace(1, 0, t) ** 2
        return x * self.gain * (vel / 100) ** 1.5


class Hits:
    """Unpitched one-shots, picked round-robin."""

    def __init__(self, folder, filt="", gain=1.0, pitch=0):
        root = os.path.join(LIB, folder)
        self.files = sorted(f for f in glob.glob(root + "/**/*.wav", recursive=True) if filt.lower() in f.lower())
        if not self.files:
            raise SystemExit(f"no hits in {root} ({filt})")
        self.gain, self.pitch, self.i, self.cache = gain, pitch, 0, {}

    def render(self, vel):
        f = self.files[self.i % len(self.files)]
        self.i += 1
        if f not in self.cache:
            a, sr = read_wav(f)
            ratio = 2 ** (self.pitch / 12) * sr / SR
            self.cache[f] = np.interp(np.arange(int(len(a) / ratio)) * ratio, np.arange(len(a)), a).astype(np.float32)
        return self.cache[f] * self.gain * (vel / 100) ** 1.5


# ---------------------------------------------------------------- synths

def hz(p):
    return 440 * 2 ** ((p - 69) / 12)


def env(n, a, r):
    e = np.ones(n, np.float32)
    na, nr = min(int(a * SR), n), min(int(r * SR), n)
    e[:na] = np.linspace(0, 1, na)
    if nr:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


class Choir:
    """Soft 'ooh': a few detuned voices through two vowel formants."""

    def render(self, pitch, vel, dur):
        n = int((dur + 0.6) * SR)
        t = np.arange(n) / SR
        x = np.zeros(n, np.float32)
        for d in (-0.12, 0.0, 0.1):
            ph = 2 * np.pi * hz(pitch + d) * t + 0.3 * np.sin(2 * np.pi * 5.1 * t)
            for h in range(1, 12):
                fq = hz(pitch) * h
                amp = np.exp(-((fq - 400) / 180) ** 2) + 0.5 * np.exp(-((fq - 800) / 250) ** 2) + 0.05
                x += amp / h * np.sin(h * ph)
        return 0.05 * x * env(n, 0.35, 0.6) * (vel / 100)


class GlassPad:
    """Slow, airy pad of soft sines with a shimmer."""

    def render(self, pitch, vel, dur):
        n = int((dur + 1.2) * SR)
        t = np.arange(n) / SR
        x = sum(np.sin(2 * np.pi * hz(pitch) * m * t + rng.random() * 6) * g
                for m, g in ((1, 1), (2.003, 0.35), (3.0, 0.12), (0.5, 0.3)))
        x *= 1 + 0.25 * np.sin(2 * np.pi * 0.3 * t)
        return 0.06 * x.astype(np.float32) * env(n, 0.8, 1.2) * (vel / 100)


def coloured_noise(n, lo, hi):
    X = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    X *= ((f > lo) & (f < hi)) * (1 / np.maximum(f, 20)) ** 0.5
    x = np.fft.irfft(X, n)
    return (x / (np.abs(x).max() + 1e-9)).astype(np.float32)


class Wind:
    """A gust: band-passed noise whose band and level swell and fall."""

    def render(self, pitch, vel, dur):
        n = int((dur + 1.5) * SR)
        lo, hi = coloured_noise(n, 150, 900), coloured_noise(n, 600, 3000)
        sweep = np.sin(np.linspace(0, np.pi, n)) ** 2
        return 0.5 * (lo * (1 - 0.5 * sweep) + hi * 0.6 * sweep) * env(n, dur * 0.5, 1.4) * (vel / 100)


def cricket(vel):
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 4300 * t) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 70 * t)))
    return (0.25 * x * env(n, 0.005, 0.03) * (vel / 100)).astype(np.float32)


def bubble(vel):
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    fq = 300 + 900 * t / t[-1] + rng.random() * 200
    x = np.sin(2 * np.pi * np.cumsum(fq) / SR) * np.exp(-t * 22)
    return (0.4 * x * (vel / 100)).astype(np.float32)


class Distorted:
    """Fallback overdriven guitar: a decaying saw-like tone through a soft clipper."""

    def render(self, pitch, vel, dur):
        n = int((dur + 0.15) * SR)
        t = np.arange(n) / SR
        out = sum(np.sin(2 * np.pi * hz(pitch) * h * t) / h * np.exp(-t * (2 + h)) for h in range(1, 9))
        x = np.tanh(out * 8) * env(n, 0.003, 0.12)
        return 0.18 * x * (vel / 100)


class Synth:
    def __init__(self, fn):
        self.fn = fn

    def render(self, vel):
        return self.fn(vel)


# ---------------------------------------------------------------- instruments

VSCO, VCSL, FP = "VSCO-2-CE", "VCSL", "freepats"


def guitar_lead():
    d = os.path.join(LIB, FP, "electric-guitar-FSBS-dist1")
    return Sampler(f"{FP}/electric-guitar-FSBS-dist1", "bridge", avoid=("soft",), gain=0.8, release=0.15, octave=0) if os.path.isdir(d) else Distorted()


def guitar_rhythm():
    d = os.path.join(LIB, FP, "electric-guitar-FSBS-dist2")
    return Sampler(f"{FP}/electric-guitar-FSBS-dist2", "bridge", gain=0.6, release=0.08, octave=0) if os.path.isdir(d) else Distorted()


def electric_bass():
    d = os.path.join(LIB, FP, "electric-bass-YR")
    return Sampler(f"{FP}/electric-bass-YR", "finger", gain=1.2, sfz="FingerBassYR 20190930.sfz") if os.path.isdir(d) else Sampler(f"{VSCO}/Strings/Solo Contrabass", "Pizz", gain=1.4)


S = {
    "flute": lambda: Sampler(f"{VSCO}/Woodwinds/Flute", "susNV", gain=0.9, release=0.3, octave=12),
    "flute_vib": lambda: Sampler(f"{VSCO}/Woodwinds/Flute", "susvib", gain=0.9, release=0.3, octave=12),
    "piccolo": lambda: Sampler(f"{VSCO}/Woodwinds/Piccolo", "Stac", gain=0.6, release=0.1),
    "recorder": lambda: Sampler(f"{VCSL}/Aerophones/Edge-blown Aerophones/Baroque Soprano Recorder", "Sustain", gain=0.8),
    "alto_recorder": lambda: Sampler(f"{VCSL}/Aerophones/Edge-blown Aerophones/Baroque Alto Recorder", "Sustain", gain=0.9, release=0.35),
    "ocarina": lambda: Sampler(f"{VCSL}/Aerophones/Edge-blown Aerophones/Ocarina, Typical", "Sustain", gain=0.9, release=0.35),
    "harmonica": lambda: Sampler(f"{VCSL}/Aerophones/Free Aerophones/Harmonica-Hohner-Super64", "Sus", gain=0.6, release=0.15),
    "violin": lambda: Sampler(f"{VSCO}/Strings/Solo Violin", "Arco", gain=0.8, release=0.35, octave=0),
    "violin_spic": lambda: Sampler(f"{VSCO}/Strings/Solo Violin", "spic", gain=0.7, release=0.12, octave=0),
    "violins": lambda: Sampler(f"{VSCO}/Strings/Violin Section", "susVib", gain=0.6, release=0.6, octave=12),
    "violins_pizz": lambda: Sampler(f"{VSCO}/Strings/Violin Section", "Pizz", gain=0.9, release=0.1, octave=12),
    "cellos": lambda: Sampler(f"{VSCO}/Strings/Cello Section", "susvib", gain=0.7, release=0.5, octave=12),
    "contrabass_pizz": lambda: Sampler(f"{VSCO}/Strings/Solo Contrabass", "Pizz", gain=1.4, release=0.15, octave=12),
    "tuba": lambda: Sampler(f"{VSCO}/Brass/Tuba", "stac", gain=0.8, release=0.1),
    "harp": lambda: Sampler(f"{VSCO}/Strings/Harp", gain=0.9, release=0.8),
    "folk_harp": lambda: Sampler(f"{VCSL}/Chordophones/Composite Chordophones/Folk Harp", gain=0.8, release=0.6),
    "strumstick": lambda: Sampler(f"{VCSL}/Chordophones/Composite Chordophones/Strumstick", gain=0.8, release=0.3),
    "koto": lambda: Sampler(f"{VCSL}/Chordophones/Zithers/Dan Tranh/Normal", gain=0.9, release=0.6),
    "marimba": lambda: Sampler(f"{VCSL}/Idiophones/Struck Idiophones/Marimba", gain=0.9, release=0.5),
    "vibes": lambda: Sampler(f"{VCSL}/Idiophones/Struck Idiophones/Vibraphone", gain=0.6, release=1.2),
    "glock": lambda: Sampler(f"{VCSL}/Idiophones/Struck Idiophones/Glockenspiel", gain=0.5, release=1.0, octave=0),
    "kalimba": lambda: Sampler(f"{VCSL}/Idiophones/Plucked Idiophones/Kalimba, Kenya", gain=0.9, release=0.6),
    "trumpet": lambda: Sampler(f"{VSCO}/Brass/Trumpet", "/sus/", gain=0.7, release=0.2),
    "horn": lambda: Sampler(f"{VSCO}/Brass/F Horn", "/stac/", gain=0.7, release=0.2),
    "choir": Choir, "glass_pad": GlassPad, "wind": Wind,
    "guitar_lead": guitar_lead, "guitar_rhythm": guitar_rhythm, "electric_bass": electric_bass,
}

ST = f"{VCSL}/Idiophones/Struck Idiophones"
MB = f"{VCSL}/Membranophones/Struck Membranophones"
H = {
    "kick": lambda: Hits(f"{MB}/Bass Drum 1", gain=1.2),
    "snare": lambda: Hits(f"{MB}/Snare Drum, Modern 1", gain=0.8),
    "hat": lambda: Hits(f"{ST}/Hi-Hat Cymbal", "Close_", gain=0.4),
    "crash": lambda: Hits(f"{ST}/Suspended Cymbal 1", gain=0.5),
    "clap": lambda: Hits(f"{ST}/Claps", gain=0.7),
    "cowbell": lambda: Hits(f"{ST}/Cowbells", gain=0.5),
    "anvil": lambda: Hits(f"{ST}/Anvil", gain=0.45),
    "brake": lambda: Hits(f"{ST}/Brake Drum", gain=0.45),
    "frame": lambda: Hits(f"{MB}/Frame Drum", gain=1.0),
    "bongo": lambda: Hits(f"{MB}/Bongos", gain=0.8),
    "conga": lambda: Hits(f"{MB}/Conga", gain=0.8),
    "cajon": lambda: Hits(f"{ST}/Cajon", gain=0.9),
    "shaker": lambda: Hits(f"{ST}/Shaker, Small", gain=0.5),
    "rainstick": lambda: Hits(f"{VCSL}/Membranophones/Other Membranophones/Ocean Drum", gain=0.35),
    "woodblock": lambda: Hits(f"{ST}/Woodblock", gain=0.6),
    "triangle": lambda: Hits(f"{ST}/Triangles", gain=0.4),
    "chimes": lambda: Hits(f"{ST}/Mark Trees", gain=0.35),
    "bell": lambda: Hits(f"{ST}/Hand Bells, Nepalese", gain=0.4),
    "slit": lambda: Hits(f"{ST}/Slit Drum", gain=0.9),
    "tom": lambda: Hits(f"{MB}/Tom 1", gain=0.8),
    "timpani": lambda: Hits(f"{VSCO}/Percussion/Timpani", "Hit", gain=0.8),
    "tambourine": lambda: Hits(f"{ST}/Tambourine 1", gain=0.4),
    "cricket": lambda: Synth(cricket), "bubble": lambda: Synth(bubble),
}

# GM drum note -> hit, per land (a few notes mean different things per land).
GM = {36: "kick", 37: "woodblock", 38: "snare", 39: "clap", 41: "frame", 42: "hat", 45: "tom", 49: "crash",
      56: "cowbell", 60: "bongo", 61: "bongo", 62: "bongo", 63: "conga", 64: "conga", 70: "shaker", 76: "woodblock", 81: "triangle"}

# land -> track name -> (instrument, pan -1..1, level). Drum tracks give a GM override dict instead.
LANDS = {
    "pine_wood": dict(reverb=0.35, tracks={
        "Soft flute melody": ("flute", 0.0, 1.0), "Gentle guitar": ("strumstick", -0.3, 0.6),
        "Upright bass": ("contrabass_pizz", 0.1, 0.8), "Wind through the pines": ("wind", 0.4, 0.5)}),
    "snowy_ridge": dict(reverb=0.55, tracks={
        "Glass bell melody": ("vibes", 0.0, 1.0), "Celesta sparkle": ("glock", 0.4, 0.4),
        "Held pad": ("glass_pad", -0.2, 0.7)}),
    "cliff_falls": dict(reverb=0.45, tracks={
        "Violin melody": ("violin", 0.1, 1.0), "Rising strings": ("violins", -0.3, 0.6),
        "Harp arpeggios": ("harp", 0.35, 0.7), "Cello bass": ("cellos", -0.1, 0.7)}),
    "rust_wastes": dict(reverb=0.15, tracks={
        "Lead guitar melody": ("guitar_lead", 0.15, 0.9), "Power chord chugs": ("guitar_rhythm", -0.3, 0.7),
        "Bass guitar": ("electric_bass", 0.0, 0.9), "Metal drums and scrap": {56: "anvil"}}),
    "blossom_hills": dict(reverb=0.45, tracks={
        "Bamboo flute melody": ("alto_recorder", 0.0, 1.0), "Koto": ("koto", -0.3, 0.8),
        "Soft bass": ("contrabass_pizz", 0.1, 0.5), "Wind chimes": {81: "chimes", 76: "chimes"}}),
    "village_green": dict(reverb=0.2, tracks={
        "Whistle melody": ("recorder", 0.0, 0.9), "Banjo picking": ("strumstick", -0.35, 0.7),
        "Bouncy bass": ("tuba", 0.1, 0.7), "Fiddle": ("violin_spic", 0.35, 0.6),
        "Claps, cowbell and bell": {81: "bell"}}),
    "pirate_cove": dict(reverb=0.25, tracks={
        "Concertina melody": ("harmonica", 0.0, 0.9), "Fiddle answers": ("violin_spic", 0.35, 0.7),
        "Stomping bass": ("tuba", -0.1, 0.8), "Barrel drum": {36: "cajon", 41: "frame", 45: "cajon", 39: "clap"}}),
    "jungle_falls": dict(reverb=0.5, tracks={
        "Low wooden flute melody": ("ocarina", 0.0, 1.0), "Marimba drops": ("marimba", -0.3, 0.7),
        "Deep drum bass": ("contrabass_pizz", 0.1, 0.7),
        "Crickets and rain stick": {76: "cricket", 70: "rainstick", 63: "conga", 64: "conga"}}),
    "title": dict(reverb=0.45, dir="scenes", tracks={
        "Violins melody": ("violins", 0.0, 1.0), "Harp arpeggios": ("harp", 0.3, 0.7), "Cello bass": ("cellos", -0.2, 0.75),
        "Flute an octave up": ("flute_vib", 0.15, 0.45), "Timpani": {47: "timpani"}}),
    "menus": dict(reverb=0.35, dir="scenes", tracks={
        "Recorder melody": ("alto_recorder", 0.0, 1.0), "Nylon guitar": ("strumstick", -0.3, 0.6),
        "Pizzicato bass": ("contrabass_pizz", 0.15, 0.6)}),
    "win": dict(reverb=0.3, dir="scenes", loops=1, tracks={
        "Trumpet melody": ("trumpet", 0.0, 1.0), "Horn chords": ("horn", -0.25, 0.7), "Tuba": ("tuba", 0.15, 0.8),
        "Snare and cymbal": {}}),
    "lose": dict(reverb=0.4, dir="scenes", loops=1, tracks={
        "Recorder melody": ("alto_recorder", 0.0, 1.0), "Nylon guitar": ("strumstick", -0.3, 0.6),
        "Pizzicato bass": ("contrabass_pizz", 0.15, 0.6)}),
    "whole_world": dict(reverb=0.4, tracks={
        "Music box melody": ("glock", 0.0, 1.0), "Music box arpeggios": ("kalimba", -0.25, 0.5),
        "Harp bass": ("harp", 0.2, 0.55)}),
    "standing_stones": dict(reverb=0.5, tracks={
        "Celesta melody": ("glock", 0.0, 0.8), "Sneaky pizzicato": ("violins_pizz", -0.3, 0.8),
        "Low choir": ("choir", 0.2, 0.7),
        "Cauldron and frame drum": {60: "bubble", 61: "bubble", 62: "bubble", 63: "bubble", 64: "bubble"}}),
}


def reverb(x, amount, seconds=2.2):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.stack([rng.standard_normal(n) * np.exp(-t * 6.9 / seconds) for _ in range(2)])
    ir[:, : int(0.012 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum(axis=1, keepdims=True))
    L = x.shape[1] + n
    F = 1 << (L - 1).bit_length()
    wet = np.fft.irfft(np.fft.rfft(x, F) * np.fft.rfft(ir, F), F)[:, : x.shape[1]]
    return x * (1 - amount * 0.5) + wet * amount


def render(land):
    spec = LANDS[land]
    midi = pm.PrettyMIDI(os.path.join(HERE, spec.get("dir", "lands"), f"{land}.mid"))
    loops = spec.get("loops", LOOPS)
    total = int((LOOP_S * loops + 4) * SR) if loops > 1 else int((midi.get_end_time() + 3) * SR)
    mix = np.zeros((2, total), np.float32)
    made = {}
    for inst in midi.instruments:
        t = spec["tracks"].get(inst.name)
        if t is None:
            print("  skip track", inst.name)
            continue
        buf = np.zeros(total, np.float32)
        if isinstance(t, dict):  # percussion
            pan, level = 0.0, 0.8
            for nt in inst.notes:
                hit = t.get(nt.pitch, GM.get(nt.pitch))
                if hit is None:
                    continue
                if hit not in made:
                    made[hit] = H[hit]()
                x = made[hit].render(nt.velocity)
                for k in range(loops):
                    s = int((nt.start + k * LOOP_S) * SR)
                    e = min(total, s + len(x))
                    buf[s:e] += x[: e - s]
        else:
            name, pan, level = t
            if name not in made:
                made[name] = S[name]()
            ins = made[name]
            for nt in inst.notes:
                x = ins.render(nt.pitch, nt.velocity, nt.end - nt.start)
                for k in range(loops):
                    s = int((nt.start + k * LOOP_S) * SR)
                    e = min(total, s + len(x))
                    buf[s:e] += x[: e - s]
        rms = np.sqrt((buf ** 2).mean()) + 1e-9
        buf *= level * 0.08 / rms if not isinstance(t, dict) else level * 0.05 / rms
        mix[0] += buf * np.sqrt((1 - pan) / 2) * 1.414
        mix[1] += buf * np.sqrt((1 + pan) / 2) * 1.414
    mix = reverb(mix, spec["reverb"])
    mix *= 0.89 / (np.abs(mix).max() + 1e-9)
    out = os.path.join(HERE, "rendered", f"{land}.wav")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    pcm = (np.clip(mix.T, -1, 1) * 32767).astype(np.int16)
    with wave.open(out, "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    shifts = {k: v.shift for k, v in made.items() if isinstance(v, Sampler)}
    print(land, "ok", shifts)


if __name__ == "__main__":
    for land in sys.argv[1:] or list(LANDS):
        render(land)
