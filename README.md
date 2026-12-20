# Xoria: Ultimate Tic Tac Toe

[![build](https://github.com/omniship-labs/xoria/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/omniship-labs/xoria/actions/workflows/build.yml)
[![nightly](https://github.com/omniship-labs/xoria/actions/workflows/nightly.yml/badge.svg)](https://github.com/omniship-labs/xoria/releases)
[![Code licence: AGPL-3.0](https://img.shields.io/badge/code-AGPL--3.0-blue)](LICENSE)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white)](https://godotengine.org)

Ultimate tic-tac-toe played across nine lands of one living, painted 3D world. Each small board is a land, a drone camera flies you between them, and the world reacts to every move.

![Xoria title screen](site/screens/title-desktop.png)

> **Status: early access, not released yet.** You can play the latest build of main in your browser at https://xoria.omniship.dev/. Nightly builds for web, macOS, Windows, Linux, Android and iPhone are on the [Releases page](https://github.com/omniship-labs/xoria/releases), and iPhone builds also go to TestFlight. Nothing is in an app store yet.

## The game

Nine small tic-tac-toe boards sit inside one big board. The cell you play in a small board decides which small board your opponent must play in next. Win three small boards in a row to win the game. The full rules are in [`docs/design/01-game-design.md`](docs/design/01-game-design.md).

- **One painted world:** nine lands, each with its own flavour, its own marks and its own way of showing a win. A drone camera flies you from land to land between turns, and a mini map shows the last move.
- **Play your way:** two people on one device, against the computer, with a friend nearby, or with a friend far away.
- **Computer opponents** from easy to expert, with their own personalities, including Mirrow, which learns from your games.
- **Explore and photo mode:** fly the world freely and take pictures.
- **Achievements and win rates,** a Light and a Dark theme, and settings for sound, text size, high contrast and motion.
- **Phones first-class:** safe areas, foldables, compact menus on small screens, a battery saver, and Game Center sign-in on iPhone.

## Roadmap

Work is planned as play modes, each a [milestone](https://github.com/omniship-labs/xoria/milestones):

| Play mode | State |
| --- | --- |
| 1. Local play | Built: two players on one device |
| 2. Against the computer | Built: computer opponents and Mirrow |
| 3. Explore and photo mode | Built, still being polished |
| 4. Nearby play | Built; to be tested on more real devices |
| Online play | Friends far away through a relay server; screens and invite links are in, still being finished |
| 5. Headsets | Later: Meta Quest, then Apple Vision Pro |

The work is split into four tracks (game, computer players, graphics, audio), each with an epic and a label. See the [project board](https://github.com/orgs/omniship-labs/projects/2) and [`docs/design/08-production-plan.md`](docs/design/08-production-plan.md).

## Build and run from source

1. Install [Godot 4.8](https://godotengine.org/download) (standard build, GDScript only).
2. Clone this repository and open `project.godot` in Godot, or run it from a terminal:

   ```sh
   git clone https://github.com/omniship-labs/xoria.git
   cd xoria
   godot --path .
   ```

3. Run the tests (GUT, headless):

   ```sh
   godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
   ```

Export settings for web, macOS, Windows, Linux, Android and iOS are in `export_presets.cfg`.

## Repository layout

| Path | What is there |
| --- | --- |
| `core/` | Rules, board, scoreboard, settings and computer players (`core/ai/`), with no scene code |
| `game/` | Scenes and scripts: camera, world, marks, screens, input, audio |
| `net/` | Nearby and online play: transports, lobby, join codes, invite links, relay client |
| `server/` | The relay server for online play |
| `tools/` | Scripts for builds, brand art and checks |
| `assets/` | Game content used at run time: models, textures, fonts, sound |
| `art/` | Source art: prompts, paintings, Blender files and the scripts that build them |
| `tests/` | GUT tests and visual screenshot tests (`tests/visual/`) |
| `docs/design/` | Design documents: rules, art bible, story, technical design, UX and audio |
| `site/` | The info site, privacy page and install banner |
| `.github/` | CI workflows and templates |

## Builds and releases

Everything runs in GitHub Actions on Linux runners; Godot exports web, macOS, Windows, Linux, Android and the iOS Xcode project from Linux; a macOS runner checks that the Xcode project compiles. To put a build on your phone, see [`docs/phones.md`](docs/phones.md).

| Channel | When | Where |
| --- | --- | --- |
| Test | Every pull request and push to main (`build.yml`) | Web build and phone builds (Android APK, iOS Xcode project) as run artifacts (not hosted) |
| Nightly | Daily at 03:00 UTC when main changed, or by hand (`nightly.yml`) | A prerelease on the Releases page with all six builds; the newest 3 are kept |
| Stable | Push a tag like `v0.1.0` on main (`release.yml`) | A draft Release with all six builds (web zip included) |

- All three channels share `build-xoria.yml`. Every channel runs the tests the same way: the GUT suite in six parallel shards (`tools/ci/shard_tests.py`) next to the exports, and nightly and stable publish nothing until every test passed.
- Versions come from tags only: CI stamps `application/config/version` in `project.godot` on every build (test builds read like `0.1.0-dev.42.ab12cd3`).
- Every push to main puts its web build live at https://xoria.omniship.dev/ (`pages.yml`, called from `build.yml`). The info page in `site/` (pitch, screenshots, press kit, links to source and Releases) is at https://xoria.omniship.dev/about/, together with `omniship-project.json` for the omniship-labs homepage, made from `project.config.json`.
- Pull requests that can change what the game shows (scenes, assets, the rules and settings behind the screens, nearby play, project and export settings) also get visual tests (`visual.yml`): screenshots of the web build at desktop and phone sizes, base against head, posted as a PR comment. Other pull requests skip them to save runners. Each push to main caches its own screenshots, which pull requests on that commit reuse as their base.
- Windows builds are unsigned. The macOS zip on the Releases page is signed with Developer ID and notarized once those secrets are set (docs/signing.md); until then it is ad-hoc signed and needs right-click, Open the first time. The Android APK is signed with a throwaway key made for each build until a release key is added as the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets, so uninstall the old build before installing a new one.

## Contributing

Bug reports and ideas are welcome in [issues](https://github.com/omniship-labs/xoria/issues). Before a pull request, read [`CONTRIBUTING.md`](CONTRIBUTING.md) and [`AGENTS.md`](AGENTS.md). To report a security problem, see [`SECURITY.md`](SECURITY.md).

## Licence

- **Code:** [GNU AGPL-3.0](LICENSE).
- **Art, sound and story:** copyright omniship-labs, all rights reserved.
- **Fonts and third-party code:** their own open licences.
- **Name and logo:** "Xoria", its logo and its characters are not licensed for other builds.

The details, the font credits and the asset record are in [`LICENSING.md`](LICENSING.md).

---

Made by [omniship-labs](https://github.com/omniship-labs).
