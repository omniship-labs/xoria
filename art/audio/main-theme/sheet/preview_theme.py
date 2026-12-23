"""Render theme.mid to a plain preview, so the tune can be checked by ear.

A tiny additive synth, no samples: a bell-like music box for the melody, a
soft plucked tone for the chords and a round bass. It is only for checking
notes and timing; the real sound comes from each land's instruments.

    python preview_theme.py [loops] [out.wav]
"""
import os, sys, wave
import numpy as np
import pretty_midi as pm

HERE = os.path.dirname(os.path.abspath(__file__))
SR = 48000


def tone(freq, secs, kind):
    t = np.arange(int(SR * (secs + (1.2 if kind != "bass" else 0.3)))) / SR
    if kind == "Melody":  # music box: bright partials, quick decay
        partials, decay = [(1, 1.0), (2.76, 0.35), (5.4, 0.15), (8.9, 0.05)], 2.2
    elif kind == "Chords":  # harp-ish pluck
        partials, decay = [(1, 1.0), (2, 0.3), (3, 0.12)], 2.8
    else:  # bass
        partials, decay = [(1, 1.0), (2, 0.15)], 1.6
    y = sum(a * np.sin(2 * np.pi * freq * k * t) * np.exp(-t * decay * k ** 0.5) for k, a in partials)
    y *= np.minimum(1, t / 0.004)  # no click at the start
    return y


def render(mid, loops):
    length = mid.get_end_time()
    loop = round(length / (60 / mid.get_tempo_changes()[1][0] * 3)) * (60 / mid.get_tempo_changes()[1][0] * 3)
    out = np.zeros(int(SR * (loop * loops + 3)))
    gain = {"Melody": 0.32, "Chords": 0.10, "Bass": 0.28}
    for i in range(loops):
        for inst in mid.instruments:
            for n in inst.notes:
                y = tone(pm.note_number_to_hz(n.pitch), n.end - n.start, inst.name) * gain[inst.name] * n.velocity / 100
                a = int(SR * (n.start + i * loop))
                out[a:a + len(y)] += y[:len(out) - a]
    return out / max(1e-9, np.abs(out).max()) * 0.8


if __name__ == "__main__":
    loops = int(sys.argv[1]) if len(sys.argv) > 1 else 2
    dest = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "theme_preview.wav")
    y = render(pm.PrettyMIDI(os.path.join(HERE, "theme.mid")), loops)
    pcm = (np.repeat(y[:, None], 2, 1) * 32767).astype("<i2")
    with wave.open(dest, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
    print(dest, f"{len(y) / SR:.1f} s")
