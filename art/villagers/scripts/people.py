"""Who lives in each land: the look of every villager (docs/design/09-land-sheets.md).

Six to a land, in the order the game brings them in: the lead villager, the other three
named ones, then a child and a helper for screens with room for six. Lands are in the
board's order. Colours are sRGB hex; the game's colour grade makes them stronger, so
skin tones here are muted.

tall: height against the 1 m yardstick. wide: girth. hair: a colour, or None for bald.
hat, prop, extras: see figure.py. carries: "still" for people whose hands are too full
to swing (a tray, an ice block), so their arm keeps still; long things always do.
"""

SKINS = ["efc6ae", "e8bd9c", "d6a27c", "c4946f", "a87650", "95684c", "76523f", "5f4234"]


LONG = {"pole", "balance", "crook", "crooklantern", "broom", "rake", "hoe", "shovel", "spade", "flag", "rod", "hook", "saw", "taper"}


def p(name, skin, coat, trim, legs, hair, hat=None, prop=None, extras=(), tall=1.0, wide=1.0,
      hat_col=None, beard=None, long=False, carries=None):
    return dict(name=name, skin=SKINS[skin], coat=coat, trim=trim, legs=legs, hair=hair, hat=hat, prop=prop,
                extras=extras, tall=tall, wide=wide, hat_col=hat_col, beard=beard, long=long,
                carries="still" if prop in LONG else carries)


