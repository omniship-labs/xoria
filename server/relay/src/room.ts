// One online game's meeting point (Technical design, Online play). The relay
// only passes messages: both devices save the game and the inviting device
// checks every move. A room keeps the two players' ids and names, and the
// messages a player has not received yet, which go once delivered. A player
// who turned notifications on also leaves the push address their device got
// from Apple, so Remind can reach them while they are away (push.ts).

import { LIVE_GAP_MS, REMIND_GAP_MS, REMIND_TTL_S, TURN_GAP_MS, type PingKind, type PushAddress } from "./push.ts";

export const MAX_PLAYERS = 2;
export const MAX_MESSAGE = 16384;
export const MAX_NAME = 24;
// Messages held for an away player; more than a whole game's worth.
export const MAX_PENDING = 400;
// A code nobody has used for this long is deleted with everything in it.
export const IDLE_MS = 30 * 24 * 60 * 60 * 1000;

export interface Player {
  id: string;
  name: string;
}

// The room's storage: Durable Object storage in the Worker, a Map in tests.
export interface Store {
  get<T>(key: string): Promise<T | undefined>;
  put(key: string, value: unknown): Promise<void>;
  deleteAll(): Promise<void>;
}

// What Remind found: who to remind and where, or why not.
export type RemindCheck =
  | { ok: true; from: Player; to: Player; address: PushAddress }
  | { ok: false; reason: "no_friend" | "no_push" | "too_soon" };

// A reminder to pull back: the player and where to reach them.
export interface PullBack {
  to: string;
  address: PushAddress;
}

export type JoinResult =
  | { ok: true; others: Player[]; pending: string[] }
  | { ok: false; reason: "bad" | "full" };

export function validId(id: unknown): id is string {
  return typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id);
}

export function validName(name: unknown): name is string {
  return typeof name === "string" && name.length <= MAX_NAME;
}

// The relay's own messages start with "_" so they never clash with the
// game's ("hello", "move" and so on).
export function peerMessage(p: Player, online: boolean): string {
  return JSON.stringify({ t: "_peer", id: p.id, name: p.name, online });
}

export class Room {
  private store: Store;
  private now: () => number;

  constructor(store: Store, now: () => number) {
    this.store = store;
    this.now = now;
  }

  async players(): Promise<Player[]> {
    return (await this.store.get<Player[]>("players")) ?? [];
  }

  // True when the code was free and is now taken; a code is claimed once.
  async claim(): Promise<boolean> {
    if (await this.store.get<boolean>("claimed")) return false;
    await this.store.put("claimed", true);
    await this.touch();
    return true;
  }

  async claimed(): Promise<boolean> {
    return (await this.store.get<boolean>("claimed")) === true;
  }

  // A player arrives (or comes back). Returns who else is in the room and
  // what was held for this player, which is cleared.
  async join(id: unknown, name: unknown): Promise<JoinResult> {
    if (!validId(id) || !validName(name)) return { ok: false, reason: "bad" };
    const players = await this.players();
    const me = players.find((p) => p.id === id);
    if (me) {
      me.name = name;
    } else {
      if (players.length >= MAX_PLAYERS) return { ok: false, reason: "full" };
      players.push({ id, name });
    }
    await this.store.put("players", players);
    const pending = (await this.store.get<string[]>(`pending:${id}`)) ?? [];
    if (pending.length) await this.store.put(`pending:${id}`, []);
    // Back in the game: opening Xoria cleared any reminder, so there is
    // nothing to pull back.
    await this.dropPullBack(id);
    await this.touch();
    return { ok: true, others: players.filter((p) => p.id !== id), pending };
  }

  // A message from a player, checked for size and shape only. Returns the
  // player it is for and the text to pass on, or null to drop it.
  async relay(from: string, text: string): Promise<{ to: string; text: string } | null> {
    if (text.length > MAX_MESSAGE) return null;
    let msg: unknown;
    try {
      msg = JSON.parse(text);
    } catch {
      return null;
    }
    if (typeof msg !== "object" || msg === null || Array.isArray(msg)) return null;
    const t = (msg as { t?: unknown }).t;
    if (typeof t !== "string" || t.startsWith("_")) return null;
    const players = await this.players();
    if (!players.some((p) => p.id === from)) return null;
    const other = players.find((p) => p.id !== from);
    if (!other) return null;
    await this.touch();
    return { to: other.id, text };
  }

  // Keeps a message for a player who is away until they come back.
  async hold(to: string, text: string): Promise<boolean> {
    const key = `pending:${to}`;
    const pending = (await this.store.get<string[]>(key)) ?? [];
    if (pending.length >= MAX_PENDING) return false;
    pending.push(text);
    await this.store.put(key, pending);
    return true;
  }

