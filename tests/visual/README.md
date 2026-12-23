# Visual tests

Screenshot tests of Xoria's web build, run by `.github/workflows/visual.yml` on main, and on pull requests with the `screenshots` label that can change what the game shows (the paths are listed there). CI builds the PR's base and head, opens each in Chromium at a desktop and a phone size, screenshots the screens listed in `shots.mjs`, and posts a comment with what changed (base, head and a diff image). They are report-only for now, because the world is animated; a crash or an error in the browser console does fail the run.

Run locally after a web export:

```sh
godot --headless --path . --export-release Web build/web/index.html
cd tests/visual
npm ci && npx playwright install chromium
XORIA_WEB_DIR=../../build/web npx playwright test
```

Add a screen by adding an entry to a route in `shots.mjs`. Each route loads the game afresh and visits its shots in order, so a new shot starts where the one before it left off. CI runs every route in its own job; locally all routes run one after the other, or one with `XORIA_ROUTE=<index>`.
