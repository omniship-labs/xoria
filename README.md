<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/ui/logo/wordmark-on-dark.svg">
    <img src="assets/ui/logo/wordmark-on-light.svg" alt="Xoria: Ultimate Tic Tac Toe" width="460">
  </picture>
</p>

<p align="center">
  <a href="https://xoria.omniship.dev/">Play in your browser</a> ·
  <a href="https://github.com/omniship-labs/xoria/releases">Download</a> ·
  <a href="docs/design/01-game-design.md">Design</a> ·
  <a href="CONTRIBUTING.md">Contributing</a> ·
  <a href="https://xoria.omniship.dev/about/">About and press kit</a>
</p>

<p align="center">
  <a href="https://github.com/omniship-labs/xoria/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/omniship-labs/xoria/build.yml?branch=main&label=build&logo=githubactions&logoColor=white" alt="Build status"></a>
  <a href="https://github.com/omniship-labs/xoria/releases"><img src="https://img.shields.io/github/v/release/omniship-labs/xoria?include_prereleases&label=nightly&logo=github" alt="Latest nightly build"></a>
  <a href="https://xoria.omniship.dev/"><img src="https://img.shields.io/website?url=https%3A%2F%2Fxoria.omniship.dev&label=web%20build&up_message=live" alt="Web build live"></a>
  <a href="https://godotengine.org"><img src="https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white" alt="Godot 4.8"></a>
  <img src="https://img.shields.io/badge/platforms-web%20%7C%20iOS%20%7C%20Android%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux-lightgrey" alt="Platforms: web, iOS, Android, macOS, Windows, Linux">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-blue" alt="Code licence: AGPL-3.0"></a>
</p>

Xoria is ultimate tic-tac-toe played on a 3D world of nine lands. Each small board is a land, a drone camera flies you between them, and every move decides where the other player goes next.

<p align="center">
  <img src="site/screens/play-desktop.jpg" alt="A game in progress: crosses and rings made of hay lie on the fields of a farm village, and a small map shows the next move goes there" width="860">
</p>

<table align="center">
  <tr>
    <td align="center"><img src="site/screens/title-desktop.jpg" alt="Xoria title screen over the nine lands, with Play, Explore, Achievements and Settings" width="330"><br><sub>Title screen</sub></td>
    <td align="center"><img src="site/screens/explore-desktop.jpg" alt="Explore mode: flying the drone over the lands" width="330"><br><sub>Explore and photo mode</sub></td>
    <td align="center"><img src="site/screens/play-phone.jpg" alt="A game on a phone, with the map of nine lands at the top" width="96"><br><sub>On a phone</sub></td>
  </tr>
</table>

<p align="center"><sub>Screenshots of the web build, 22 December 2026.</sub></p>

> **Status: early access, not released yet.** You can play it in your browser at https://xoria.omniship.dev/, and the newest nightly at https://xoria.omniship.dev/latest/. Nightly builds for web, macOS, Windows, Linux, Android and iPhone are on the [Releases page](https://github.com/omniship-labs/xoria/releases), and iPhone builds also go to TestFlight. Nothing is in an app store yet.

## The game

Nine small tic-tac-toe boards, the lands, sit inside one big board. Three in a row wins a land. The field you play inside a land decides which land your opponent must play in next; if that one is won or full, they may play in any open land. Win three lands in a row to win the game. The full rules are in [`docs/design/01-game-design.md`](docs/design/01-game-design.md).

- **One painted world:** nine lands, each with its own flavour, its own marks and its own way of showing a win. A drone camera flies you from land to land between turns, and a mini map shows the last move.
- **Play your way:** against the computer, or with a friend, Offline on one device or Online on their own device. Online finds a friend close by over Wi-Fi or Bluetooth, or reaches one far away through an invite link or a 6-letter code, and picks the way by itself. A game waits while a friend is away, so it can be played a turn a day.
- **Five computer opponents:** Wisp, Mist, Nimbus and Thunderhead, from easy to very hard, and Mirrow, which learns from your games.
- **Explore and photo mode:** fly the world freely and take pictures.
- **Achievements and win rates,** a Light and a Dark theme and one that follows the real sky, and settings for text size, high contrast and motion.
- **Phones first-class:** safe areas, foldables, compact menus on small screens and a battery saver. On iPhone: Game Center achievements and leaderboards, the share sheet, invite links that open the app, and a notification when it's your turn.

