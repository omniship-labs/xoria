import { defineConfig } from '@playwright/test';

/**
 * Screenshot tests of Xoria's web export.
 *
 * XORIA_WEB_DIR points at an unzipped web build (build/web after a local
 * export, or the xoria-*-web.zip from CI). Playwright serves it, opens it in
 * Chromium with software WebGL, and saves one PNG per shot and viewport into
 * screenshots/. There are no committed baselines: CI (.github/workflows/
 * visual.yml) captures the PR's base and head in the same run, on the same
 * machine, and compare.mjs diffs them. Same pattern as eyeread.in.
 */
const PORT = Number(process.env.XORIA_PORT) || 4380;
const WEB_DIR = process.env.XORIA_WEB_DIR || '../../build/web';

export default defineConfig({
  testDir: '.',
  testMatch: '*.spec.mjs',
  fullyParallel: false,
  workers: 1,
  forbidOnly: !!process.env.CI,
  retries: 0,
  // CI draws the game in software at several seconds a frame: a click and a
  // screenshot can take three minutes there, so each shot gets six.
  timeout: 360_000,
  reporter: process.env.CI ? [['list'], ['html', { open: 'never' }]] : 'list',
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    trace: 'retain-on-failure',
    launchOptions: {
      // Optional: use an installed Chrome instead of Playwright's Chromium.
      executablePath: process.env.XORIA_CHROME || undefined,
      // Godot's web build needs WebGL 2. CI runners have no GPU, so use
      // Chromium's software renderer.
      args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
    },
  },
  projects: [
    { name: 'desktop', use: { viewport: { width: 1280, height: 800 } } },
    { name: 'phone', use: { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, hasTouch: true, isMobile: true } },
  ],
  webServer: {
    command: `python3 -m http.server ${PORT} --bind 127.0.0.1 --directory "${WEB_DIR}"`,
    url: `http://127.0.0.1:${PORT}/index.html`,
    reuseExistingServer: !process.env.CI,
    timeout: 30_000,
  },
});
