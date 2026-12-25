import assert from "node:assert/strict";
import { test } from "node:test";
import { isStale, STALE_MS } from "../src/worker.ts";

test("a socket that never pinged is not stale (an older game)", () => {
  assert.equal(isStale(null, 1_000_000), false);
});

test("a socket that pinged lately is alive", () => {
  const now = 1_000_000;
  assert.equal(isStale(new Date(now - 30_000), now), false);
  assert.equal(isStale(new Date(now - STALE_MS), now), false);
});

test("a socket that went quiet for too long is dead", () => {
  const now = 1_000_000;
  assert.equal(isStale(new Date(now - STALE_MS - 1), now), true);
});
