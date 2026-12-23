"""First, rough pass from the Basic Pitch transcription of the waltz.

Input: the note events Basic Pitch wrote for the main theme sketch
(`b_music_box_waltz_s29`). Output, next to this script:

  rough_transcription.mid  two tracks at exactly 84 bpm in 3/4: melody, and waltz
                           accompaniment (bass on 1, chord on 2 and 3)
  rough_transcription.abc  the same as ABC notation
  rough_transcription.json bars, chords and melody, for checking by eye

This is only the first, rough pass: the lead sheet itself is theme.abc,
written by hand from it (see build_theme.py).

Steps: fit the beat grid (84 bpm, first eighth at 0.34 s), snap onsets to
eighth notes, take the top line above middle C as the melody (one note per
eighth, held notes merged), name each bar's chord from the notes sounding in
it against F major's six chords, and find the downbeat that puts the most
bass on beat one.

What it showed (23 Dec 2026): the sketch is in C major, not the F major it
was asked for, the bar line falls on eighth 0 (not 1), the chords alternate
C and F, and the top line jumps octaves where the celesta sparkles. So the
melody was read off the note events by hand into theme.abc.

    python tidy_theme.py <basic_pitch.csv>
"""
import csv, json, os, sys
import numpy as np
import pretty_midi as pm

BPM, OFFSET, KEY_ROOT = 84.0, 0.34, 5  # F
EIGHTH = 60 / BPM / 2
HERE = os.path.dirname(os.path.abspath(__file__))

# F major's diatonic triads, as (name, root pitch class, pitch classes)
CHORDS = [("F", 5, {5, 9, 0}), ("Gm", 7, {7, 10, 2}), ("Am", 9, {9, 0, 4}),
          ("Bb", 10, {10, 2, 5}), ("C", 0, {0, 4, 7}), ("Dm", 2, {2, 5, 9})]
NAMES = ["C", "^C", "D", "_E", "E", "F", "^F", "G", "_A", "A", "_B", "B"]  # ABC, F major spelling


def load(path):
    rows = list(csv.DictReader(open(path)))
    return [(float(r["start_time_s"]), float(r["end_time_s"]), int(r["pitch_midi"]), int(r["velocity"])) for r in rows]


def slot(t):
    return int(round((t - OFFSET) / EIGHTH))


def main(path):
    notes = [(slot(s), max(slot(s) + 1, slot(e)), p, v) for s, e, p, v in load(path)]
    notes = [n for n in notes if n[0] >= 0]
    last = max(n[1] for n in notes)

    # Downbeat: the eighth phase (0-5) with the most low-note weight on beat one.
    bass = [n for n in notes if n[2] < 55]
    phase = max(range(6), key=lambda ph: sum(n[3] for n in bass if (n[0] - ph) % 6 == 0))
    bars = (last - phase + 5) // 6

    # Melody: highest note at or above middle C starting in each eighth.
    mel = {}
    for s, e, p, v in notes:
        if p >= 60 and v >= 30 and (s not in mel or p > mel[s][1]):
            mel[s] = (e, p)
    line = []  # (start slot, length in eighths, pitch)
    for s in sorted(mel):
        e, p = mel[s]
        if line and line[-1][0] + line[-1][1] > s:
            line[-1] = (line[-1][0], s - line[-1][0], line[-1][2])
        if line and line[-1][2] == p and line[-1][0] + line[-1][1] == s and line[-1][1] < 2:
            line[-1] = (line[-1][0], line[-1][1] + max(1, e - s), p)  # merge a re-struck short note
            continue
        line.append((s, max(1, min(e - s, 6)), p))

    # Chord per bar: weight each pitch class by how long it sounds in the bar.
    chords = []
    for b in range(bars):
        a, z = phase + 6 * b, phase + 6 * b + 6
        w = np.zeros(12)
        for s, e, p, v in notes:
            o = min(e, z) - max(s, a)
            if o > 0:
                w[p % 12] += o * v * (1.5 if p < 55 else 1)
        best = max(CHORDS, key=lambda c: sum(w[k] for k in c[2]) - 0.3 * (w.sum() - sum(w[k] for k in c[2])))
        chords.append(best[0] if w.sum() else (chords[-1] if chords else "F"))

    # MIDI: exact grid from bar 0, beat 0 (the pickup before `phase` is dropped).
    mid = pm.PrettyMIDI(initial_tempo=BPM)
    mid.time_signature_changes = [pm.TimeSignature(3, 4, 0)]
    mid.key_signature_changes = [pm.KeySignature(5, 0)]  # F major
    melody = pm.Instrument(program=10, name="Melody")  # music box
    accomp = pm.Instrument(program=46, name="Waltz")  # harp
    t = lambda s: (s - phase) * EIGHTH
    for s, n, p in line:
        if s >= phase and s - phase < bars * 6:
            melody.notes.append(pm.Note(90, p, t(s), t(s + n) - 0.02))
    for b, name in enumerate(chords):
        _, root, pcs = next(c for c in CHORDS if c[0] == name)
        bar = phase + 6 * b
        accomp.notes.append(pm.Note(70, 36 + (root - 0) % 12 + (12 if root < 5 else 0), t(bar), t(bar + 2) - 0.02))
        tri = sorted(53 + ((k - 5) % 12) for k in pcs)
        for beat in (2, 4):
            for q in tri:
                accomp.notes.append(pm.Note(55, q, t(bar + beat), t(bar + beat + 2) - 0.05))
    mid.instruments = [melody, accomp]
    mid.write(os.path.join(HERE, "rough_transcription.mid"))

    # ABC: melody in eighths (L:1/8), chord names above each bar.
    def abc_pitch(p):
        name, octave = NAMES[p % 12], p // 12 - 5
        acc, letter = (name[0], name[1]) if name[0] in "^_" else ("", name)
        if octave >= 1:
            return acc + letter.lower() + "'" * (octave - 1)
        return acc + letter + "," * (-octave)
    body, by_bar = [], {}
    for s, n, p in line:
        if s >= phase:
            by_bar.setdefault((s - phase) // 6, []).append(((s - phase) % 6, n, p))
    for b in range(bars):
        pos, out = 0, [f'"{chords[b]}"']
        for off, n, p in by_bar.get(b, []):
            if off > pos:
                out.append(f"z{off - pos if off - pos > 1 else ''}")
            n = min(n, 6 - off)
            out.append(abc_pitch(p) + (str(n) if n > 1 else ""))
            pos = off + n
        if pos < 6:
            out.append(f"z{6 - pos if 6 - pos > 1 else ''}")
        body.append(" ".join(out))
    lines = [" | ".join(body[i:i + 4]) for i in range(0, len(body), 4)]
    abc = "\n".join(["X:1", "T:Xoria", "C:main theme, from the music box waltz sketch", "M:3/4",
                     "L:1/8", f"Q:1/4={int(BPM)}", "K:F", " |\n".join(lines) + " |]"])
    open(os.path.join(HERE, "rough_transcription.abc"), "w").write(abc + "\n")
    json.dump({"bpm": BPM, "bars": bars, "downbeat_eighth": phase, "chords": chords,
               "melody": [[s - phase, n, p] for s, n, p in line if s >= phase]},
              open(os.path.join(HERE, "rough_transcription.json"), "w"), indent=1)
    print(f"{bars} bars, downbeat at eighth {phase}, {len(melody.notes)} melody notes")
    print(" ".join(chords))


if __name__ == "__main__":
    main(sys.argv[1])
