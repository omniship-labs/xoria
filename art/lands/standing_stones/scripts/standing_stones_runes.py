"""The runes on the standing stones mean something: an Easter egg for players who know the old
runes (the Elder Futhark, an alphabet free for anyone to use; X is written K S).

Read round the ring in the order the stones wake at dusk, starting at the south lip, the eleven
ring stones say WE WERE HERE BEFORE IXEN AND OLU AND WE KEEP SCORE (the stones were here before
the giants, as the land sheet tells, and keep score). Along the south lip, read left to right from
the play view, the two stones leaning over the cliff and the fallen stone sign the land: MJ WAS
HERE (decision, 15 Dec). On the stone cross, one stone says IXEN,
whose mark the cross is, and the other XORIA.

Each glyph is a list of strokes in a box 0.6 wide and 1 tall, y down.
"""

GLYPHS = {
    "F": [[(0, 0), (0, 1)], [(0, 0.3), (0.6, 0.0)], [(0, 0.55), (0.6, 0.25)]],
    "U": [[(0, 1), (0, 0), (0.6, 0.35), (0.6, 1)]],
    "A": [[(0, 0), (0, 1)], [(0, 0), (0.6, 0.25)], [(0, 0.3), (0.6, 0.55)]],
    "R": [[(0, 1), (0, 0), (0.55, 0.25), (0, 0.5), (0.6, 1)]],
    "K": [[(0.55, 0.15), (0.05, 0.5), (0.55, 0.85)]],
    "W": [[(0, 1), (0, 0), (0.55, 0.25), (0, 0.5)]],
    "H": [[(0, 0), (0, 1)], [(0.6, 0), (0.6, 1)], [(0, 0.35), (0.6, 0.65)]],
    "N": [[(0.3, 0), (0.3, 1)], [(0.05, 0.35), (0.55, 0.65)]],
    "I": [[(0.3, 0), (0.3, 1)]],
    "P": [[(0, 0), (0, 1)], [(0, 0), (0.55, 0.3), (0.55, 0.05)], [(0, 1), (0.55, 0.7), (0.55, 0.95)]],
    "S": [[(0.55, 0.0), (0.05, 0.4), (0.55, 0.6), (0.05, 1.0)]],
    "T": [[(0.3, 0), (0.3, 1)], [(0.0, 0.3), (0.3, 0.0), (0.6, 0.3)]],
    "B": [[(0, 0), (0, 1)], [(0, 0), (0.55, 0.25), (0, 0.5), (0.55, 0.75), (0, 1)]],
    "E": [[(0, 1), (0, 0), (0.3, 0.35), (0.6, 0), (0.6, 1)]],
    "M": [[(0, 0), (0, 1)], [(0.6, 0), (0.6, 1)], [(0, 0), (0.6, 0.45)], [(0.6, 0), (0, 0.45)]],
    "L": [[(0, 1), (0, 0), (0.55, 0.3)]],
    "O": [[(0.6, 1), (0, 0.35), (0.3, 0), (0.6, 0.35), (0, 1)]],
    "D": [[(0, 0), (0, 1), (0.6, 0), (0.6, 1), (0, 0)]],
    "G": [[(0, 0), (0.6, 1)], [(0.6, 0), (0, 1)]],
    "J": [[(0.3, 0.1), (0.05, 0.35), (0.3, 0.6)], [(0.3, 0.4), (0.55, 0.65), (0.3, 0.9)]],
}


def spell(word):
    """A word as runes: X is written K S, as the old carvers did."""
    return [c for c in word.upper().replace("X", "KS") if c in GLYPHS]


RING_WORDS = ["WE", "WERE", "HERE", "BEFORE", "IXEN", "AND", "OLU", "AND", "WE", "KEEP", "SCORE"]
EDGE_WORDS = ["MJ", "WAS"]
FALLEN_WORDS = ["HERE"]
MARK_WORDS = ["IXEN", "XORIA"]


def draw(d, letter, x0, y0, w, h, width, fill=(255, 255, 255, 255)):
    """Draw one rune into the box (x0, y0, w, h) of a PIL ImageDraw."""
    for stroke in GLYPHS[letter]:
        pts = [(x0 + px / 0.6 * w, y0 + py * h) for px, py in stroke]
        d.line(pts, fill=fill, width=width, joint="curve")
        for p in (pts[0], pts[-1]):
            r = width / 2
            d.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=fill)
