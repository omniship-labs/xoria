import { test } from "node:test";
import assert from "node:assert/strict";
import { webcrypto } from "node:crypto";
import { LIVE_END_SHOW_S, LIVE_GAP_MS, LIVE_TOPIC, LIVE_TTL_S, REMIND_GAP_MS, REMIND_TTL_S, TOPIC, TURN_GAP_MS, readControl, type ApnsConfig, type LiveState } from "../src/push.ts";
import { liveUpdate, pullBack, remind, remindedMessage, Signer, type RemindDeps } from "../src/remind.ts";
import { Room, type Store } from "../src/room.ts";

const subtle = webcrypto.subtle as unknown as SubtleCrypto;
const TOKEN = "cd".repeat(32);

function memory(): Store {
  const data = new Map<string, unknown>();
  return {
    async get<T>(k: string) {
      return structuredClone(data.get(k)) as T | undefined;
    },
    async put(k: string, v: unknown) {
      data.set(k, structuredClone(v));
    },
    async deleteAll() {
      data.clear();
    },
  };
}

async function config(): Promise<ApnsConfig> {
  const pair = (await subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const der = Buffer.from((await subtle.exportKey("pkcs8", pair.privateKey)) as ArrayBuffer);
  return {
    keyPem: `-----BEGIN PRIVATE KEY-----\n${der.toString("base64")}\n-----END PRIVATE KEY-----`,
    keyId: "ABC123DEFG",
    teamId: "TEAM123456",
    topic: TOPIC,
  };
}

interface Sent {
  url: string;
  headers: Record<string, string>;
  body: { aps: Record<string, unknown>; xoria?: Record<string, string> };
}

async function setup(answers: { status: number; reason?: string }[] = []) {
  const clock = { t: 1_000_000 };
  const r = new Room(memory(), () => clock.t);
  await r.claim();
  await r.setCode("ABC234");
  await r.join("aaaa", "Sunny Cloud");
  await r.join("bbbb", "Quiet Fern");
  const sent: Sent[] = [];
  const online = new Set<string>();
  const cfg = await config();
  const deps: RemindDeps = {
    cfg,
    signer: new Signer(cfg, subtle, () => clock.t, 50 * 60 * 1000),
    now: () => clock.t,
    online: (id) => online.has(id),
    fetch: async (url, init) => {
      sent.push({ url, headers: init.headers as Record<string, string>, body: JSON.parse(String(init.body)) });
      const a = answers.shift() ?? { status: 200 };
      return new Response(a.reason ? JSON.stringify({ reason: a.reason }) : null, { status: a.status });
    },
  };
  return { r, clock, sent, online, deps };
}

test("Remind sends one notification to the friend's push address", async () => {
  const { r, clock, sent, deps } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, `https://api.push.apple.com/3/device/${TOKEN}`);
  assert.equal(sent[0].headers["apns-expiration"], String(Math.floor(clock.t / 1000) + REMIND_TTL_S));
  assert.equal(sent[0].headers["apns-collapse-id"], "remind-ABC234");
  assert.match(sent[0].headers.authorization, /^bearer [\w-]+\.[\w-]+\.[\w-]+$/);
  assert.equal((sent[0].body.aps.alert as { body: string }).body, "Sunny Cloud is waiting for you to play.");
});

test("Remind says why not: no address, friend online, too soon, nobody, no key", async () => {
  const { r, clock, online, deps, sent } = await setup();
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "no_push");
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  online.add("bbbb");
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "online");
  online.clear();
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "too_soon");
  clock.t += REMIND_GAP_MS;
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  assert.equal(await remind(r, "ABC234", "zzzz", deps), "no_friend");
  assert.equal(await remind(r, "ABC234", "bbbb", { ...deps, cfg: null, signer: null }), "no_push");
  await r.setPush("aaaa", { token: TOKEN, sandbox: true });
  assert.equal(await remind(r, "ABC234", "bbbb", { ...deps, cfg: null, signer: null }), "off");
  assert.equal(sent.length, 2);
});

test("a friend alone in the code can't be reminded", async () => {
  const clock = { t: 5 };
  const r = new Room(memory(), () => clock.t);
  await r.claim();
  await r.join("aaaa", "A");
  const { deps } = await setup();
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "no_friend");
});

