# Licensing

## Code

Xoria's code is under the GNU Affero General Public License v3.0 (`LICENSE`). The iOS and Vision Pro apps need a dual-licence setup before store submission (see `docs/design/04-technical-design.md`, Licence and stores).

Third-party code shipped in this repo:

| Component | Where | Licence | Source |
| --- | --- | --- | --- |
| Godot Engine (not vendored, used to build) | | MIT | https://godotengine.org |
| GUT, Godot Unit Test | `addons/gut/` | MIT | https://github.com/bitwes/Gut |

## Assets

The rule (`AGENTS.md`): every asset is MJ's or no one's. Outputs of open models MJ runs, CC0 or public domain. Nothing under CC BY, NC, or terms where someone else keeps rights. Fonts are the exception: open source fonts (such as the SIL Open Font Licence) or fonts free to use with attribution, with the licence and credit recorded in the Fonts table below (MJ, 12 Dec).

### Fonts

| Font | Path | Licence | Attribution | Source |
| --- | --- | --- | --- | --- |
| Almendra Regular and Bold | `assets/ui/fonts/` (licence in `assets/ui/fonts/OFL.txt`) | SIL OFL 1.1, Reserved Font Name "Almendra", used unmodified | Almendra by Ana Sanfelippo | https://github.com/google/fonts/tree/main/ofl/almendra (downloaded 12 Dec 2026) |
| Inter 4.1 Regular, Medium, SemiBold and Bold (reading font) | `assets/ui/fonts/` (licence in `assets/ui/fonts/Inter-OFL.txt`) | SIL OFL 1.1, used unmodified | Inter by Rasmus Andersson and the Inter Project Authors | https://github.com/rsms/inter/releases/tag/v4.1 (downloaded 12 Dec 2026) |

### Other assets

Record every asset here when it is added, with enough to show its origin later (for generated assets: model, prompt file, seed).

| Asset | Path | Made by or from | Licence or owner | Prompt, seed or link | Approved by MJ |
| --- | --- | --- | --- | --- | --- |
| Pages screenshots (title, New game, phone title) | `site/screens/` | Captured from the game's web build by the visual tests, 12 Dec 2026 | MJ | `tests/visual/shots.mjs` | Pending |
| Placeholder brand mark (board with X and O) | `site/mark.svg` | Drawn as SVG by Claude for MJ, 12 Dec 2026 | MJ | none, hand-written SVG | Pending |
| Pine wood concepts and 3D piece pictures | `art/lands/pine_wood/paintings/concepts/`, `art/lands/pine_wood/paintings/pieces/` | Z-Image-Turbo (Apache 2.0, rev `f332072aa7`, Q4 GGUF) in ComfyUI on MJ's Mac, 12 and 13 Dec 2026 | MJ or no one | `art/lands/pine_wood/prompts/pine_wood.batch.json`, seed in each file name | Concepts liked, pieces pending |
| Key art tries | `art/key_art/paintings/`, `art/lands/jungle_falls/paintings/` | Z-Image-Turbo as above; the `grid` versions painted over a layout drawn by `art/key_art/lands/pine_wood/scripts/key_art_layout.py` | MJ or no one | `art/key_art/key_art.batch.json`, seed in each file name | `key-art-v4-grid-rich_s103` liked |
| Players (Ixen, Olu, Mirrow) and playing scenes | `art/players/paintings/` | Z-Image-Turbo as above; scenes assembled by `art/players/scripts/players_scene.py` | MJ or no one | `art/players/players.batch.json`, seed 103 | Ixen v3, Olu v2, Mirrow v2 approved 13 Dec |
| Old pine 3D test renders | `art/lands/pine_wood/renders/tree_test/` | TRELLIS.2-4B (MIT, rev `af44b45f2e`; decoder from TRELLIS-image-large, MIT, rev `25e0d31ffb`; image features by DINOv3 under Meta's DINOv3 licence, accepted by MJ) in `trellis-mac` on MJ's Mac, 13 Dec 2026; the scripted pine is `art/lands/pine_wood/scripts/tree_test.py` | MJ or no one | pictures `piece-pine`, `part-trunk` (s102), `part-branch` from `art/lands/pine_wood/prompts/pine_wood.batch.json` | Pending |
| Pine wood cross and ring | `art/lands/pine_wood/models/pine_wood_marks.blend`, `assets/art/pine_wood/pine_wood_marks.glb` | Built by script in Blender (`art/lands/pine_wood/scripts/pine_wood_marks.py`), after MJ's approved marks picture, 13 Dec 2026 | MJ or no one | none, hand-written script; bark and cut ends are `art/lands/pine_wood/textures/log.png`, and `round.png`, cut from the Z-Image-Turbo pictures `pw-piece-round` s102 and `pw-piece-log` s101 MJ approved (Apache 2.0 model, as above) | Pending |
| Pine wood land | `art/lands/pine_wood/models/pine_wood.blend`, `art/lands/pine_wood/textures/`, `assets/art/pine_wood/pine_wood.glb` and its extracted `pine_wood_*.png` | Built by script in Blender (`art/lands/pine_wood/scripts/pine_wood_land.py`); textures cut and composed (`art/lands/pine_wood/scripts/pine_wood_textures.py`) from Z-Image-Turbo pictures MJ approved (Apache 2.0 model, as above), 13 Dec 2026 | MJ or no one | pictures `pw-piece-pine` s101 (needle fans and trunk, `tufts.png` and `pinetrunk.png`), `pw-part-branch` s101, `pw-piece-log` s101 and s102 and `pw-piece-round` s101 and s102 (`log*.png`, `round*.png`), `pw-part-trunk` s102, `pw-tex-clearing` (`clearing.png`, `mossway.png`) and `pw-tex-path` (`dirtfield.png`) s103 from `art/lands/pine_wood/prompts/pine_wood.batch.json` | Approved by MJ, 13 Dec, after more trees were added |
