// One online game's meeting point (Technical design, Online play). The relay
// only passes messages: both devices save the game and the inviting device
// checks every move. A room keeps the two players' ids and names, and the
// messages a player has not received yet, which go once delivered.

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
