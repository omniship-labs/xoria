# Xoria: Ultimate Tic Tac Toe

Ultimate tic-tac-toe played across nine lands of one living, painted 3D world, built in Godot 4.7 with GDScript, for omniship-labs.

- Start with `AGENTS.md`, then "At a glance" in `docs/design/01-game-design.md`.
- The work is tracked in GitHub issues: four track labels with an epic each, and one milestone per play mode.
- Tests: GUT, run headless with `godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json`. CI runs them on every pull request.

## Builds and releases

Everything runs in GitHub Actions on Linux runners; Godot exports web, macOS, Windows and Linux from Linux.

| Channel | When | Where |
| --- | --- | --- |
| Test | Every pull request and push to main (`build.yml`) | Web build as a run artifact (not hosted) |
| Nightly | Daily at 03:00 UTC when main changed, or by hand (`nightly.yml`) | A prerelease on the Releases page with all four builds; the newest 3 are kept |
| Stable | Push a tag like `v0.1.0` on main (`release.yml`) | A draft Release with all four builds (web zip included). From v1.0.0, publishing it also puts the web build at https://omniship.dev/xoria/play/ |

- All three channels share `build-xoria.yml`. Export settings are in `export_presets.cfg`.
- Versions come from tags only: CI stamps `application/config/version` in `project.godot` on every build (test builds read like `0.1.0-dev.42.ab12cd3`).
- No hosting before 1.0.0 (MJ, 12 Dec 2026): builds ship only as GitHub Releases. The info site in `site/` (pitch, screenshots, press kit, links to source and Releases) deploys to https://omniship.dev/xoria/ through GitHub Actions (`pages.yml`) with `omniship-project.json` for the org homepage, made from `project.config.json`. From v1.0.0 the latest stable web build is added at `/xoria/play/`.
- Every pull request also gets visual tests (`visual.yml`, `tests/visual/`): screenshots of the web build at desktop and phone sizes, base vs head, posted as a PR comment.
- Builds are unsigned for now: macOS is ad-hoc signed and Windows is unsigned. Signing secrets would go in the `release` and `nightly` environments.

Licensing: the code is AGPL-3.0 (`LICENSE`); art, sound and story are all rights reserved. Details, fonts and the asset record: `LICENSING.md`.
