"""One MIDI arrangement of the main theme per land, each with its own character.

Every land keeps the tune from theme.abc, its 16 bars and 84 bpm, so the
versions line up and can crossfade at a border. What changes per land:

- the melody's colour: octave, mode (minor, bluesy, pentatonic), grace
  notes, short or held notes
- the chords: triads, sevenths, minor, or a single drone
- the accompaniment pattern: arpeggio, waltz, shuffle, swaying 6/8 (six
  eighths a bar, same length as 3/4), held pad
- percussion, and answering phrases in the bars where the melody rests

Writes lands/<land>.mid. The instrument numbers are General MIDI, only so
a preview plays; in GarageBand pick each track's real sound by its name.

    python arrange_lands.py
"""
import os
import pretty_midi as pm
from build_theme import parse, CHORDS, HERE

EIGHTH = None  # set from the sheet's tempo
DRUM = {"timpani": 47, "snare": 38, "cowbell": 56, "kick": 36, "rim": 37, "clap": 39, "tom": 45, "shaker": 70, "wood": 76, "bell": 81, "metal": 56, "frame": 41, "conga": 63, "conga_lo": 64}

# How each land re-colours a pitch (MIDI number) of the C major tune.
def minor(p):
    return p - 1 if p % 12 in (4, 9, 11) else p  # E A B -> Eb Ab Bb (C aeolian)

def bluesy(p, i):
    return p - 1 if p % 12 == 4 and i % 3 == 1 else p - 1 if p % 12 == 11 else p  # some blue thirds, flat sevenths

def harmonic_minor(p):
    return p - 1 if p % 12 in (4, 9) else p  # E A -> Eb Ab, B stays: the raised seventh's eerie pull

def lydian(p):
    return p + 1 if p % 12 == 5 else p  # F -> F#: the raised fourth sounds strange and wondering

def pentatonic(p):
    return {5: 4, 11: 12}.get(p % 12, 0) - p % 12 + p if p % 12 in (5, 11) else p  # F->E, B->C

LANDS = {
    "pine_wood": dict(  # calm, with wind whooshing through the pines
        tracks={"Soft flute melody": 73, "Gentle guitar": 25, "Upright bass": 32, "Wind through the pines": 122},
        melody=dict(octave=0, legato=True), chord_kind="add9",
        pattern="calm_pluck", wind=True),
    "snowy_ridge": dict(
        tracks={"Glass bell melody": 14, "Celesta sparkle": 8, "Held pad": 89},
        melody=dict(octave=12, legato=True), chord_kind="add9",
        pattern="pad", sparkle=True),
    "cliff_falls": dict(
        tracks={"Violin melody": 40, "Rising strings": 48, "Harp arpeggios": 46, "Cello bass": 42},
        melody=dict(octave=0, legato=True), chord_kind="triad",
        pattern="harp_run", strings=True),
    "rust_wastes": dict(  # metal: overdriven lead, palm-muted power chord chugs, heavy drums, scrap hits
        tracks={"Lead guitar melody": 29, "Power chord chugs": 30, "Bass guitar": 34, "Metal drums and scrap": None},
        melody=dict(octave=0, colour="bluesy", legato=True), chord_kind="power",
        pattern="chug", metal_drums=True),
    "blossom_hills": dict(
        tracks={"Bamboo flute melody": 77, "Koto": 107, "Soft bass": 32, "Wind chimes": None},
        melody=dict(octave=0, colour="pentatonic", grace=True), chord_kind="open5",
        pattern="koto", perc=[(0, "bell")]),
    "village_green": dict(  # cheerful farm: whistle, banjo picking, fiddle, bouncy bass, claps and cowbell
        tracks={"Whistle melody": 78, "Banjo picking": 105, "Bouncy bass": 32, "Fiddle": 110, "Claps, cowbell and bell": None},
        melody=dict(octave=12, staccato=True), chord_kind="triad",
        pattern="banjo", fiddle=True, perc=[(2, "clap"), (4, "clap"), (0, "cowbell")]),
    "pirate_cove": dict(
        tracks={"Concertina melody": 23, "Fiddle answers": 110, "Stomping bass": 32, "Barrel drum": None},
        melody=dict(octave=0, sway=True), chord_kind="triad",
        pattern="shanty", perc=[(0, "kick"), (3, "kick"), (2, "rim"), (5, "rim")], answers=True),
    "jungle_falls": dict(  # mysterious: low breathy flute, lydian colour, sparse marimba, cricket ticks
        tracks={"Low wooden flute melody": 75, "Marimba drops": 12, "Deep drum bass": 116, "Crickets and rain stick": None},
        melody=dict(octave=-12, colour="lydian", legato=True), chord_kind="sus2",
        pattern="mystery", crickets=True),
    "standing_stones": dict(  # witchy: harmonic minor, spooky celesta, sneaky pizzicato, choir, a bubbling cauldron
        tracks={"Celesta melody": 8, "Sneaky pizzicato": 45, "Low choir": 52, "Cauldron and frame drum": None},
        melody=dict(octave=12, colour="harmonic_minor"), chord_kind="minor_triad",
        pattern="sneak", choir=True, cauldron=True, perc=[(0, "frame")]),
    "whole_world": dict(  # the whole world in view: the music box theme as sketched, quiet and clear
        tracks={"Music box melody": 10, "Music box arpeggios": 10, "Harp bass": 46},
        melody=dict(octave=12), chord_kind="triad", pattern="arpeggio"),
}

