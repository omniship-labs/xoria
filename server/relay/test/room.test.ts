import { test } from "node:test";
import assert from "node:assert/strict";
import { IDLE_MS, MAX_MESSAGE, MAX_PENDING, Room, type Store } from "../src/room.ts";

function memory(): Store & { data: Map<string, unknown> } {
  const data = new Map<string, unknown>();
  return {
    data,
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

function room(clock = { t: 1000 }) {
  const store = memory();
  return { r: new Room(store, () => clock.t), store, clock };
}

const move = JSON.stringify({ t: "move", game: "g1", n: 0, move: 40 });

test("a code is claimed once", async () => {
  const { r } = room();
  assert.equal(await r.claim(), true);
  assert.equal(await r.claim(), false);
});

test("two players join, a third is turned away, the first can come back", async () => {
  const { r } = room();
  await r.claim();
  const a = await r.join("aaaa", "Sunny Cloud");
  assert.deepEqual(a, { ok: true, others: [], pending: [] });
  const b = await r.join("bbbb", "Quiet Fern");
  assert.ok(b.ok && b.others[0].name === "Sunny Cloud");
  assert.deepEqual(await r.join("cccc", "Third"), { ok: false, reason: "full" });
  const again = await r.join("aaaa", "Sunny Cloud");
  assert.ok(again.ok && again.others[0].id === "bbbb");
});

test("bad ids and long names are refused", async () => {
  const { r } = room();
  assert.equal((await r.join("", "x")).ok, false);
  assert.equal((await r.join("a b", "x")).ok, false);
  assert.equal((await r.join("aaaa", "x".repeat(25))).ok, false);
  assert.equal((await r.join(undefined, "x")).ok, false);
});

test("a message goes to the other player", async () => {
  const { r } = room();
  await r.join("aaaa", "A");
  await r.join("bbbb", "B");
  assert.deepEqual(await r.relay("aaaa", move), { to: "bbbb", text: move });
  assert.deepEqual(await r.relay("bbbb", move), { to: "aaaa", text: move });
});

test("nothing is passed on before the friend arrives, or from a stranger", async () => {
  const { r } = room();
  await r.join("aaaa", "A");
  assert.equal(await r.relay("aaaa", move), null);
  await r.join("bbbb", "B");
  assert.equal(await r.relay("zzzz", move), null);
});

test("broken, oversized and relay-only messages are dropped", async () => {
  const { r } = room();
  await r.join("aaaa", "A");
  await r.join("bbbb", "B");
  assert.equal(await r.relay("aaaa", "not json"), null);
  assert.equal(await r.relay("aaaa", "[1,2]"), null);
  assert.equal(await r.relay("aaaa", JSON.stringify({ n: 1 })), null);
  assert.equal(await r.relay("aaaa", JSON.stringify({ t: "_peer" })), null);
  const big = JSON.stringify({ t: "move", pad: "x".repeat(MAX_MESSAGE) });
  assert.equal(await r.relay("aaaa", big), null);
});

test("messages held for an away player arrive once, in order, when they return", async () => {
  const { r } = room();
  await r.join("aaaa", "A");
  await r.join("bbbb", "B");
  await r.hold("bbbb", "one");
  await r.hold("bbbb", "two");
  const back = await r.join("bbbb", "B");
  assert.ok(back.ok);
  assert.deepEqual(back.ok && back.pending, ["one", "two"]);
  const again = await r.join("bbbb", "B");
  assert.deepEqual(again.ok && again.pending, []);
});

test("the hold has a cap", async () => {
  const { r } = room();
  for (let i = 0; i < MAX_PENDING; i++) assert.equal(await r.hold("bbbb", "m"), true);
  assert.equal(await r.hold("bbbb", "m"), false);
});

test("a room idle for 30 days is deleted, and activity pushes that back", async () => {
  const { r, store, clock } = room();
  await r.claim();
  await r.join("aaaa", "A");
  clock.t += IDLE_MS - 1;
  assert.equal(await r.expire(), false);
  await r.touch();
  clock.t += IDLE_MS - 1;
  assert.equal(await r.expire(), false);
  clock.t += 1;
  assert.equal(await r.expire(), true);
  assert.equal(store.data.size, 0);
  assert.equal(await r.claimed(), false);
});

test("the relay keeps no game record", async () => {
  const { r, store } = room();
  await r.join("aaaa", "A");
  await r.join("bbbb", "B");
  await r.relay("aaaa", move);
  assert.deepEqual([...store.data.keys()].sort(), ["active", "players", "pending:aaaa", "pending:bbbb"].filter((k) => store.data.has(k)).sort());
  for (const k of store.data.keys()) assert.ok(!k.includes("record") && !k.includes("game"));
});
