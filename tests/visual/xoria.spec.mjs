import { test, expect } from '@playwright/test';
import { mkdir } from 'node:fs/promises';
import { ROUTES } from './shots.mjs';

const OUT = process.env.XORIA_SCREENSHOTS_DIR || 'screenshots';

// XORIA_ROUTE picks one route (CI runs each in its own job); unset runs them
// all, one after the other.
const ONLY = process.env.XORIA_ROUTE;
if (ONLY !== undefined && !ROUTES[Number(ONLY)]) {
  throw new Error(`XORIA_ROUTE=${ONLY}: there are routes 0 to ${ROUTES.length - 1}`);
}

// Each route is one game, visiting its shots in order (see shots.mjs): a shot
// that fails skips the ones after it, since they start where it left off.
test.describe.configure({ mode: 'serial' });

ROUTES.forEach((route, index) => {
  if (ONLY !== undefined && Number(ONLY) !== index) return;

  test.describe(`route ${index}`, () => {
    let page;
    let canvas;
    let box;
    const errors = [];

    test.beforeAll(async ({ browser }, testInfo) => {
      // Starting the game in CI's software renderer takes one to two minutes.
      testInfo.setTimeout(300_000);
      errors.length = 0;
      const { viewport, deviceScaleFactor, hasTouch, isMobile, baseURL } = testInfo.project.use;
      page = await browser.newPage({ viewport, deviceScaleFactor, hasTouch, isMobile, baseURL });
      page.on('pageerror', (err) => errors.push(String(err)));
      page.on('console', (msg) => {
        if (msg.type() === 'error') errors.push(msg.text());
      });
      // ?full: software drawing is slow, and the game would leave things out.
      await page.goto('/index.html?full');
      canvas = page.locator('#canvas');
      await expect(canvas).toBeVisible();
      // Godot's default page shows #status while it downloads and starts, then hides it.
      await expect(page.locator('#status')).toBeHidden({ timeout: 240_000 });
      box = await canvas.boundingBox();
    });

    test.afterAll(async () => {
      await page?.close();
    });

    for (const shot of route) {
      test(`${shot.name}: ${shot.about}`, async ({}, testInfo) => {
        for (const step of shot.steps) {
          if (step.wait) await page.waitForTimeout(step.wait);
          if (step.click) {
            const [x, y] = Array.isArray(step.click) ? step.click : step.click[testInfo.project.name];
            await page.mouse.click(box.x + box.width * x, box.y + box.height * y);
          }
          if (step.key) await page.keyboard.press(step.key);
        }
        await mkdir(OUT, { recursive: true });
        // A page shot clipped to the canvas, not canvas.screenshot(): the element
        // shot first waits for the canvas to hold still over several frames, and in
        // CI's software renderer each frame takes seconds.
        await page.screenshot({ path: `${OUT}/${testInfo.project.name}-${shot.name}.png`, clip: box });
        // A crash or script error in the game fails the test even if the picture looks fine.
        expect(errors.filter((e) => !/favicon/.test(e)), 'errors in the browser console').toEqual([]);
      });
    }
  });
});
