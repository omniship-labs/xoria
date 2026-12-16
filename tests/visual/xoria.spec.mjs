import { test, expect } from '@playwright/test';
import { mkdir } from 'node:fs/promises';
import { SHOTS } from './shots.mjs';

const OUT = process.env.XORIA_SCREENSHOTS_DIR || 'screenshots';

/** Load the web build and wait until Godot has started (its loading overlay hides). */
async function loadGame(page) {
  const errors = [];
  page.on('pageerror', (err) => errors.push(String(err)));
  page.on('console', (msg) => {
    if (msg.type() === 'error') errors.push(msg.text());
  });
  await page.goto('/index.html');
  const canvas = page.locator('#canvas');
  await expect(canvas).toBeVisible();
  // Godot's default page shows #status while it downloads and starts, then hides it.
  await expect(page.locator('#status')).toBeHidden({ timeout: 90_000 });
  return { canvas, errors };
}

for (const shot of SHOTS) {
  test(`${shot.name}: ${shot.about}`, async ({ page }, testInfo) => {
    const { canvas, errors } = await loadGame(page);
    const box = await canvas.boundingBox();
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
    // CI's software renderer each frame takes seconds, so it took about a minute.
    await page.screenshot({ path: `${OUT}/${testInfo.project.name}-${shot.name}.png`, clip: box });
    // A crash or script error in the game fails the test even if the picture looks fine.
    expect(errors.filter((e) => !/favicon/.test(e)), 'errors in the browser console').toEqual([]);
  });
}
