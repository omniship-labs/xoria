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
| Almendra (not yet added) | `assets/ui/` once added | SIL OFL 1.1 | Almendra by Ana Sanfelippo | https://fonts.google.com/specimen/Almendra |

### Other assets

Record every asset here when it is added, with enough to show its origin later (for generated assets: model, prompt file, seed).

| Asset | Path | Made by or from | Licence or owner | Prompt, seed or link | Approved by MJ |
| --- | --- | --- | --- | --- | --- |
| Pages screenshots (title, New game, phone title) | `site/screens/` | Captured from the game's web build by the visual tests, 12 Dec 2026 | MJ | `tests/visual/shots.mjs` | Pending |
| Placeholder brand mark (board with X and O) | `site/mark.svg` | Drawn as SVG by Claude for MJ, 12 Dec 2026 | MJ | none, hand-written SVG | Pending |