# Music outside the lands, all from the same tune, written out here too.
SCENES = {
    "title": dict(  # title screen: small orchestra, the theme in full
        tracks={"Violins melody": 48, "Harp arpeggios": 46, "Cello bass": 42, "Flute an octave up": 73, "Timpani": None},
        melody=dict(octave=0, legato=True), chord_kind="add9", pattern="harp_run",
        double={"Flute an octave up": 12}, perc=[(0, "timpani")]),
    "menus": dict(  # menus, pause and night: storybook folk, soft and sparse
        tracks={"Recorder melody": 74, "Nylon guitar": 24, "Pizzicato bass": 45},
        melody=dict(octave=0, legato=True), chord_kind="add9", pattern="calm_pluck"),
    "win": dict(  # a land won, or the end of a game: village band flourish on the last four bars
        tracks={"Trumpet melody": 56, "Horn chords": 60, "Tuba": 58, "Snare and cymbal": None},
        melody=dict(octave=0), chord_kind="triad", pattern="oompah",
        perc=[(0, "kick"), (2, "snare"), (4, "snare")], bars=(12, 16), ending=True, loops=1),
    "lose": dict(  # the game lost: the last four bars softly in minor on the storybook instruments, kind not harsh
        tracks={"Recorder melody": 74, "Nylon guitar": 24, "Pizzicato bass": 45},
        melody=dict(octave=0, colour="minor", legato=True), chord_kind="triad", pattern="calm_pluck",
        bars=(12, 16), ending="minor", loops=1),
}


def chord_pcs(name, kind, colour=None):
    pcs = list(CHORDS[name][:3])
    if colour == "minor":
        pcs = [minor(60 + pc) % 12 for pc in pcs]
    if colour == "harmonic_minor":
        pcs = [harmonic_minor(60 + pc) % 12 for pc in pcs]
        if name == "G":  # keep the dominant major (B natural) for the witchy pull home
            pcs = [7, 11, 2]
    if kind == "seventh":
        pcs.append((pcs[0] + 10) % 12)
    elif kind == "add9":
        pcs.append((pcs[0] + 2) % 12)
    elif kind == "minor_triad":
        pass
    elif kind == "power":
        pcs = [pcs[0], (pcs[0] + 7) % 12]
    elif kind == "sus2":
        pcs = [pcs[0], (pcs[0] + 2) % 12, (pcs[0] + 7) % 12]
    elif kind == "open5":
        pcs = [pcs[0], (pcs[0] + 7) % 12]
    return pcs


def voice(pcs, low):
    return sorted(low + (pc - low) % 12 for pc in pcs)


