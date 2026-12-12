# Xoria: Ultimate Tic Tac Toe

Ultimate tic-tac-toe played across nine lands of one living, painted 3D world, built in Godot 4.7 with GDScript, for omniship-labs.

- Start with `AGENTS.md`, then "At a glance" in `docs/design/01-game-design.md`.
- The work is tracked in GitHub issues: four track labels with an epic each, and one milestone per play mode.
- Tests: GUT, run headless with `godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json`. CI runs them on every pull request.

## Builds and releases

Everything runs in GitHub Actions on Linux runners; Godot exports web, macOS, Windows and Linux from Linux.

| Channel | When | Where |
| --- | --- | --- |
| Test | Every pull request and push to main (`build.yml`) | Web build as a run artifact; main goes live at https://omniship-labs.github.io/xoria/next/ |
| Glimpse | Daily at 03:00 UTC when main changed, or by hand (`glimpse.yml`) | A prerelease on the Releases page with all four builds; the newest 3 are kept |
| Stable | Push a tag like `v0.1.0` on main (`release.yml`) | A draft Release with all four builds; publishing it puts the web build at https://omniship-labs.github.io/xoria/ |

- All three channels share `build-xoria.yml`. Export settings are in `export_presets.cfg`.
- Versions come from tags only: CI stamps `application/config/version` in `project.godot` on every build (test builds read like `0.1.0-dev.42.ab12cd3`).
- Pages deploys through GitHub Actions (`pages.yml`), which also writes `omniship-project.json` for the org homepage from `project.config.json`.
- Every pull request also gets visual tests (`visual.yml`, `tests/visual/`): screenshots of the web build at desktop and phone sizes, base vs head, posted as a PR comment.
- Builds are unsigned for now: macOS is ad-hoc signed and Windows is unsigned. Signing secrets would go in the `release` and `glimpse` environments.

Code licence: AGPL-3.0 (`LICENSE`). Asset licences: `LICENSING.md`.
