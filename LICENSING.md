# Licensing

Xoria has two parts with different terms: the code, which is open source, and the game's content, which is not.

| Part | What it covers | Terms |
| --- | --- | --- |
| Code | GDScript, scenes, shaders, tests, tools, workflows, the info site's code | GNU Affero General Public License v3.0 (`LICENSE`) |
| Game content | Pictures, textures, 3D models, animation, music, sound, voices, story and character text, store and key art, under `assets/`, `art/` and `site/` unless a file says otherwise | Copyright 2026 omniship-labs. All rights reserved (see Game content) |
| Fonts | `assets/ui/fonts/` | Each font's own open licence (see Fonts) |
| Third-party code | See Third-party code | Its own licence |
| Name and logo | "Xoria", the Xoria logo and the characters' names and looks | Not licensed (see Name and logo) |

`LICENSE` holds the AGPL text only. Where it and this file differ on what counts as content, this file wins.

## Code

The code is under the GNU Affero General Public License v3.0. You may use, study, change and share it, including for money, as long as you keep it under the same licence and share your source.

The iOS and Vision Pro apps need a dual-licence setup before store submission, because the AGPL clashes with Apple's App Store terms (see `docs/design/04-technical-design.md`, Licence and stores).

## Game content

Game content is not open source. You may download it with the source and use it to build and play Xoria for yourself, and you may show it in videos, streams, reviews and screenshots of the game. You may not copy it into other projects, sell it, or ship it in your own build or copy of the game without written permission from omniship-labs.

If you build your own version of Xoria from this code, replace the content with your own or with content whose licence allows it.

Some content is made with open image, 3D and music models that omniship-labs runs itself. Where the law gives such output no copyright, omniship-labs claims none; nothing here grants rights that do not exist.

### Where content comes from

Every piece of content belongs to omniship-labs or to no one: outputs of open models omniship-labs runs (such as Z-Image-Turbo, TRELLIS.2 and ACE-Step), CC0 or public domain. Nothing under CC BY, NC, or terms where someone else keeps rights. Fonts are the only exception: open source fonts (such as the SIL Open Font Licence) or fonts free to use with attribution, with the licence and credit recorded in the Fonts table.

## Name and logo

The name Xoria, its logo and the characters (Mirrow, Wisp, Mist, Nimbus and Thunderhead, and the earlier Ixen and Olu) identify the official game. A version you build and share from this code must use another name and logo and must not suggest it is the official game.

## Contributions

By opening a pull request you agree that your contribution is under the AGPL-3.0 (code) or the Game content terms above (content), and that omniship-labs may also release it under other terms. That second right is what lets the same code ship in app stores whose terms clash with the AGPL.

## Third-party code

| Component | Where | Licence | Source |
| --- | --- | --- | --- |
| Godot Engine (not vendored, used to build) | | MIT | https://godotengine.org |
| GUT, Godot Unit Test | `addons/gut/` | MIT | https://github.com/bitwes/Gut |
| GameCenterKit 1.0.1 (not vendored: fetched by CI for the iPhone and Mac App Store builds, pinned by checksum) | `addons/gamecenter/` in the iPhone export and the Mac App Store app only | MIT (statically links godot-cpp, MIT) | https://github.com/keremvatandas/godot-ios-gamecenter |

## Fonts

| Font | Path | Licence | Attribution | Source |
| --- | --- | --- | --- | --- |
| Almendra Regular and Bold | `assets/ui/fonts/` (licence in `assets/ui/fonts/OFL.txt`) | SIL OFL 1.1, Reserved Font Name "Almendra", used unmodified | Almendra by Ana Sanfelippo | https://github.com/google/fonts/tree/main/ofl/almendra (downloaded 12 Dec 2026) |
| Space Grotesk (variable, studio card only) | `assets/ui/fonts/SpaceGrotesk-Variable.ttf` (licence in `assets/ui/fonts/SpaceGrotesk-OFL.txt`) | SIL OFL 1.1, used unmodified | Space Grotesk by Florian Karsten | https://github.com/google/fonts/tree/main/ofl/spacegrotesk (downloaded 14 Dec 2026) |
| Inter 4.1 Regular, Medium, SemiBold and Bold (reading font) | `assets/ui/fonts/` (licence in `assets/ui/fonts/Inter-OFL.txt`) | SIL OFL 1.1, used unmodified | Inter by Rasmus Andersson and the Inter Project Authors | https://github.com/rsms/inter/releases/tag/v4.1 (downloaded 12 Dec 2026) |

## Asset record

Record every asset here when it is added, with enough to show its origin later (for generated assets: model, prompt file, seed).

