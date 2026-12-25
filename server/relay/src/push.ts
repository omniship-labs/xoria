// Reminders by push notification (Technical design, Online play, Reminders).
// A player who turns notifications on gives each of their game codes the
// push address their iPhone or iPad got from Apple. Remind on a friend who is
// away asks the relay to send that friend one notification through Apple's
// push service (APNs), and so does a move that leaves an away friend to play
// (a turn ping). A new one replaces the last on the friend's phone. Apple keeps trying for REMIND_TTL_S if the phone is
// off, then drops it; once that time is up the relay also sends a silent push
// asking the phone to take a reminder that was shown off the lock screen,
// which iOS treats as best effort. Opening Xoria clears its reminders anyway.
//
// Nothing here runs unless the Apple push key is in the Worker's secrets
// (APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID); without them Remind answers "off".

// How long Apple keeps trying to deliver a reminder, and when the relay
// pulls it back.
export const REMIND_TTL_S = 24 * 60 * 60;
// One reminder per player per code this often.
export const REMIND_GAP_MS = 10 * 60 * 1000;
// Turn pings come one per move; this only stops a broken or hostile game
// from sending a stream of them.
export const TURN_GAP_MS = 20 * 1000;
// How long Apple keeps trying to deliver the silent pull-back.
export const CLEAR_TTL_S = 24 * 60 * 60;
// The app's bundle id, which APNs calls the topic.
export const TOPIC = "dev.omniship.xoria";
// Live Activity updates go to the same app under this topic.
export const LIVE_TOPIC = `${TOPIC}.push-type.liveactivity`;
// How long Apple keeps trying to deliver a Live Activity update.
export const LIVE_TTL_S = 60 * 60;
// A game that ended stays on the Lock Screen this long, then leaves.
export const LIVE_END_SHOW_S = 60 * 60;
// One update per player per code this often, against a broken or hostile game.
export const LIVE_GAP_MS = 1000;
// Apple asks for a fresh signing token at most every 20 minutes and at least
// every 60.
export const JWT_REFRESH_MS = 50 * 60 * 1000;

export const PRODUCTION_HOST = "api.push.apple.com";
export const SANDBOX_HOST = "api.sandbox.push.apple.com";

// Where Apple reaches one device: its token, and whether it came from a
// development build (Apple's sandbox).
export interface PushAddress {
  token: string;
  sandbox: boolean;
}

export interface ApnsConfig {
  keyPem: string;
  keyId: string;
  teamId: string;
  topic: string;
}

// What a game's Live Activity shows, from the side of whoever reads it:
// the 81 fields and nine lands ("x", "o", "." and "t" for a tied land), the
// last field played and the land the next move goes to (-1 for none or
// anywhere), whose mark moves next, and the winner ("" while going on, "t"
// for a tie). The relay checks every field and builds the update from them.
export interface LiveState {
  cells: string;
  lands: string;
  last: number;
  sent: number;
  turn: "x" | "o";
  winner: "" | "x" | "o" | "t";
}

// The messages a game sends the relay itself (they start with "_", so the
// relay never passes them on).
export type Control =
  | { t: "_push"; address: PushAddress | null }
  | { t: "_live"; address: PushAddress | null }
  | { t: "_state"; state: LiveState }
  | { t: "_remind" }
  | { t: "_turn"; board?: Board };

// The game a turn ping is about, as the friend's widgets need it: which game,
// and where it stands.
export interface Board extends LiveState {
  game: string;
}

// Remind pressed, or a move that leaves the friend to play.
export type PingKind = "remind" | "turn";

export function validToken(token: unknown): token is string {
  return typeof token === "string" && /^[0-9a-f]{64,200}$/.test(token);
}

export function validState(state: unknown): state is LiveState {
  if (typeof state !== "object" || state === null || Array.isArray(state)) return false;
  const s = state as Record<string, unknown>;
  return typeof s.cells === "string" && /^[xo.]{81}$/.test(s.cells) &&
    typeof s.lands === "string" && /^[xot.]{9}$/.test(s.lands) &&
    Number.isInteger(s.last) && (s.last as number) >= -1 && (s.last as number) <= 80 &&
    Number.isInteger(s.sent) && (s.sent as number) >= -1 && (s.sent as number) <= 8 &&
    (s.turn === "x" || s.turn === "o") &&
    (s.winner === "" || s.winner === "x" || s.winner === "o" || s.winner === "t");
}

// {"t":"_push","token":"<hex>","sandbox":false} gives this code a push
// address, {"t":"_push","token":""} takes it away, and _live does the same
// for the player's Live Activity of this game. {"t":"_state","state":{...}}
// asks for the friend's Live Activity to show the game (LiveState),
// {"t":"_remind"} asks for a reminder and {"t":"_turn"} for a turn ping.
// Anything else is null.
export function readControl(text: string): Control | null {
  if (text.length > 1024) return null;
  let msg: unknown;
  try {
    msg = JSON.parse(text);
  } catch {
    return null;
  }
  if (typeof msg !== "object" || msg === null || Array.isArray(msg)) return null;
  const m = msg as { t?: unknown; token?: unknown; sandbox?: unknown; state?: unknown };
  if (m.t === "_remind") return { t: "_remind" };
  if (m.t === "_turn") {
    // A ping without a readable board (an older game) is still a ping.
    const game = (msg as { game?: unknown }).game;
    if (typeof game !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(game) || !validState(m.state)) return { t: "_turn" };
    const { cells, lands, last, sent, turn, winner } = m.state;
    return { t: "_turn", board: { game, cells, lands, last, sent, turn, winner } };
  }
  if (m.t === "_state") {
    if (!validState(m.state)) return null;
    const { cells, lands, last, sent, turn, winner } = m.state;
    return { t: "_state", state: { cells, lands, last, sent, turn, winner } };
  }
  if (m.t !== "_push" && m.t !== "_live") return null;
  if (m.token === "" || m.token === null) return { t: m.t, address: null };
  const token = typeof m.token === "string" ? m.token.toLowerCase() : m.token;
  if (!validToken(token)) return null;
  return { t: m.t, address: { token, sandbox: m.sandbox === true } };
}