test("an address Apple says is gone is forgotten; other failures are just failures", async () => {
  const { r, deps, clock } = await setup([{ status: 410, reason: "Unregistered" }, { status: 500 }]);
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "no_push");
  assert.equal(await r.push("bbbb"), null);
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "failed");
  // A failure doesn't start the wait for the next reminder.
  clock.t += 1;
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
});

test("an expired signing token is made again once", async () => {
  const { r, deps, sent } = await setup([{ status: 403, reason: "ExpiredProviderToken" }]);
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  assert.equal(sent.length, 2);
});

test("the signing token is kept until it is due for a refresh", async () => {
  const { deps, clock } = await setup();
  const signer = deps.signer as Signer;
  const first = await signer.get();
  clock.t += 60_000;
  assert.equal(await signer.get(), first);
  clock.t += 50 * 60 * 1000;
  assert.notEqual(await signer.get(), first);
});

test("the reminder is pulled back once its time is up, with a silent push", async () => {
  const { r, clock, sent, deps } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  const due = clock.t + REMIND_TTL_S * 1000;
  assert.equal(await r.nextPullBack(), due);
  assert.equal(await r.nextAlarm(), due);
  assert.equal(await pullBack(r, "ABC234", deps), 0);
  clock.t = due;
  assert.equal(await pullBack(r, "ABC234", deps), 1);
  const clear = sent[1];
  assert.equal(clear.headers["apns-push-type"], "background");
  assert.equal(clear.headers["apns-priority"], "5");
  assert.deepEqual(clear.body, { aps: { "content-available": 1 }, xoria: { clear: "ABC234" } });
  // Only once.
  assert.equal(await pullBack(r, "ABC234", deps), 0);
  assert.equal(await r.nextPullBack(), 0);
});

test("a friend who comes back needs no pull-back", async () => {
  const { r, clock, deps, sent } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  await remind(r, "ABC234", "aaaa", deps);
  await r.join("bbbb", "Quiet Fern");
  assert.equal(await r.nextPullBack(), 0);
  clock.t += REMIND_TTL_S * 1000;
  assert.equal(await pullBack(r, "ABC234", deps), 0);
  assert.equal(sent.length, 1);
});

test("without the key the pull-back sends nothing but still clears the list", async () => {
  const { r, clock, deps } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  await remind(r, "ABC234", "aaaa", deps);
  clock.t += REMIND_TTL_S * 1000;
  assert.equal(await pullBack(r, "ABC234", { ...deps, cfg: null, signer: null }), 0);
  assert.equal(await r.nextPullBack(), 0);
});

test("a gone address found by the pull-back is forgotten", async () => {
  const { r, clock, deps } = await setup([{ status: 200 }, { status: 410, reason: "Unregistered" }]);
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  await remind(r, "ABC234", "aaaa", deps);
  clock.t += REMIND_TTL_S * 1000;
  assert.equal(await pullBack(r, "ABC234", deps), 0);
  assert.equal(await r.push("bbbb"), null);
});

test("push addresses are only kept for players in the code, and can be taken away", async () => {
  const { r } = await setup();
  assert.equal(await r.setPush("zzzz", { token: TOKEN, sandbox: false }), false);
  assert.equal(await r.setPush("bbbb", { token: TOKEN, sandbox: true }), true);
  assert.deepEqual(await r.push("bbbb"), { token: TOKEN, sandbox: true });
  await r.setPush("bbbb", null);
  assert.equal(await r.push("bbbb"), null);
  assert.equal(await r.code(), "ABC234");
});

test("the answer the game reads", () => {
  assert.deepEqual(JSON.parse(remindedMessage("sent")), { t: "_reminded", ok: true, reason: "sent" });
  assert.deepEqual(JSON.parse(remindedMessage("too_soon")), { t: "_reminded", ok: false, reason: "too_soon" });
});

test("a turn ping says it's their turn and has its own short wait", async () => {
  const { r, clock, sent, deps } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await remind(r, "ABC234", "aaaa", deps, "turn"), "sent");
  assert.equal((sent[0].body.aps.alert as { body: string }).body, "Sunny Cloud played. It's your turn.");
  assert.equal(sent[0].headers["apns-collapse-id"], "remind-ABC234");
  assert.equal(await remind(r, "ABC234", "aaaa", deps, "turn"), "too_soon");
  // Remind keeps its own wait.
  assert.equal(await remind(r, "ABC234", "aaaa", deps), "sent");
  clock.t += TURN_GAP_MS;
  assert.equal(await remind(r, "ABC234", "aaaa", deps, "turn"), "sent");
  assert.equal(await r.nextPullBack(), clock.t + REMIND_TTL_S * 1000);
});

