// The online play relay's front door (Technical design, Online play).
//   GET /room/<code>?id=<player id>&name=<name>[&new=1]
// opens one player's WebSocket. The game makes a code at random and opens it
// with new=1, which takes the code (a few a minute per address); a friend
// opens the same code without it. When a socket can't join, the relay opens
// it and closes it at once with a code the game can read: 4004 no such code,
// 4009 code taken or full, 4029 too many new codes, 4000 replaced by a newer
// socket for the same player. Everything else is a plain 404. The relay
// serves no game files.
//
// Two messages on the socket are for the relay itself (push.ts): _push gives
// the code this player's push address, _remind asks for a reminder to the
// friend, answered with _reminded, and _turn asks for a turn ping (no answer).
// _live gives the code where this player's Live Activity is reached, and
// _state asks for the friend's Live Activity to show the game.

import { clean } from "./codes.ts";
import { configFrom, JWT_REFRESH_MS, readControl, type ApnsConfig } from "./push.ts";
import { liveUpdate, pullBack, remind, remindedMessage, Signer, type RemindDeps } from "./remind.ts";
import { peerMessage, Room, type Store } from "./room.ts";

interface DurableObjectState {
  storage: {
    get<T>(key: string): Promise<T | undefined>;
    put(key: string, value: unknown): Promise<void>;
    deleteAll(): Promise<void>;
    setAlarm(when: number): Promise<void>;
  };
  acceptWebSocket(ws: WebSocket, tags?: string[]): void;
  getWebSockets(tag?: string): WebSocket[];
  getTags(ws: WebSocket): string[];
  // Answers a fixed text with a fixed reply without waking the room, and says
  // when a socket last got that reply.
  setWebSocketAutoResponse(pair: unknown): void;
  getWebSocketAutoResponseTimestamp(ws: WebSocket): Date | null;
}

interface DurableObjectStub {
  fetch(input: string | Request, init?: RequestInit): Promise<Response>;
}

interface Env {
  ROOMS: {
    idFromName(name: string): unknown;
    get(id: unknown): DurableObjectStub;
  };
  NEW_CODES?: { limit(options: { key: string }): Promise<{ success: boolean }> };
  // The Apple push key (secrets): the .p8 file's text, its key id and the
  // team id. Remind answers "off" until all three are there.
  APNS_KEY?: string;
  APNS_KEY_ID?: string;
  APNS_TEAM_ID?: string;
}

declare const WebSocketPair: { new (): { 0: WebSocket; 1: WebSocket } };
declare const WebSocketRequestResponsePair: { new (request: string, response: string): unknown };

// A game keeps its link alive by sending PING every so often and takes
// silence as a dead link. The relay answers PONG for free (the room stays
// asleep). A socket that used to ping and has gone quiet this long is dead
// (a closed laptop, a lost connection that never said goodbye): messages for
// it are held for the player's next connection instead of being lost.
export const PING = "_ping";
export const PONG = "_pong";
export const STALE_MS = 75_000;

export function isStale(lastPong: Date | null, now: number): boolean {
  return lastPong !== null && now - lastPong.getTime() > STALE_MS;
}


// Opens the socket only to close it with a reason, since a browser can't read
// the status of a refused WebSocket handshake.
function refuse(code: number, reason: string): Response {
  const pair = new WebSocketPair();
  pair[1].accept();
  pair[1].close(code, reason);
  return new Response(null, { status: 101, webSocket: pair[0] } as ResponseInit);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    const m = url.pathname.match(/^\/room\/([^/]+)$/);
    if (m && request.headers.get("Upgrade") === "websocket") {
      const code = clean(decodeURIComponent(m[1]));
      if (!code) return refuse(4004, "unknown");
      if (url.searchParams.get("new") === "1") {
        const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
        if (env.NEW_CODES && !(await env.NEW_CODES.limit({ key: ip })).success) {
          return refuse(4029, "busy");
        }
      }
      const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
      return stub.fetch(request);
    }

    return new Response("Not found", { status: 404 });
  },
};

// One Durable Object per code. Sockets hibernate between moves, so a game
// waiting on a friend's turn costs nothing.
export class RoomObject {
  private room: Room;
  private state: DurableObjectState;
  private apns: ApnsConfig | null;
  private signer: Signer | null;