def arrange(land, spec, bars, chords, eighth):
    names = list(spec["tracks"])
    insts = {n: pm.Instrument(program=spec["tracks"][n] or 0, is_drum=spec["tracks"][n] is None, name=n) for n in names}
    mel, acc = insts[names[0]], insts[names[1]]
    bass = next((insts[n] for n in names[2:] if spec["tracks"][n] is not None), None)
    drums = next((insts[n] for n in names if spec["tracks"][n] is None), None)
    m = spec["melody"]
    T = lambda slot: slot * eighth

    def note(inst, vel, p, a, b, gap=0.03):
        inst.notes.append(pm.Note(int(max(1, min(127, vel))), int(p), T(a), T(b) - gap))

    i = 0
    for b, (notes, name) in enumerate(zip(bars, chords)):
        start = b * 6
        pcs = chord_pcs(name, spec["chord_kind"], m.get("colour"))
        root = pcs[0]
        # Melody
        pos = start
        for p, n in notes:
            if p is not None:
                q = p + 12 + m.get("octave", 0)  # sheet is an octave below the sound
                c = m.get("colour")
                q = minor(q) if c == "minor" else bluesy(q, i) if c == "bluesy" else pentatonic(q) if c == "pentatonic" else lydian(q) if c == "lydian" else harmonic_minor(q) if c == "harmonic_minor" else q
                a, z = pos, pos + n
                if m.get("staccato"):
                    z = a + 0.6 if n == 1 else a + n - 0.5
                if m.get("sway") and (a - start) % 3 == 0:
                    vel = 100
                else:
                    vel = 88
                if m.get("grace") and n >= 2:
                    note(mel, 60, q + 2, a - 0.25, a + 0.02, gap=0)
                note(mel, vel, q, a, z + (0.4 if m.get("legato") else 0), gap=0.03)
                i += 1
            pos += n
        rest_bar = all(p is None for p, _ in notes)
        # Accompaniment
        pat = spec["pattern"]
        if pat == "arpeggio":  # guitar: root 5 3 5 8 5
            v = voice(pcs, 48)
            for k, p in enumerate([v[0], v[2], v[1] + 12, v[2], v[0] + 12, v[2]]):
                note(acc, 62 if k else 72, p, start + k, start + k + 1.5)
        elif pat == "calm_pluck":  # a slow rolled chord on one, a single note on three
            v = voice(pcs, 48)
            for k, p in enumerate(v):
                note(acc, 52 - 4 * k, p, start + k * 0.25, start + 4)
            note(acc, 44, v[-1] + 12, start + 4, start + 6)
        elif pat == "chug":  # power chord on one, palm-muted eighths after
            r = 40 + (pcs[0] - 4) % 12
            for p in (r, r + 7, r + 12):
                note(acc, 100, p, start, start + 1.8)
            for k in (2, 3, 4, 5):
                for p in (r, r + 7):
                    note(acc, 82 if k % 2 == 0 else 70, p, start + k, start + k + 0.45)
        elif pat == "banjo":  # rolling eighths: root, third, fifth, octave, fifth, third
            v = voice(pcs, 55)
            for k, p in enumerate([v[0], v[1], v[2], v[0] + 12, v[2], v[1]]):
                note(acc, 78 if k in (0, 3) else 60, p, start + k, start + k + 0.6)
        elif pat == "pad":  # one held chord a bar
            for p in voice(pcs, 55):
                note(acc, 45, p, start, start + 6, gap=0)
        elif pat == "harp_run":  # six-note rising arpeggio over two octaves
            v = voice(pcs, 48) + [p + 12 for p in voice(pcs, 48)]
            for k in range(6):
                note(acc, 58 + 4 * k, v[k % len(v)], start + k, start + 6)
        elif pat == "shuffle":  # guitar stabs on the offbeats
            for k in (1, 3, 5):
                for p in voice(pcs, 52):
                    note(acc, 66, p, start + k + 0.2, start + k + 0.7)
        elif pat == "koto":  # plucked chord tones on each beat, top note last
            v = voice(pcs, 55)
            for k, p in zip((0, 2, 4), (v[0], v[-1], v[0] + 12)):
                note(acc, 64, p, start + k, start + k + 2)
        elif pat == "oompah":  # bass on one, short chords on two and three
            for k in (2, 4):
                for p in voice(pcs, 55):
                    note(acc, 70, p, start + k, start + k + 0.8)
        elif pat == "shanty":  # 6/8 sway: long chords on 1 and 4
            for k in (0, 3):
                for p in voice(pcs, 53):
                    note(acc, 74 if k == 0 else 62, p, start + k, start + k + 2.6)
        elif pat == "marimba":  # running eighths
            v = voice(pcs, 60)
            for k, p in enumerate([v[0], v[1], v[2], v[1], v[2] + 0, v[0] + 12]):
                note(acc, 70 if k in (0, 3) else 54, p, start + k, start + k + 0.9)
        elif pat == "mystery":  # two soft marimba drops a bar, high and far apart
            v = voice(pcs, 67)
            note(acc, 50, v[-1] + 12, start + 1, start + 3)
            note(acc, 42, v[0], start + 4, start + 6)
        elif pat == "sneak":  # tiptoeing pizzicato: root, fifth, third, short
            v = voice(pcs, 48)
            for k, p in zip((0, 2, 3, 4), (v[0], v[2], v[1], v[2])):
                note(acc, 66 if k == 0 else 52, p, start + k, start + k + 0.4)
        elif pat == "drone":  # one low note, the key's root, all bar
            note(acc, 50, 36, start, start + 6, gap=0)
            note(acc, 40, 43, start, start + 6, gap=0)
        # Bass
        if bass is not None:
            r = 36 + root
            if pat in ("shuffle", "shanty"):
                note(bass, 80, r, start, start + 2.5)
                note(bass, 66, r + 7 if r + 7 < 55 else r - 5, start + 3, start + 5.5)
            elif pat in ("oompah", "banjo"):
                note(bass, 84, r, start, start + 1.6)
                if pat == "banjo":
                    note(bass, 66, r + 7 if r + 7 < 55 else r - 5, start + 4, start + 5.4)
            elif pat == "chug":
                for k in range(6):
                    note(bass, 90 if k == 0 else 74, r, start + k, start + k + 0.8)
            elif pat == "harp_run":
                note(bass, 64, r, start, start + 6, gap=0)
            elif pat == "mystery":
                if b % 2 == 0:
                    note(bass, 70, r - 12 if r - 12 >= 28 else r, start, start + 4)
            else:
                note(bass, 74, r, start, start + 3)
        # Extra layers
        if spec.get("sparkle") and b % 2 == 0:  # celesta on the off-beat, an octave above the chord
            ex = insts[names[1]] if False else insts["Celesta sparkle"]
            for k, p in zip((1, 4), voice(pcs, 84)):
                note(ex, 46, p, start + k, start + k + 1)
        if spec.get("strings"):
            for p in voice(pcs, 60):
                note(insts["Rising strings"], 40 + 3 * (b % 4) * 4, p, start, start + 6, gap=0)
        if spec.get("wind") and b % 2 == 0:  # a gust that swells over two bars
            for j, vel in enumerate((22, 34, 46, 40, 28, 18)):
                note(insts["Wind through the pines"], vel, 60 + (b % 4), start + j * 2, start + j * 2 + 2.2, gap=0)
        if spec.get("metal_drums"):  # kick on one, snare on two and three, hats, crash every four bars, scrap on the off
            d = insts["Metal drums and scrap"]
            note(d, 110, 36, start, start + 0.5, gap=0)
            note(d, 96, 36, start + 1, start + 1.5, gap=0)
            for k in (2, 4):
                note(d, 104, 38, start + k, start + k + 0.5, gap=0)
            for k in range(6):
                note(d, 60, 42, start + k, start + k + 0.3, gap=0)
            if b % 4 == 0:
                note(d, 100, 49, start, start + 2, gap=0)
            if b % 2 == 1:
                note(d, 70, DRUM["metal"], start + 5, start + 5.5, gap=0)
        if spec.get("fiddle"):  # fiddle double-stops on two and three, a run where the tune rests
            if rest_bar:
                v = voice(pcs, 67)
                for k, p in enumerate([v[0], v[1], v[2], v[0] + 12, v[2], v[0] + 12]):
                    note(insts["Fiddle"], 74, p, start + k, start + k + 0.9)
            else:
                for k in (2, 4):
                    for p in voice(pcs, 62)[1:]:
                        note(insts["Fiddle"], 54, p, start + k, start + k + 0.7)
        if spec.get("choir"):  # low "ooh" holding the chord all bar
            for p in voice(pcs, 48):
                note(insts["Low choir"], 44, p, start, start + 6, gap=0)
        if spec.get("answers") and rest_bar:  # fiddle answers where the melody rests
            v = voice(pcs, 72)
            for k, p in enumerate([v[2], v[1], v[0], v[1], v[2], v[0] + 12]):
                note(insts["Fiddle answers"], 72, p, start + k, start + k + 0.9)
        # Percussion
        if drums is not None:
            for k, hit in spec.get("perc", []):
                note(drums, 70 if k == 0 else 54, DRUM[hit], start + k, start + k + 0.5, gap=0)
            if land == "blossom_hills" and b % 4 == 3:
                for k, h in enumerate((84, 86, 88)):
                    note(drums, 40, DRUM["bell"], start + 2 * k + 1, start + 2 * k + 2, gap=0)
            if spec.get("cauldron") and b % 4 == 3:  # bubbles rising in the last bar of each phrase
                for j in range(8):
                    note(drums, 30 + j * 5, [60, 61, 62, 63, 60, 62, 64, 63][j], start + 2 + j * 0.45, start + 2 + j * 0.45 + 0.3, gap=0)
            if spec.get("crickets"):  # quick chirps of three high ticks, never on the beat
                for k, off in ((1.5, 0), (4.5, 1)):
                    if (b + off) % 2 == 0:
                        for j in range(3):
                            note(drums, 28 + 6 * j, 76, start + k + j * 0.16, start + k + j * 0.16 + 0.1, gap=0)
                if b % 4 == 2:  # a rain stick shake across the bar
                    for j in range(12):
                        note(drums, 18 + j * 2, DRUM["shaker"], start + j * 0.5, start + j * 0.5 + 0.4, gap=0)
            if land == "village_green" and b % 4 == 0:
                note(drums, 60, DRUM["bell"], start, start + 2, gap=0)
    return [insts[n] for n in names]


