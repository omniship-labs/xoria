import { test } from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import {
  addressGone,
  clearPayload,
  collapseId,
  configFrom,
  pemBytes,
  readControl,
  remindPayload,
  sendPush,
  signToken,
  tokenExpired,
  TOPIC,
  type ApnsConfig,
} from "../src/push.ts";

const subtle = webcrypto.subtle as unknown as SubtleCrypto;
const TOKEN = "ab".repeat(32);

async function testKey(): Promise<{ cfg: ApnsConfig; publicKey: CryptoKey }> {
  const pair = (await subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, [
    "sign",
    "verify",
  ])) as CryptoKeyPair;
  const der = new Uint8Array((await subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
  const b64 = Buffer.from(der).toString("base64").replace(/(.{64})/g, "$1\n");
  const pem = `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----\n`;
  return { cfg: { keyPem: pem, keyId: "ABC123DEFG", teamId: "TEAM123456", topic: TOPIC }, publicKey: pair.publicKey };
}

function b64url(text: string): Buffer {
  return Buffer.from(text.replace(/-/g, "+").replace(/_/g, "/"), "base64");
}

test("control messages: a push address, taking it away, and remind", () => {
  assert.deepEqual(readControl(JSON.stringify({ t: "_push", token: TOKEN, sandbox: true })), {
    t: "_push",
    address: { token: TOKEN, sandbox: true },
  });
  assert.deepEqual(readControl(JSON.stringify({ t: "_push", token: TOKEN.toUpperCase() })), {
    t: "_push",
    address: { token: TOKEN, sandbox: false },
  });
  assert.deepEqual(readControl(JSON.stringify({ t: "_push", token: "" })), { t: "_push", address: null });
  assert.deepEqual(readControl(JSON.stringify({ t: "_remind" })), { t: "_remind" });
  assert.deepEqual(readControl(JSON.stringify({ t: "_turn" })), { t: "_turn" });
});

test("control messages that aren't: bad tokens, game messages, junk", () => {
  assert.equal(readControl(JSON.stringify({ t: "_push", token: "xyz" })), null);
  assert.equal(readControl(JSON.stringify({ t: "_push", token: "ab".repeat(10) })), null);
  assert.equal(readControl(JSON.stringify({ t: "_push" })), null);
  assert.equal(readControl(JSON.stringify({ t: "move", n: 1 })), null);
  assert.equal(readControl("not json"), null);
  assert.equal(readControl("[1]"), null);
  assert.equal(readControl(JSON.stringify({ t: "_remind", pad: "x".repeat(2000) })), null);
});

test("the push key is off until all three secrets are there", () => {
  assert.equal(configFrom({}), null);
  assert.equal(configFrom({ APNS_KEY: "k", APNS_KEY_ID: "ABC123DEFG" }), null);
  assert.equal(configFrom({ APNS_KEY: "k", APNS_KEY_ID: "short", APNS_TEAM_ID: "TEAM123456" }), null);
  const cfg = configFrom({ APNS_KEY: " k ", APNS_KEY_ID: "ABC123DEFG", APNS_TEAM_ID: "TEAM123456" });
  assert.deepEqual(cfg, { keyPem: "k", keyId: "ABC123DEFG", teamId: "TEAM123456", topic: TOPIC });
});

test("the reminder names the friend and carries the code", () => {
  const p = remindPayload("Rainy Cloud", "ABC234") as {
    aps: { alert: { title: string; body: string }; "thread-id": string };
    xoria: { remind: string };
  };
  assert.equal(p.aps.alert.title, "Xoria");
  assert.equal(p.aps.alert.body, "Rainy Cloud is waiting for you to play.");
  assert.equal(p.aps["thread-id"], "ABC234");
  assert.equal(p.xoria.remind, "ABC234");
  const anon = remindPayload("  ", "ABC234") as { aps: { alert: { body: string } } };
  assert.equal(anon.aps.alert.body, "Your friend is waiting for you to play.");
  assert.deepEqual(clearPayload("ABC234"), { aps: { "content-available": 1 }, xoria: { clear: "ABC234" } });
  assert.equal(collapseId("ABC234"), "remind-ABC234");
  const turn = remindPayload("Rainy Cloud", "ABC234", "turn") as { aps: { alert: { body: string } } };
  assert.equal(turn.aps.alert.body, "Rainy Cloud played. It's your turn.");
});

test("the signing token is an ES256 JWT Apple can check", async () => {
  const { cfg, publicKey } = await testKey();
  assert.ok(pemBytes(cfg.keyPem).length > 60);
  const jwt = await signToken(cfg, 1_800_000_000.7, subtle);
  const [head, claims, sig] = jwt.split(".");
  assert.deepEqual(JSON.parse(b64url(head).toString()), { alg: "ES256", kid: "ABC123DEFG" });
  assert.deepEqual(JSON.parse(b64url(claims).toString()), { iss: "TEAM123456", iat: 1_800_000_000 });
  const ok = await subtle.verify({ name: "ECDSA", hash: "SHA-256" }, publicKey, b64url(sig),
    new TextEncoder().encode(`${head}.${claims}`));
  assert.equal(ok, true);
});

test("a push goes to the right host with Apple's headers", async () => {
  const cfg: ApnsConfig = { keyPem: "", keyId: "ABC123DEFG", teamId: "TEAM123456", topic: TOPIC };
  const calls: { url: string; init: RequestInit }[] = [];
  const fetchFn = async (url: string, init: RequestInit) => {
    calls.push({ url, init });
    return new Response(null, { status: 200 });
  };
  const r = await sendPush(cfg, {
    address: { token: TOKEN, sandbox: false },
    payload: { aps: {} },
    kind: "alert",
    expires: 1_800_000_000.9,
    collapse: "remind-ABC234",
  }, "jwt", fetchFn);
  assert.deepEqual(r, { ok: true, status: 200, reason: "" });
  assert.equal(calls[0].url, `https://api.push.apple.com/3/device/${TOKEN}`);
  const h = calls[0].init.headers as Record<string, string>;
  assert.equal(h.authorization, "bearer jwt");
  assert.equal(h["apns-push-type"], "alert");
  assert.equal(h["apns-topic"], "dev.omniship.xoria");
  assert.equal(h["apns-expiration"], "1800000000");
  assert.equal(h["apns-priority"], "10");
  assert.equal(h["apns-collapse-id"], "remind-ABC234");

  await sendPush(cfg, {
    address: { token: TOKEN, sandbox: true },
    payload: {},
    kind: "background",
    expires: 1,
  }, "jwt", fetchFn);
  assert.equal(calls[1].url, `https://api.sandbox.push.apple.com/3/device/${TOKEN}`);
  const h2 = calls[1].init.headers as Record<string, string>;
  assert.equal(h2["apns-priority"], "5");
  assert.equal(h2["apns-collapse-id"], undefined);
});

test("Apple's refusals are read, and a network failure doesn't throw", async () => {
  const cfg: ApnsConfig = { keyPem: "", keyId: "ABC123DEFG", teamId: "TEAM123456", topic: TOPIC };
  const push = { address: { token: TOKEN, sandbox: false }, payload: {}, kind: "alert" as const, expires: 1 };
  const answer = (status: number, body: string) => async () => new Response(body, { status });
  const gone = await sendPush(cfg, push, "j", answer(410, JSON.stringify({ reason: "Unregistered" })));
  assert.equal(addressGone(gone), true);
  const bad = await sendPush(cfg, push, "j", answer(400, JSON.stringify({ reason: "BadDeviceToken" })));
  assert.equal(addressGone(bad), true);
  const other = await sendPush(cfg, push, "j", answer(400, JSON.stringify({ reason: "PayloadEmpty" })));
  assert.equal(addressGone(other), false);
  const old = await sendPush(cfg, push, "j", answer(403, JSON.stringify({ reason: "ExpiredProviderToken" })));
  assert.equal(tokenExpired(old), true);
  const junk = await sendPush(cfg, push, "j", answer(500, "oops"));
  assert.deepEqual(junk, { ok: false, status: 500, reason: "" });
  const down = await sendPush(cfg, push, "j", async () => {
    throw new Error("offline");
  });
  assert.deepEqual(down, { ok: false, status: 0, reason: "network" });
});

test("Live Activity control messages: where it is reached, and the game to show", () => {
  assert.deepEqual(readControl(JSON.stringify({ t: "_live", token: TOKEN, sandbox: true })), {
    t: "_live",
    address: { token: TOKEN, sandbox: true },
  });
  assert.deepEqual(readControl(JSON.stringify({ t: "_live", token: "" })), { t: "_live", address: null });
  const state = { cells: "xo" + ".".repeat(79), lands: "x...t...o", last: 1, sent: -1, turn: "x", winner: "" };
  assert.deepEqual(readControl(JSON.stringify({ t: "_state", state: { ...state, extra: "dropped" } })), { t: "_state", state });
  for (const bad of [
    { ...state, cells: "x".repeat(80) },
    { ...state, cells: "z" + ".".repeat(80) },
    { ...state, lands: "x...q...o" },
    { ...state, last: 81 },
    { ...state, last: 1.5 },
    { ...state, sent: 9 },
    { ...state, turn: "t" },
    { ...state, winner: "y" },
    null,
  ]) {
    assert.equal(readControl(JSON.stringify({ t: "_state", state: bad })), null, JSON.stringify(bad));
  }
});
