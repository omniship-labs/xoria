# Visual tests

Screenshot tests of Xoria's web build, run by `.github/workflows/visual.yml` on every pull request. CI builds the PR's base and head, opens each in Chromium at a desktop and a phone size, screenshots the screens listed in `shots.mjs`, and posts a comment with what changed (base, head and a diff image). They are report-only for now, because the world is animated; a crash or an error in the browser console does fail the run.

Run locally after a web export:

```sh
godot --headless --path . --export-release Web build/web/index.html
cd tests/visual
npm ci && npx playwright install chromium
XORIA_WEB_DIR=../../build/web npx playwright test
```

Add a screen by adding an entry to `shots.mjs`. Each viewport loads the game once and visits the shots in order, so a new shot starts where the one before it left off.