if __name__ == "__main__":
    head, bars, chords = parse(os.path.join(HERE, "theme.abc"))
    bpm = float(head["Q"].split("=")[1])
    eighth = 60 / bpm / 2
    out = os.path.join(HERE, "lands")
    os.makedirs(out, exist_ok=True)
    for land, spec in {**LANDS, **SCENES}.items():
        out = os.path.join(HERE, "lands" if land in LANDS else "scenes")
        os.makedirs(out, exist_ok=True)
        mid = pm.PrettyMIDI(initial_tempo=bpm)
        mid.time_signature_changes = [pm.TimeSignature(6 if spec["pattern"] == "shanty" else 3, 8 if spec["pattern"] == "shanty" else 4, 0)]
        mid.key_signature_changes = [pm.KeySignature(pm.key_name_to_key_number("C minor" if spec["melody"].get("colour") in ("minor", "harmonic_minor") else "C Major"), 0)]
        lo, hi = spec.get("bars", (0, len(bars)))
        mid.instruments = arrange(land, spec, bars[lo:hi], chords[lo:hi], eighth)
        by = {i.name: i for i in mid.instruments}
        for name, shift in spec.get("double", {}).items():  # double the melody in another instrument
            by[name].notes = [pm.Note(n.velocity - 14, n.pitch + shift, n.start, n.end) for n in mid.instruments[0].notes]
        if spec.get("ending"):  # a held home chord to finish on, with a cymbal
            t0, t1 = (hi - lo) * 6 * eighth, (hi - lo + 1) * 6 * eighth
            home = ([72], [60, 63, 67], [36]) if spec["ending"] == "minor" else ([72], [60, 64, 67], [36])
            for inst, ps in zip(mid.instruments, home):
                inst.notes += [pm.Note(96, p, t0, t1) for p in ps]
            if mid.instruments[-1].is_drum:
                mid.instruments[-1].notes += [pm.Note(110, 49, t0, t0 + 2), pm.Note(110, 36, t0, t0 + 0.5)]
        mid.write(os.path.join(out, f"{land}.mid"))
        print(land, sum(len(i.notes) for i in mid.instruments), "notes,", ", ".join(spec["tracks"]))
