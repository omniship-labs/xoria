import { test } from "node:test";
import assert from "node:assert/strict";
import { ALPHABET, clean, LENGTH, randomCode } from "../src/codes.ts";

test("random codes use only the alphabet and have six characters", () => {
  for (let i = 0; i < 200; i++) {
    const bytes = new Uint8Array(6).map(() => Math.floor(Math.random() * 256));
    const code = randomCode(bytes);
    assert.equal(code.length, LENGTH);
    for (const ch of code) assert.ok(ALPHABET.includes(ch));
  }
});

test("clean reads look-alike letters and drops spaces and dashes", () => {
  assert.equal(clean(" k7rm-2q "), "K7RM2Q");
  assert.equal(clean("OIL234"), "011234");
  assert.equal(clean("K7RM"), "");
  assert.equal(clean("K7RM2U"), "");
});