const STATE: LiveState = { cells: "x" + ".".repeat(80), lands: ".........", last: 0, sent: 0, turn: "o", winner: "" };

test("a move updates the friend's Live Activity, online or not", async () => {
  const { r, clock, sent, online, deps } = await setup();
  assert.equal(await liveUpdate(r, "aaaa", STATE, deps), false, "no activity yet");
  assert.equal(await r.setLive("bbbb", { token: TOKEN, sandbox: true }), true);
  online.add("bbbb");
  assert.equal(await liveUpdate(r, "aaaa", STATE, deps), true);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, `https://api.sandbox.push.apple.com/3/device/${TOKEN}`);
  assert.equal(sent[0].headers["apns-push-type"], "liveactivity");
  assert.equal(sent[0].headers["apns-topic"], LIVE_TOPIC);
  assert.equal(sent[0].headers["apns-priority"], "10");
  assert.equal(sent[0].headers["apns-expiration"], String(Math.floor(clock.t / 1000) + LIVE_TTL_S));
  assert.equal(sent[0].body.aps.event, "update");
  assert.equal(sent[0].body.aps.timestamp, Math.floor(clock.t / 1000));
  assert.deepEqual(sent[0].body.aps["content-state"], STATE);
  assert.equal(await liveUpdate(r, "aaaa", STATE, deps), false, "a moment later");
  clock.t += LIVE_GAP_MS;
  assert.equal(await liveUpdate(r, "aaaa", STATE, deps), true);
  assert.equal(await liveUpdate(r, "bbbb", STATE, deps), false, "Sunny Cloud has no activity");
});

test("the game's end ends the activity, and the relay forgets it", async () => {
  const { r, clock, sent, deps } = await setup();
  await r.setLive("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await liveUpdate(r, "aaaa", { ...STATE, winner: "x" }, deps), true);
  assert.equal(sent[0].body.aps.event, "end");
  assert.equal(sent[0].body.aps["dismissal-date"], Math.floor(clock.t / 1000) + LIVE_END_SHOW_S);
  assert.equal(await r.live("bbbb"), null);
});

test("an activity Apple no longer knows is forgotten; no key sends nothing", async () => {
  const { r, sent, deps } = await setup([{ status: 410 }]);
  await r.setLive("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await liveUpdate(r, "aaaa", STATE, deps), false);
  assert.equal(await r.live("bbbb"), null);
  await r.setLive("bbbb", { token: TOKEN, sandbox: false });
  assert.equal(await liveUpdate(r, "aaaa", STATE, { ...deps, cfg: null, signer: null }), false);
  assert.equal(sent.length, 1);
  assert.equal(await r.setLive("zzzz", { token: TOKEN, sandbox: false }), false);
});

test("a turn ping with the board wakes the app and carries it to the widgets", async () => {
  const { r, sent, deps } = await setup();
  await r.setPush("bbbb", { token: TOKEN, sandbox: false });
  const state = { cells: "x" + ".".repeat(80), lands: ".".repeat(9), last: 0, sent: 0, turn: "o", winner: "" };
  const control = readControl(JSON.stringify({ t: "_turn", game: "g-1", state }));
  assert.ok(control?.t === "_turn" && control.board);
  assert.equal(await remind(r, "ABC234", "aaaa", deps, "turn", control.board), "sent");
  assert.equal(sent[0].body.aps["content-available"], 1);
  assert.deepEqual(sent[0].body.xoria, { remind: "ABC234", board: { game: "g-1", ...state } });
});

test("a turn ping with no board, or a broken one, is still a plain ping", () => {
  assert.deepEqual(readControl('{"t":"_turn"}'), { t: "_turn" });
  assert.deepEqual(readControl('{"t":"_turn","game":"g","state":{"cells":"x"}}'), { t: "_turn" });
  assert.deepEqual(readControl('{"t":"_turn","game":"../x","state":null}'), { t: "_turn" });
});