| Asset | Path | Made by or from | Licence or owner | Prompt, seed or link | Approved |
| --- | --- | --- | --- | --- | --- |
| Site and README screenshots (title, play, New game, Explore; title and play on a phone) | `site/screens/` | Captured from the live web build (main at `9c45f1e`) in Chromium at the visual tests' desktop and phone sizes, 22 Dec 2026 | omniship-labs | none, played by hand | Pending |
| Placeholder brand mark (board with X and O) | `site/mark.svg` | Drawn as SVG by Claude for omniship-labs, 12 Dec 2026 | omniship-labs | none, hand-written SVG | Pending |
| Pine wood concepts and 3D piece pictures | `art/lands/pine_wood/paintings/concepts/`, `art/lands/pine_wood/paintings/pieces/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 12 and 13 Dec 2026 | omniship-labs or no one | `art/lands/pine_wood/prompts/pine_wood.batch.json`, seed in each file name | Concepts liked, pieces pending |
| Key art tries | `art/key_art/paintings/`, `art/lands/jungle_falls/paintings/` | Z-Image-Turbo as above; the `grid` versions painted over a layout drawn by `art/key_art/lands/pine_wood/scripts/key_art_layout.py` | omniship-labs or no one | `art/key_art/key_art.batch.json`, seed in each file name | `key-art-v4-grid-rich_s103` liked |
| Players (Ixen, Olu, Mirrow) and playing scenes | `art/players/paintings/` | Z-Image-Turbo as above; scenes assembled by `art/players/scripts/players_scene.py` | omniship-labs or no one | `art/players/players.batch.json`, seed 103 | Ixen v3, Olu v2, Mirrow v2 approved 13 Dec |
| Old pine 3D test renders | `art/lands/pine_wood/renders/tree_test/` | TRELLIS.2-4B (MIT, rev `af44b45f2e`; decoder from TRELLIS-image-large, MIT, rev `25e0d31ffb`; image features by DINOv3 under Meta's DINOv3 licence, accepted by MJ) in `trellis-mac` on MJ's Mac, 13 Dec 2026; the scripted pine is `art/lands/pine_wood/scripts/tree_test.py` | omniship-labs or no one | pictures `piece-pine`, `part-trunk` (s102), `part-branch` from `art/lands/pine_wood/prompts/pine_wood.batch.json` | Pending |
| Pine wood cross and ring | `art/lands/pine_wood/models/pine_wood_marks.blend`, `assets/art/pine_wood/pine_wood_marks.glb` | Built by script in Blender (`art/lands/pine_wood/scripts/pine_wood_marks.py`), after MJ's approved marks picture, 13 Dec 2026 | omniship-labs or no one | none, hand-written script; bark and cut ends are `art/lands/pine_wood/textures/log.png`, and `round.png`, cut from the Z-Image-Turbo pictures `pw-piece-round` s102 and `pw-piece-log` s101 MJ approved (Apache 2.0 model, as above) | Pending |
| Pine wood land | `art/lands/pine_wood/models/pine_wood.blend`, `art/lands/pine_wood/textures/`, `assets/art/pine_wood/pine_wood.glb` and its extracted `pine_wood_*.png` | Built by script in Blender (`art/lands/pine_wood/scripts/pine_wood_land.py`); textures cut and composed (`art/lands/pine_wood/scripts/pine_wood_textures.py`) from Z-Image-Turbo pictures MJ approved (Apache 2.0 model, as above), 13 Dec 2026 | omniship-labs or no one | pictures `pw-piece-pine` s101 (needle fans and trunk, `tufts.png` and `pinetrunk.png`), `pw-part-branch` s101, `pw-piece-log` s101 and s102 and `pw-piece-round` s101 and s102 (`log*.png`, `round*.png`), `pw-part-trunk` s102, `pw-tex-clearing` (`clearing.png`, `mossway.png`) and `pw-tex-path` (`dirtfield.png`) s103 from `art/lands/pine_wood/prompts/pine_wood.batch.json` | Approved by MJ, 13 Dec, after more trees were added |
| Pine wood rebuild: shared palette, smooth shapes, soft peak range, animals | `art/lands/pine_wood/models/pine_wood.blend`, `assets/art/pine_wood/pine_wood.glb` and its extracted `pine_wood_*.png` | Built by script in Blender (`art/lands/pine_wood/scripts/pine_wood_land.py`, with `art/tools/palette.py`, `art/tools/figures.py` and `art/tools/animals.py`), 20 Dec 2026; the textures are the ones above, graded onto the shared palette by `palette.grade_image()` | omniship-labs or no one | none, hand-written scripts; the palette's colours were sampled from the concept `pw-concept-slant` s103 above | Draft, waiting for MJ |
| Snowy ridge concepts | `art/lands/snowy_ridge/paintings/concepts/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 14 Dec 2026 | omniship-labs or no one | `art/lands/snowy_ridge/prompts/snowy_ridge.batch.json`, seed in each file name | Picked by MJ, 14 Dec |
| Snowy ridge land, cross and ring | `art/lands/snowy_ridge/models/`, `art/lands/snowy_ridge/textures/ground.png`, `assets/art/snowy_ridge/` | Built and painted by script (`art/lands/snowy_ridge/scripts/`) in Blender and Pillow, following the approved pictures, 14 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| OmniShip Labs app icon (studio card, `omniship-mark.svg`) | `assets/ui/studio/`, `site/omniship-mark.svg` | From omniship-labs/design-beacon `src/assets`, commit `b08fc09342e5cb2432c2ea72f5bab1057acd4d57`, used unmodified | omniship-labs | none, the studio's own mark | Studio mark |
| Widget land pictures (the nine little lands, and the nine joined as one world), and the iMessage game's copies and app icon | `addons/xoria_native/ios/XoriaWidgets/Assets.xcassets/`, `addons/xoria_native/ios/XoriaMessages/Assets.xcassets/` | Vector shapes drawn by hand in `tools/widgets/land_pictures.py`, rendered to PNG by `tools/widgets/make_pictures.py`, 22 Dec 2026 | omniship-labs | No model used | Look approved by MJ on the canvas, 22 Dec |
| Xoria logo, app icon, favicons, social preview | `assets/ui/logo/`, `site/mark.svg`, `site/wordmark.svg` | Vector shapes drawn by hand in `art/brand/make_logo.py`, lettering from Almendra Bold and Inter Bold turned into outlines | omniship-labs (Name and logo) | No model used | Picked by MJ, 14 Dec |
| Cliff falls concepts and piece pictures | `art/lands/cliff_falls/paintings/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 14 Dec 2026 | omniship-labs or no one | `art/lands/cliff_falls/prompts/cliff_falls.batch.json`, seed in each file name | Concept E (`cf-concept-slant_s103_v2`) and the pieces approved by MJ, 14 Dec |
| Cliff falls land, cross and ring | `art/lands/cliff_falls/models/`, `art/lands/cliff_falls/textures/`, `assets/art/cliff_falls/` | Built by script (`art/lands/cliff_falls/scripts/`) in Blender and Pillow. The slate, wall, cliff and fall textures are cut from the approved Z-Image-Turbo pictures above (14 Dec 2026); the ground and the fields' grass, flowers, ferns and stones are made by script, 22 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Rust wastes concepts and piece pictures | `art/lands/rust_wastes/paintings/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 14 Dec 2026; the rolling concepts paint over a Blender layout render (`art/lands/rust_wastes/scripts/rust_wastes_layout.py`) | omniship-labs or no one | `art/lands/rust_wastes/prompts/rust_wastes.batch.json`, seed in each file name | Concept E (`rw-concept-rolling-loose_s103`) and the pipe and gear marks approved by MJ, 14 Dec |
| Rust wastes land, cross and ring | `art/lands/rust_wastes/models/`, `art/lands/rust_wastes/textures/`, `assets/art/rust_wastes/` | Built by script (`art/lands/rust_wastes/scripts/`) in Blender and Pillow. The rust, gear, wall and sand textures are cut from the approved Z-Image-Turbo pictures above; the ground is painted by script, 14 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Blossom hills concepts and piece pictures | `art/lands/blossom_hills/paintings/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 15 Dec 2026; the concepts paint over Blender layout renders (`art/lands/blossom_hills/scripts/blossom_hills_layout.py`) | omniship-labs or no one | `art/lands/blossom_hills/prompts/blossom_hills.batch.json`, seed in each file name | Concept K (`bh-garden-stream_s105`) picked by MJ, 15 Dec; piece pictures pending |
| Blossom hills land, cross and ring | `art/lands/blossom_hills/models/`, `art/lands/blossom_hills/textures/`, `assets/art/blossom_hills/` | Built by script (`art/lands/blossom_hills/scripts/`) in Blender and Pillow. The blossom, bark, moss, gravel, wreath and almond flower textures are cut from the Z-Image-Turbo pictures above; the ground and petals are painted by script, 15 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Village green concepts, mark and texture pictures | `art/lands/village_green/paintings/`, `art/lands/village_green/textures/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 15 Dec 2026; the farm and paddy concepts paint over a Blender layout render (`art/lands/village_green/scripts/village_green_layout.py`) | omniship-labs or no one | `art/lands/village_green/prompts/village_green.batch.json`, seed in each file name | Concept K (`vg-farm-free_s101`) and the hay and reed marks approved by MJ, 15 Dec |
| Village green land, cross and ring | `art/lands/village_green/models/`, `art/lands/village_green/textures/`, `assets/art/village_green/` | Built by script (`art/lands/village_green/scripts/`) in Blender and Pillow. Stone, thatch and reed textures are cut from the Z-Image-Turbo pictures above; the hay strands (15 Dec 2026), the ground and all the crops (22 Dec 2026) are made by script | omniship-labs or no one | none, hand-written scripts | Pending |
| Pirate cove concepts and piece pictures | `art/lands/pirate_cove/paintings/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 15 Dec 2026; the raft concepts paint over a Blender layout render (`art/lands/pirate_cove/scripts/pirate_cove_layout.py`) | omniship-labs or no one | `art/lands/pirate_cove/prompts/pirate_cove.batch.json`, seed in each file name | Concepts and the plank cross and rope ring approved by MJ, 15 Dec |
| Pirate cove land, cross and ring | `art/lands/pirate_cove/models/`, `art/lands/pirate_cove/textures/`, `assets/art/pirate_cove/` | Built by script (`art/lands/pirate_cove/scripts/`) in Blender and Pillow. The wood and rope textures are cut from the approved Z-Image-Turbo pictures above, the fall texture is the cliff falls one, and the sand is painted by script, 15 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Jungle falls concepts, mark and texture pictures | `art/lands/jungle_falls/paintings/`, `art/lands/jungle_falls/textures/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 15 Dec 2026; the concepts paint over a Blender layout render (`art/lands/jungle_falls/scripts/jungle_falls_layout.py`) | omniship-labs or no one | `art/lands/jungle_falls/prompts/jungle_falls.batch.json`, seed in each file name | Concept D (`jf-concept-ruins_s103`) and the column and stone ring marks approved by MJ, 15 Dec |
| Jungle falls land, cross and ring | `art/lands/jungle_falls/models/`, `art/lands/jungle_falls/textures/`, `assets/art/jungle_falls/` | Built by script (`art/lands/jungle_falls/scripts/`) in Blender and Pillow. Stone, wall, rock, bark, leaf, palm, fern and mark stone textures and the fall are cut from the Z-Image-Turbo pictures above; the ground layout is painted by script, 15 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Standing stones concepts, mark and texture pictures | `art/lands/standing_stones/paintings/`, `art/lands/standing_stones/textures/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 15 Dec 2026; the concepts paint over a Blender layout render (`art/lands/standing_stones/scripts/standing_stones_layout.py`) | omniship-labs or no one | `art/lands/standing_stones/prompts/standing_stones.batch.json`, seed in each file name | The limestone slabs by day (`ss-c-day_s103`) with the night mood of `ss-b-night_s103` approved by MJ, 15 Dec |
| Standing stones land, cross and ring | `art/lands/standing_stones/models/`, `art/lands/standing_stones/textures/`, `assets/art/standing_stones/` | Built by script (`art/lands/standing_stones/scripts/`) in Blender and Pillow. Limestone, heath, path, stone, heather and gorse textures are cut from the Z-Image-Turbo pictures above; the ground layout and the runes are drawn by script, 15 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Island edge and round-island concepts, edge texture pictures | `art/island/paintings/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 16 Dec 2026; the edge concepts paint over an in-game picture of the board (`art/island/paintings/concepts/xoria_edge_*.png`), the round ones over a Blender layout (`xoria_round_29.png`, `art/island/scripts/round_layout.py`) | omniship-labs or no one | `art/island/prompts/edge_concepts.batch.json` (seeds 101 to 103), `art/island/prompts/island.batch.json` (seed 101) | Concept C (`edge-lands_s103`) and R2 (`round-island_s102`) picked by MJ, 16 Dec |
| Island under the board and the fill out to its rim | `art/island/models/`, `art/island/textures/`, `assets/art/island/` | Built by script (`art/island/scripts/`) in Blender and Pillow from the lands' own models; the edge textures are the Z-Image-Turbo pictures above, made to repeat, 16 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Pending |
| Game Center achievement, leaderboard and challenge pictures | `art/game_center/` | Drawn by script in Pillow (`art/game_center/scripts/`); backgrounds cut and graded from the approved paintings in `art/lands/`, `art/key_art/` and `art/players/` (Z-Image-Turbo, as above), 18 Dec 2026 | omniship-labs or no one | none, hand-written scripts | Picked by MJ one by one, 18 Dec |
| In-game achievement badges | `assets/ui/achievements/` | The achievement medals from `art/game_center/achievements/`, cut round and shrunk to 192 px by `art/game_center/scripts/game_badges.py` (Pillow), 19 Dec 2026 | omniship-labs or no one | none, hand-written script | The same medals as Game Center |