## Roadmap

Work is planned as play modes, each a [milestone](https://github.com/omniship-labs/xoria/milestones):

| Milestone | State |
| --- | --- |
| M1 Local play on one device | Built |
| M2 Against the computer | Built: all five opponents, Mirrow included |
| M3 Explore and photo mode | Built, still being polished |
| M4 Nearby play | Built, with Bluetooth on iPhone, iPad, Android, Windows, Mac and Linux; to be tested on more real devices |
| M6 Online play | Built: friends far away through the relay server, invite links and achievements. Still to come on Android: turn alerts |
| M5 Headsets | After the first release: Meta Quest, then Apple Vision Pro |

Players see nearby and online play as one choice, Online. Online play comes before headsets.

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
| `server/` | The relay server for online play (`server/relay`, a Cloudflare Worker at xoria-relay.omniship.dev) |
| `tools/` | Scripts for builds, brand art and checks |
| `assets/` | Game content used at run time: models, textures, fonts, sound |
| `art/` | Source art: prompts, paintings, Blender files and the scripts that build them |
| `tests/` | GUT tests and visual screenshot tests (`tests/visual/`) |
| `docs/design/` | Design documents: rules, art bible, story, technical design, UX and audio |
| `docs/` | Also: putting a build on your phone (`phones.md`), signing the Mac download (`signing.md`), the App Store listing (`store/`) and the land import format |
| `site/` | The about page, privacy page and install banner |
| `addons/` | The test framework and the native code for iPhone and iPad |
| `.github/` | CI workflows and templates |

## Builds and releases

Everything runs in GitHub Actions on Linux runners; Godot exports web, macOS, Windows, Linux, Android and the iOS Xcode project from Linux; a macOS runner checks that the Xcode project compiles. To put a build on your phone, see [`docs/phones.md`](docs/phones.md).

| Channel | When | Where |
| --- | --- | --- |
| Test | Every pull request and push to main (`build.yml`) | One run artifact with the web build, Android APK and iOS Xcode project (not hosted). Checks still going stop when the pull request is merged or closed |
| Nightly | Daily at 03:00 UTC when main changed, or by hand (`nightly.yml`) | A prerelease on the Releases page with all six builds (the newest 3 are kept), and the iPhone build on TestFlight |
| Stable | Push a tag like `v0.1.0` on main (`release.yml`) | A draft Release with all six builds (web zip included), and the iPhone build on TestFlight |

- All three channels share `build-xoria.yml`. Pull requests, main and stable builds run the tests the same way: the GUT suite in six parallel shards (`tools/ci/shard_tests.py`) next to the exports, and a stable release opens nothing until every test passed. Nightly runs no tests of its own: it builds the newest commit on main whose tests passed (`tools/ci/pick_tested.mjs`), waiting for tests still running. Tick "Build the newest commit even if its tests failed" when running it by hand to skip that check.
- Versions come from tags: test builds carry the patch after the latest stable one. CI stamps `application/config/version` in `project.godot` on every build (test builds read like `1.0.1-dev.600364`, nightlies like `1.0.1-nightly.600364`, pull requests like `1.0.1-pr.648.ab12cd3`). About shows the short form on every platform, such as `1.0.1 (600364)`. The number goes up by one with each merge to main, so the same number on the website and TestFlight means the same code.
- https://xoria.omniship.dev/ is the web build of the newest published stable Release and https://xoria.omniship.dev/latest/ that of the newest nightly; until a stable Release is published, both are the nightly (`pages.yml`, after each push to main and each nightly). The info page in `site/` (pitch, screenshots, press kit, links to source and Releases) is at https://xoria.omniship.dev/about/, together with `omniship-project.json` for the omniship-labs homepage, made from `project.config.json`.
- Pull requests that can change what the game shows (scenes, assets, the rules and settings behind the screens, nearby play, project and export settings) can also get visual tests (`visual.yml`) when you add the `screenshots` label: screenshots of the web build at desktop and phone sizes, base against head, posted as a PR comment. Without the label they don't run, to save runners. Each push to main caches its own screenshots, which pull requests on that commit reuse as their base.
- The relay server deploys on its own when `server/relay` changes on main (`relay.yml`).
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