  // The room's own code (a Durable Object doesn't know the name it was made
  // from), for the notifications it sends.
  async setCode(code: string): Promise<void> {
    if ((await this.store.get<string>("code")) !== code) await this.store.put("code", code);
  }

  async code(): Promise<string> {
    return (await this.store.get<string>("code")) ?? "";
  }

  // Keeps a player's push address for this code, or forgets it (null).
  async setPush(id: string, address: PushAddress | null): Promise<boolean> {
    if (!(await this.players()).some((p) => p.id === id)) return false;
    if (address) await this.store.put(`push:${id}`, address);
    else await this.store.put(`push:${id}`, null);
    return true;
  }

  async push(id: string): Promise<PushAddress | null> {
    return (await this.store.get<PushAddress | null>(`push:${id}`)) ?? null;
  }

  // Keeps where a player's Live Activity for this game is reached, or
  // forgets it (null) when the activity ended.
  async setLive(id: string, address: PushAddress | null): Promise<boolean> {
    if (!(await this.players()).some((p) => p.id === id)) return false;
    await this.store.put(`live:${id}`, address);
    return true;
  }

  async live(id: string): Promise<PushAddress | null> {
    return (await this.store.get<PushAddress | null>(`live:${id}`)) ?? null;
  }

  // The friend whose Live Activity a player's update is for, and where it is
  // reached, or null when there is none or the last update was a moment ago.
  async checkLive(from: string): Promise<{ to: string; address: PushAddress } | null> {
    const players = await this.players();
    const other = players.find((p) => p.id !== from);
    if (!players.some((p) => p.id === from) || !other) return null;
    const last = (await this.store.get<number>(`lived:${from}`)) ?? 0;
    if (last && this.now() - last < LIVE_GAP_MS) return null;
    const address = await this.live(other.id);
    if (!address) return null;
    await this.store.put(`lived:${from}`, this.now());
    return { to: other.id, address };
  }

  // Whether a player can remind their friend now (or send a turn ping). The
  // worker checks the friend is away first.
  async checkRemind(from: string, kind: PingKind = "remind"): Promise<RemindCheck> {
    const players = await this.players();
    const me = players.find((p) => p.id === from);
    const other = players.find((p) => p.id !== from);
    if (!me || !other) return { ok: false, reason: "no_friend" };
    const last = (await this.store.get<number>(`${kind}ed:${from}`)) ?? 0;
    const gap = kind === "turn" ? TURN_GAP_MS : REMIND_GAP_MS;
    if (last && this.now() - last < gap) return { ok: false, reason: "too_soon" };
    const address = await this.push(other.id);
    if (!address) return { ok: false, reason: "no_push" };
    return { ok: true, from: me, to: other, address };
  }

  // A reminder went to a player: the sender waits a while for the next of
  // the same kind, and it is pulled back once Apple stops trying.
  async reminded(from: string, to: string, kind: PingKind = "remind"): Promise<void> {
    await this.store.put(`${kind}ed:${from}`, this.now());
    await this.store.put(`pull:${to}`, this.now() + REMIND_TTL_S * 1000);
    await this.touch();
  }

  async dropPullBack(id: string): Promise<void> {
    if (await this.store.get<number>(`pull:${id}`)) await this.store.put(`pull:${id}`, 0);
  }

  // The reminders whose time is up, each taken off the list.
  async duePullBacks(): Promise<PullBack[]> {
    const out: PullBack[] = [];
    for (const p of await this.players()) {
      const at = (await this.store.get<number>(`pull:${p.id}`)) ?? 0;
      if (!at || at > this.now()) continue;
      await this.store.put(`pull:${p.id}`, 0);
      const address = await this.push(p.id);
      if (address) out.push({ to: p.id, address });
    }
    return out;
  }

  // When the next reminder is due to be pulled back, or 0 for none.
  async nextPullBack(): Promise<number> {
    let next = 0;
    for (const p of await this.players()) {
      const at = (await this.store.get<number>(`pull:${p.id}`)) ?? 0;
      if (at && (!next || at < next)) next = at;
    }
    return next;
  }

  // When the room's alarm should next go off: a pull-back, or the idle expiry.
  async nextAlarm(): Promise<number> {
    const idle = await this.expiry();
    const pull = await this.nextPullBack();
    return pull ? Math.min(pull, idle) : idle;
  }

  async touch(): Promise<void> {
    await this.store.put("active", this.now());
  }

  // When the room should be deleted, if nothing happens before then.
  async expiry(): Promise<number> {
    return ((await this.store.get<number>("active")) ?? this.now()) + IDLE_MS;
  }

  // Deletes the room if it has been idle long enough. True when it did.
  async expire(): Promise<boolean> {
    if (this.now() < (await this.expiry())) return false;
    await this.store.deleteAll();
    return true;
  }
}
