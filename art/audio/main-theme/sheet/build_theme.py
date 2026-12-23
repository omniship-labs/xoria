"""Build the main theme's MIDI from its lead sheet, theme.abc.

theme.abc is the one source of the tune: melody in eighths and a chord name
on each bar. This writes theme.mid with three tracks, all on one exact grid
so every land's arrangement lines up:

  Melody   the tune, an octave above the written notes (as the music box)
  Bass     the chord's root on beat one
  Chords   the chord on beats two and three (the waltz's "pah pah")

Open theme.mid in GarageBand (or any DAW), give each track a land's
instruments, and export. Only the plain ABC this sheet uses is read: notes
A-G and a-g with ' and , octave marks, ^ and _ accidentals, rests z, lengths
as whole numbers, "chord" names and bar lines.

    python build_theme.py
"""
import os, re
import pretty_midi as pm

HERE = os.path.dirname(os.path.abspath(__file__))
STEP = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
CHORDS = {"C": [0, 4, 7], "Dm": [2, 5, 9], "Em": [4, 7, 11], "F": [5, 9, 0],
          "G": [7, 11, 2], "G7": [7, 11, 2, 5], "Am": [9, 0, 4]}
MELODY_UP = 12  # the music box sounds an octave above the sheet


def parse(path):
    head, body = {}, []
    for line in open(path):
        line = line.strip()
        if re.match(r"^[A-Z]:", line):
            head.setdefault(line[0], line[2:].strip())
        elif line:
            body.append(line)
    bars, chords = [], []
    for bar in " ".join(body).replace("|]", "|").split("|"):
        bar = bar.strip()
        if not bar:
            continue
        m = re.match(r'^"([^"]+)"\s*(.*)$', bar)
        chords.append(m.group(1) if m else chords[-1])
        notes = []
        for tok in re.findall(r"([\^_]?)([A-Ga-gz])([',]*)(\d*)", m.group(2) if m else bar):
            acc, letter, octs, length = tok
            n = int(length or 1)
            if letter == "z":
                notes.append((None, n))
                continue
            p = 60 + STEP[letter.upper()] + (12 if letter.islower() else 0)
            p += 12 * octs.count("'") - 12 * octs.count(",") + (1 if acc == "^" else -1 if acc == "_" else 0)
            notes.append((p, n))
        bars.append(notes)
    return head, bars, chords


def build(head, bars, chords):
    bpm = float(head["Q"].split("=")[1])
    eighth = 60 / bpm / 2
    mid = pm.PrettyMIDI(initial_tempo=bpm)
    mid.time_signature_changes = [pm.TimeSignature(3, 4, 0)]
    mid.key_signature_changes = [pm.KeySignature(pm.key_name_to_key_number(head["K"] + " Major"), 0)]
    melody = pm.Instrument(program=10, name="Melody")  # music box
    bass = pm.Instrument(program=32, name="Bass")  # acoustic bass
    chord = pm.Instrument(program=46, name="Chords")  # harp
    for b, (notes, name) in enumerate(zip(bars, chords)):
        start = b * 6
        assert sum(n for _, n in notes) == 6, f"bar {b + 1} is not three beats: {notes}"
        pos = start
        for p, n in notes:
            if p is not None:
                melody.notes.append(pm.Note(92, p + MELODY_UP, pos * eighth, (pos + n) * eighth - 0.03))
            pos += n
        pcs = CHORDS[name]
        bass.notes.append(pm.Note(80, 36 + pcs[0], start * eighth, (start + 2) * eighth - 0.03))
        voicing = sorted(55 + (pc - 7) % 12 for pc in pcs)
        for beat in (2, 4):
            for q in voicing:
                chord.notes.append(pm.Note(58, q, (start + beat) * eighth, (start + beat + 2) * eighth - 0.06))
    mid.instruments = [melody, bass, chord]
    return mid, len(bars) * 6 * eighth


if __name__ == "__main__":
    head, bars, chords = parse(os.path.join(HERE, "theme.abc"))
    mid, secs = build(head, bars, chords)
    mid.write(os.path.join(HERE, "theme.mid"))
    print(f"{len(bars)} bars, {secs:.2f} s a loop, chords: {' '.join(chords)}")