LANDS = {
    "pine_wood": [  # painters
        p("ferrel", 1, "3f8f63", "f0e2c0", "5a4636", "efe9dc", "straw", "brush", ("smudges",), 0.97, 1.05, "dfb45c", "tuft", long=True),
        p("pip", 3, "efe3c6", "c9473d", "4f5f7a", "7a3f24", "beret", "palette", ("smudges",), 0.9, 0.95, "c9473d"),
        p("hazel", 5, "8a5aa0", "efc75a", "5b4a3a", "2c1f1c", "headscarf", "basket", (), 0.98, 1.08, "efc75a", carries="still"),
        p("bram", 0, "c77b3a", "f0e2c0", "4a4a55", "4a3426", "cap", "frame", ("apron",), 1.06, 1.12, "4d6b57", "short"),
        p("child", 6, "58a6b8", "f0e2c0", "5a4636", "1f1a1a", "beret", "brush", ("smudges",), 0.7, 0.98, "efc75a"),
        p("helper", 2, "b8503f", "f0e2c0", "46523f", "b98a4a", "straw", None, (), 1.0, 1.0, "d8b878"),
    ],
    "snowy_ridge": [  # ice masons
        p("brannock", 0, "c4473a", "f4f1ea", "3a4a63", "c9622e", "hood", "saw", (), 1.05, 1.22, None, "big"),
        p("tilde", 4, "e09a35", "f4f1ea", "4a3b36", "2c1f1c", "beanie", "ice", (), 1.0, 1.12, "7b3f6b", carries="still"),
        p("kit", 1, "7a4aa0", "f4d35e", "4a3b36", "8a4a24", "beanie", "snowball", ("scarf",), 0.9, 0.95, "f08a3c"),
        p("ottla", 6, "b8325a", "f4f1ea", "3a3a4a", "1f1a1a", "hood", "lantern", (), 0.96, 1.05),
        p("child", 2, "e8b23c", "f4f1ea", "6a3f3a", "5a3a24", "hood", None, ("scarf",), 0.68, 1.12),
        p("helper", 3, "4f7a4a", "f4f1ea", "4a3b36", "3a2a20", "beanie", "shovel", ("scarf",), 1.02, 1.1, "c4473a", "short"),
    ],
    "cliff_falls": [  # rope-walkers
        p("saska", 4, "e0662f", "fff0cf", "44566e", "3a241c", "headband", "balance", ("coils",), 1.06, 0.9, "f4d35e", carries="still"),
        p("tobin", 0, "efc04a", "8a4f2c", "5a4636", "b0522c", "cap", "rope", (), 0.98, 1.12, "8a4f2c", "short"),
        p("lune", 6, "c23f6a", "fff0cf", "44566e", "1f1a1a", "headscarf", "plank", (), 1.02, 0.98, "efc04a", carries="still"),
        p("fenn", 2, "7fae3f", "fff0cf", "6a4a34", "c99a4a", "feathercap", None, ("bird",), 1.0, 0.94, "a8442f"),
        p("child", 5, "f08a3c", "fff0cf", "44566e", "2c1f1c", "headband", None, ("coils",), 0.7, 0.96, "3fa6a0"),
        p("helper", 3, "a8442f", "fff0cf", "5a4636", "4a3426", "cap", "rope", ("coils",), 1.03, 1.02, "f4d35e"),
    ],
    "rust_wastes": [  # tinkerers
        p("wexa", 5, "2f9a94", "7b4a2c", "4d3b46", "2c1f1f", "goggles", "spanner", ("apron",), 0.92, 1.02, "efc04a"),
        p("rivet", 1, "f4f0e4", "d13f35", "3a4a63", "b0522c", "helmet", "flag", ("scarf",), 1.0, 0.95, "3c78c8", carries="still"),
        p("pell", 3, "5d8a4a", "7b4a2c", "4d3b46", "6a6660", "cap", "gear", ("apron",), 1.02, 1.1, "4d3b46", carries="still"),
        p("ondo", 7, "3f63a8", "7b4a2c", "4a3b36", "1f1a1a", "mask", "torch", ("apron",), 1.07, 1.18, "8a929c"),
        p("child", 2, "efc04a", "7b4a2c", "3f6f8f", "7a3f24", "goggles", "spanner", (), 0.7, 1.0, "3c78c8"),
        p("helper", 4, "7a4aa0", "7b4a2c", "4d3b46", "2c1f1c", "headscarf", "broom", ("apron",), 1.0, 1.02, "2f9a94"),
    ],
    "village_green": [  # farmers, bakers, ferry-keepers
        p("pell", 3, "3c78b8", "fff1cf", "6b5a3a", "8a8680", "reed", "pole", ("satchel",), 1.08, 0.92, "b9a45a", carries="still"),
        p("bryony", 0, "e2705f", "fffaf0", "6a4a5a", "a8502c", "bakercap", "loaves", ("apron",), 0.95, 1.2, "fffaf0", carries="still"),
        p("corran", 5, "8f5fa8", "f4f1ea", "5a4636", "2c1f1c", "cap", "crook", ("scarf",), 1.02, 1.0, "a8825a", "short"),
        p("wick", 1, "2f4f6f", "efc04a", "3a3a4a", "c99a4a", "tophat", "taper", (), 1.02, 0.9, "3a3040"),
        p("child", 6, "e8a02c", "fff1cf", "3c6a9a", "1f1a1a", None, "boat", (), 0.7, 0.98),
        p("helper", 2, "c9473d", "fff1cf", "5a4636", "5a3a24", "straw", "hoe", (), 1.0, 1.06, "e0bf6a"),
    ],
    "pirate_cove": [  # sailors
        p("rue", 6, "b8323e", "e9c25a", "33405e", "1f1a1f", "tricorn", "spyglass", ("feather",), 1.08, 0.98, "39304a", long=True),
        p("nell", 1, "efb82c", "fff1cf", "4a5a4a", "d8d4cc", "souwester", "rod", (), 0.92, 1.12, "efb82c", carries="still"),
        p("jory", 3, "2f9a94", "f4f1ea", "7a4a2a", "7a3f24", "bandana", "spyglass", ("parrot",), 0.97, 0.92, "d13f35"),
        p("pim", 0, "f4f1ea", "2f4f8f", "2f4f8f", "b0522c", "cap", "squeezebox", ("stripes",), 0.98, 1.12, "2f4f8f", "short", carries="still"),
        p("child", 5, "f4f1ea", "d13f35", "33405e", "2c1f1c", "bandana", None, ("stripes",), 0.7, 0.98, "3c78c8"),
        p("helper", 7, "e2705f", "fff1cf", "33405e", "1f1a1a", "bandana", "rope", (), 1.05, 1.12, "efc04a"),
    ],
    "blossom_hills": [  # orchard keepers
        p("ysolde", 1, "5a4a9a", "f6b8c8", "5a4636", "e8e4dc", "straw", "hook", ("shawl",), 0.88, 1.18, "dfb45c", long=True),
        p("bram", 4, "f4ecd6", "e8a02c", "6a5a4a", "4a3426", "veil", "smoker", (), 1.04, 1.14, "e6cf94"),
        p("lumi", 2, "d8483e", "fff1cf", "3a3a4a", "1f1a1f", "bun", "paperlantern", (), 0.97, 0.92, "f6b8c8"),
        p("pip", 5, "3fa08a", "fff1cf", "5a4636", "2c1f1c", "flowers", None, ("satchel",), 0.72, 0.95, "f6b8c8"),
        p("child", 0, "efc04a", "fff1cf", "5a4a9a", "b0522c", "flowers", "basket", (), 0.68, 0.98, "ffffff", carries="still"),
        p("helper", 6, "2f6f9a", "f6b8c8", "4a3b36", "1f1a1a", "headscarf", "rake", (), 1.02, 1.02, "f6b8c8"),
    ],
    "jungle_falls": [  # vine weavers
        p("tamsa", 4, "d8483e", "f4d35e", "6a4a34", "d8d4cc", "leaves", "hook", ("vines",), 0.9, 0.94, "6fb23a"),
        p("obi", 7, "efb82c", "fff1cf", "4a5a4a", "1f1a1a", "headband", "rope", ("satchel",), 1.08, 0.95, "d8483e"),
        p("reni", 3, "e2703f", "fff1cf", "5a4a3a", "2c1f1c", "leaves", "broom", (), 1.0, 1.08, "4f9a4a"),
        p("lio", 6, "3fb0b8", "f4d35e", "6a4a34", "1f1a1a", "headband", None, ("vines",), 0.74, 0.92, "f4d35e"),
        p("child", 2, "b84f9a", "f4d35e", "5a4a3a", "3a241c", "leaves", None, (), 0.68, 0.98, "8cc84a"),
        p("helper", 5, "f4f0e4", "d8483e", "6a4a34", "2c1f1c", "headscarf", "basket", ("parrot",), 1.02, 1.05, "3fb0b8", carries="still"),
    ],
    "standing_stones": [  # stargazers and shepherds
        p("orlo", 1, "d8d0be", "8a7a62", "5a4a3a", "efe9dc", "cowl", "crooklantern", (), 0.9, 1.0, "d8d0be", "tuft", long=True, carries="still"),
        p("tibb", 5, "c9622e", "f4f1ea", "4a4a55", "2c1f1c", "beanie", "crook", ("scarf",), 1.0, 1.0, "f4f1ea"),
        p("wenna", 0, "2f8f7a", "efc04a", "5a3f34", "b0522c", "headscarf", "spade", (), 1.03, 1.15, "d13f35"),
        p("ash", 3, "3f4f9a", "f4d35e", "3a3a4a", "3a2a20", "cowl", "book", (), 0.8, 0.96, "3f4f9a", long=True),
        p("child", 7, "efb82c", "f4f1ea", "4a4a55", "1f1a1a", "beanie", "lantern", (), 0.68, 1.0, "8f5fa8"),
        p("helper", 2, "8f3f5a", "f4f1ea", "4a4a55", "8a5a34", "cowl", "spyglass", (), 1.0, 1.0, "8f3f5a", long=True),
    ],
}
