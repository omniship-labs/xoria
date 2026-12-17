// The online play relay's front door (Technical design, Online play).
//   POST /new           a fresh code: {"code": "K7RM2Q"}
//   GET  /room/<code>   WebSocket for one player: ?id=<player id>&name=<name>
// Everything else is a plain 404. The relay serves no game files.

import { clean, randomCode } from "./codes.ts";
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
}

declare const WebSocketPair: { new (): { 0: WebSocket; 1: WebSocket } };

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", ...CORS },
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { headers: CORS });

    if (url.pathname === "/new" && request.method === "POST") {
      const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
      if (env.NEW_CODES && !(await env.NEW_CODES.limit({ key: ip })).success) {
        return json({ error: "busy" }, 429);
      }
      for (let tries = 0; tries < 5; tries++) {
        const code = randomCode(crypto.getRandomValues(new Uint8Array(6)));
        const stub = env.ROOMS.get(env.ROOMS.idFromName(code));
        const r = await stub.fetch("https://room/claim", { method: "POST" });
        if (r.ok) return json({ code });
      }
      return json({ error: "busy" }, 503);
    }

    const m = url.pathname.match(/^\/room\/([^/]+)$/);
    if (m && request.headers.get("Upgrade") === "websocket") {
      const code = clean(decodeURIComponent(m[1]));
      if (!code) return json({ error: "code" }, 404);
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

  constructor(state: DurableObjectState, _env: Env) {
    this.state = state;
    const s = state.storage;
    const store: Store = {
      get: (k) => s.get(k),
      put: (k, v) => s.put(k, v),
      deleteAll: () => s.deleteAll(),
    };
    this.room = new Room(store, () => Date.now());
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname === "/claim") {
      const ok = await this.room.claim();
      if (ok) await this.state.storage.setAlarm(await this.room.expiry());
      return new Response(null, { status: ok ? 200 : 409 });
    }
    if (!(await this.room.claimed())) return json({ error: "code" }, 404);

    const id = url.searchParams.get("id");
    const name = url.searchParams.get("name") ?? "";
    const joined = await this.room.join(id, name);
    if (!joined.ok) return json({ error: joined.reason }, joined.reason === "full" ? 409 : 400);
    const me = { id: id as string, name };

    // A second socket for the same player (a quick reconnect) replaces the old one.
    for (const old of this.state.getWebSockets(me.id)) old.close(4000, "replaced");

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    this.state.acceptWebSocket(server, [me.id]);
    const others = joined.others.map((p) => ({
      ...p,
      online: this.state.getWebSockets(p.id).length > 0,
    }));
    server.send(JSON.stringify({ t: "_room", peers: others }));
    for (const text of joined.pending) server.send(text);
    for (const p of joined.others) {
      for (const ws of this.state.getWebSockets(p.id)) ws.send(peerMessage(me, true));
    }
    await this.state.storage.setAlarm(await this.room.expiry());
    return new Response(null, { status: 101, webSocket: client } as ResponseInit);
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    if (typeof message !== "string") return;
    const from = this.state.getTags(ws)[0];
    const out = await this.room.relay(from, message);
    if (!out) return;
    const sockets = this.state.getWebSockets(out.to);
    if (sockets.length) for (const s of sockets) s.send(out.text);
    else await this.room.hold(out.to, out.text);
    await this.state.storage.setAlarm(await this.room.expiry());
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
    if (!(await this.room.expire())) await this.state.storage.setAlarm(await this.room.expiry());
  }
}