// The Apple push key from the Worker's secrets, or null while it isn't there.
export function configFrom(env: {
  APNS_KEY?: string;
  APNS_KEY_ID?: string;
  APNS_TEAM_ID?: string;
}): ApnsConfig | null {
  const keyPem = env.APNS_KEY?.trim() ?? "";
  const keyId = env.APNS_KEY_ID?.trim() ?? "";
  const teamId = env.APNS_TEAM_ID?.trim() ?? "";
  if (!keyPem || !/^[A-Z0-9]{10}$/.test(keyId) || !/^[A-Z0-9]{10}$/.test(teamId)) return null;
  return { keyPem, keyId, teamId, topic: TOPIC };
}

// The notification a friend who is away sees. Their friend's name is the one
// they picked for online play; the code lets the game find the game, and the
// pull-back find the notification.
// A turn ping with the board also wakes the app for a moment
// (content-available), so it can bring its widgets up to date.
export function remindPayload(fromName: string, code: string, kind: PingKind = "remind", board?: Board): object {
  const who = fromName.trim() || "Your friend";
  const body = kind === "turn" ? `${who} played. It's your turn.` : `${who} is waiting for you to play.`;
  return {
    aps: {
      alert: { title: "Xoria", body },
      sound: "default",
      "thread-id": code,
      ...(board ? { "content-available": 1 } : {}),
    },
    xoria: board ? { remind: code, board } : { remind: code },
  };
}

// A Live Activity update: the game as the friend sees it, or the end of the
// activity once the game has a winner (it stays a while, then leaves).
export function livePayload(state: LiveState, nowS: number): object {
  const t = Math.floor(nowS);
  const aps: Record<string, unknown> = { timestamp: t, event: state.winner ? "end" : "update", "content-state": state };
  if (state.winner) aps["dismissal-date"] = t + LIVE_END_SHOW_S;
  return { aps };
}

// The silent push that asks the phone to take the reminder for code away.
export function clearPayload(code: string): object {
  return { aps: { "content-available": 1 }, xoria: { clear: code } };
}

export function collapseId(code: string): string {
  return `remind-${code}`;
}

function base64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function utf8(text: string): Uint8Array {
  return new TextEncoder().encode(text);
}

// The PKCS #8 bytes inside the .p8 file Apple gives (PEM, base64 between the
// BEGIN and END lines).
export function pemBytes(pem: string): Uint8Array {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out;
}

// The signing token APNs wants in the authorization header: an ES256 JSON
// web token with the key id, the team id and the time it was made.
export async function signToken(cfg: ApnsConfig, nowS: number, subtle: SubtleCrypto): Promise<string> {
  const key = await subtle.importKey(
    "pkcs8",
    pemBytes(cfg.keyPem),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const head = base64url(utf8(JSON.stringify({ alg: "ES256", kid: cfg.keyId })));
  const claims = base64url(utf8(JSON.stringify({ iss: cfg.teamId, iat: Math.floor(nowS) })));
  const input = `${head}.${claims}`;
  const sig = await subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, utf8(input));
  return `${input}.${base64url(new Uint8Array(sig))}`;
}

export interface Push {
  address: PushAddress;
  payload: object;
  kind: "alert" | "background" | "liveactivity";
  // APNs topic, when not the app's own (Live Activities have their own).
  topic?: string;
  // Unix seconds: Apple stops trying after this.
  expires: number;
  collapse?: string;
}

export interface PushResult {
  ok: boolean;
  status: number;
  reason: string;
}

export type FetchLike = (url: string, init: RequestInit) => Promise<Response>;

// Sends one push to Apple. Never throws: a network failure is status 0.
export async function sendPush(cfg: ApnsConfig, push: Push, token: string, fetchFn: FetchLike): Promise<PushResult> {
  const host = push.address.sandbox ? SANDBOX_HOST : PRODUCTION_HOST;
  const headers: Record<string, string> = {
    authorization: `bearer ${token}`,
    "apns-push-type": push.kind,
    "apns-topic": push.topic ?? cfg.topic,
    "apns-expiration": String(Math.floor(push.expires)),
    // Background pushes must go at priority 5.
    "apns-priority": push.kind === "background" ? "5" : "10",
  };
  if (push.collapse) headers["apns-collapse-id"] = push.collapse;
  try {
    const res = await fetchFn(`https://${host}/3/device/${push.address.token}`, {
      method: "POST",
      headers,
      body: JSON.stringify(push.payload),
    });
    if (res.status === 200) return { ok: true, status: 200, reason: "" };
    let reason = "";
    try {
      reason = String(((await res.json()) as { reason?: unknown }).reason ?? "");
    } catch {
      reason = "";
    }
    return { ok: false, status: res.status, reason };
  } catch {
    return { ok: false, status: 0, reason: "network" };
  }
}

// True when Apple says the address no longer works (the app was deleted, or
// notifications turned off for good), so the relay forgets it.
export function addressGone(r: PushResult): boolean {
  return r.status === 410 || (r.status === 400 &&
    (r.reason === "BadDeviceToken" || r.reason === "DeviceTokenNotForTopic"));
}

// True when the signing token was refused for being old: make a new one.
export function tokenExpired(r: PushResult): boolean {
  return r.status === 403 && r.reason === "ExpiredProviderToken";
}