  constructor(state: DurableObjectState, env: Env) {
    this.state = state;
    this.apns = configFrom(env);
    this.signer = this.apns ? new Signer(this.apns, crypto.subtle, () => Date.now(), JWT_REFRESH_MS) : null;
    const s = state.storage;
    const store: Store = {
      get: (k) => s.get(k),
      put: (k, v) => s.put(k, v),
      deleteAll: () => s.deleteAll(),
    };
    this.room = new Room(store, () => Date.now());
    state.setWebSocketAutoResponse(new WebSocketRequestResponsePair(PING, PONG));
  }

  // Whether a player has a socket that is not known to be dead.
  private online(id: string): boolean {
    const now = Date.now();
    return this.state.getWebSockets(id).some((s) => !isStale(this.state.getWebSocketAutoResponseTimestamp(s), now));
  }

  private deps(): RemindDeps {
    return {
      cfg: this.apns,
      signer: this.signer,
      fetch: (u, init) => fetch(u, init),
      now: () => Date.now(),
      online: (id) => this.online(id),
    };
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const id = url.searchParams.get("id");
    const m = url.pathname.match(/^\/room\/([^/]+)$/);
    const code = m ? clean(decodeURIComponent(m[1])) : "";
    const name = url.searchParams.get("name") ?? "";
    if (url.searchParams.get("new") === "1") {
      const players = await this.room.players();
      const mine = players.some((p) => p.id === id);
      if (!mine && !(await this.room.claim())) return refuse(4009, "taken");
    } else if (!(await this.room.claimed())) {
      return refuse(4004, "unknown");
    }
    const joined = await this.room.join(id, name);
    if (!joined.ok) return refuse(joined.reason === "full" ? 4009 : 4004, joined.reason);
    const me = { id: id as string, name };

    // A second socket for the same player (a quick reconnect) replaces the old one.
    for (const old of this.state.getWebSockets(me.id)) old.close(4000, "replaced");

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    this.state.acceptWebSocket(server, [me.id]);
    const others = joined.others.map((p) => ({
      ...p,
      online: this.online(p.id),
    }));
    server.send(JSON.stringify({ t: "_room", peers: others }));
    for (const text of joined.pending) server.send(text);
    for (const p of joined.others) {
      for (const ws of this.state.getWebSockets(p.id)) ws.send(peerMessage(me, true));
    }
    if (code) await this.room.setCode(code);
    await this.state.storage.setAlarm(await this.room.nextAlarm());
    return new Response(null, { status: 101, webSocket: client } as ResponseInit);
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== "string") return;
    const from = this.state.getTags(ws)[0];
    const control = readControl(message);
    if (control?.t === "_push") {
      await this.room.setPush(from, control.address);
      return;
    }
    if (control?.t === "_live") {
      await this.room.setLive(from, control.address);
      return;
    }
    if (control?.t === "_state") {
      await liveUpdate(this.room, from, control.state, this.deps());
      return;
    }
    if (control?.t === "_remind") {
      const reason = await remind(this.room, await this.room.code(), from, this.deps());
      ws.send(remindedMessage(reason));
      await this.state.storage.setAlarm(await this.room.nextAlarm());
      return;
    }
    if (control?.t === "_turn") {
      await remind(this.room, await this.room.code(), from, this.deps(), "turn", control.board);
      await this.state.storage.setAlarm(await this.room.nextAlarm());
      return;
    }
    const out = await this.room.relay(from, message);
    if (!out) return;
    const now = Date.now();
    const sockets = this.state.getWebSockets(out.to);
    const live = sockets.filter((s) => !isStale(this.state.getWebSocketAutoResponseTimestamp(s), now));
    for (const s of sockets) if (!live.includes(s)) s.close(4001, "stale");
    if (live.length) for (const s of live) s.send(out.text);
    else await this.room.hold(out.to, out.text);
    await this.state.storage.setAlarm(await this.room.nextAlarm());
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    const id = this.state.getTags(ws)[0];
    // Still connected through a newer socket: not away.
    if (this.state.getWebSockets(id).some((s) => s !== ws)) return;
    const players = await this.room.players();
    const me = players.find((p) => p.id === id);
    if (!me) return;
    for (const p of players) {
      if (p.id === id) continue;
      for (const s of this.state.getWebSockets(p.id)) s.send(peerMessage(me, false));
    }
  }

  async alarm(): Promise<void> {
    await pullBack(this.room, await this.room.code(), this.deps());
    if (!(await this.room.expire())) await this.state.storage.setAlarm(await this.room.nextAlarm());
  }
}
