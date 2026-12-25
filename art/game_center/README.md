# Game Center art

The pictures uploaded to App Store Connect for Xoria's Game Center items, and the scripts that draw them. Each file is named by its id (`dev.omniship.xoria.ach.<id>` or `dev.omniship.xoria.lb.<id>`).

| Folder | What's in it | Size |
| --- | --- | --- |
| `achievements/` | 22 achievement medals: an X or an O with a face, built from its land's mark material, often with the cloud player it's about, in a gold ring with the badge glyph as a seal at the bottom. The seven from walking in Explore show the island's people instead | 1024 x 1024 PNG, RGB, 72 ppi |
| `leaderboards/` | 15 leaderboard pictures: the same characters with a prop for what the board counts (stars for wins, a meter for win rate, a stopwatch for fewest moves, a calendar for weekly boards) and the board's glyph seal | 1024 x 1024 PNG, RGB, 72 ppi |
| `challenges/` | 5 challenge pictures: a land painting with a stopwatch seal | 3840 x 2160 JPEG (quality 92, to stay under the uploader's size limit) |
| `people/` | The island's people in the poses the walking medals need, drawn from the game's own models by `tools/brand/make_medal_people.gd` | 1536 x 1536 PNG, transparent |
| `scripts/` | Pillow scripts that draw all of the above | |

Decision (18 Dec): the drawings were picked one by one in review and replace the code-drawn badge glyphs as the store images (#413). The game shows the same medals on earned achievements (#420): `scripts/game_badges.py` cuts each one round and shrinks it to 192 x 192 in `assets/ui/achievements/`. Run it again after redrawing a medal.

## Redrawing

Needs Python 3 and Pillow. Run from `art/game_center/scripts/`:

```
python3 ach_first_win.py          # one achievement, written to ../achievements/
python3 lb_win_rates_1.py         # three leaderboards, written to ../leaderboards/
python3 render_painted.py ../../.. /tmp/painted   # the challenge pictures (and the earlier painted set), into /tmp/painted
```

- `render_painted.py` and `render_badges.py` hold the shared parts: cropping and grading the land paintings, the gold ring, the glyph seals.
- `chars.py` draws the characters (the X and O marks, faces, legs, arms, sparkles); `lbkit.py` adds the cloud players and the leaderboard props.
- `ach_<id>.py` draws one achievement, and `ach_walking.py` the seven from walking in Explore (name the ones to draw after it, or none for all); `lb_*.py` draw the leaderboards in groups.
- The backgrounds are cut from the approved paintings in `art/lands/`, `art/key_art/` and `art/players/`, so a repainted land changes its pictures on the next run.
- Mirrow follows `art/players/paintings/player-mirrow-v2.jpg`. Wisp, Mist, Nimbus and Thunderhead are stand-in cloud faces until they are painted.

The scripts are deterministic: running them reproduces the committed files exactly.
