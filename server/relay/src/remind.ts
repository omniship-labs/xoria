// Remind and the pull-back, put together from the room and Apple's push
// service (push.ts), apart from the Worker so tests can run them.

import {
  addressGone,
  clearPayload,
  CLEAR_TTL_S,
  collapseId,
  LIVE_TOPIC,
  LIVE_TTL_S,
  livePayload,
  REMIND_TTL_S,
  remindPayload,
  sendPush,
  signToken,
  tokenExpired,
  type ApnsConfig,
  type Board,
  type FetchLike,
  type LiveState,
  type PingKind,
  type Push,
  type PushResult,
} from "./push.ts";
import type { Room } from "./room.ts";

// What the game hears back: {"t":"_reminded","ok":...,"reason":...}.
//   sent       the reminder went to Apple
//   online     the friend is in the game now, so no reminder
//   no_push    the friend hasn't turned notifications on
//   too_soon   a reminder went a moment ago
//   no_friend  nobody else has joined this code
//   off        the relay has no Apple push key yet
//   failed     Apple turned it down or couldn't be reached
export type RemindReason = "sent" | "online" | "no_push" | "too_soon" | "no_friend" | "off" | "failed";

export function remindedMessage(reason: RemindReason): string {
  return JSON.stringify({ t: "_reminded", ok: reason === "sent", reason });
}

// Makes and keeps APNs signing tokens, a fresh one every JWT_REFRESH_MS or
// when Apple says the old one expired.
export class Signer {
  private cfg: ApnsConfig;
  private subtle: SubtleCrypto;
  private now: () => number;
  private refreshMs: number;
  private token = "";
  private made = 0;

  constructor(cfg: ApnsConfig, subtle: SubtleCrypto, now: () => number, refreshMs: number) {
    this.cfg = cfg;
    this.subtle = subtle;
    this.now = now;
    this.refreshMs = refreshMs;
  }

  async get(): Promise<string> {
    if (!this.token || this.now() - this.made >= this.refreshMs) {
      this.token = await signToken(this.cfg, this.now() / 1000, this.subtle);
      this.made = this.now();
    }
    return this.token;
  }

  forget(): void {
    this.token = "";
  }
}

// Sends a push, once more with a new signing token if Apple says the first
// one expired.
async function send(cfg: ApnsConfig, signer: Signer, push: Push, fetchFn: FetchLike): Promise<PushResult> {
  let r = await sendPush(cfg, push, await signer.get(), fetchFn);
  if (tokenExpired(r)) {
    signer.forget();
    r = await sendPush(cfg, push, await signer.get(), fetchFn);
  }
  return r;
}

export interface RemindDeps {
  cfg: ApnsConfig | null;
  signer: Signer | null;
  fetch: FetchLike;
  now: () => number;
  // True while a player has a socket open in this code.
  online: (id: string) => boolean;
}

// A player pressed Remind on their friend in this code, or (kind "turn")
// moved while the friend was away.
export async function remind(room: Room, code: string, from: string, deps: RemindDeps,
  kind: PingKind = "remind", board?: Board): Promise<RemindReason> {
  const check = await room.checkRemind(from, kind);
  if (!check.ok) return check.reason;
  if (deps.online(check.to.id)) return "online";
  if (!deps.cfg || !deps.signer) return "off";
  const r = await send(deps.cfg, deps.signer, {
    address: check.address,
    payload: remindPayload(check.from.name, code, kind, board),
    kind: "alert",
    expires: deps.now() / 1000 + REMIND_TTL_S,
    collapse: collapseId(code),
  }, deps.fetch);
  if (!r.ok) {
    if (addressGone(r)) await room.setPush(check.to.id, null);
    return addressGone(r) ? "no_push" : "failed";
  }
  await room.reminded(from, check.to.id, kind);
  return "sent";
}

// The room's alarm: pulls back the reminders whose time is up. Best effort:
// a failure is not retried.
export async function pullBack(room: Room, code: string, deps: RemindDeps): Promise<number> {
  const due = await room.duePullBacks();
  if (!deps.cfg || !deps.signer) return 0;
  let sent = 0;
  for (const p of due) {
    const r = await send(deps.cfg, deps.signer, {
      address: p.address,
      payload: clearPayload(code),
      kind: "background",
      expires: deps.now() / 1000 + CLEAR_TTL_S,
      collapse: `clear-${code}`,
    }, deps.fetch);
    if (r.ok) sent++;
    else if (addressGone(r)) await room.setPush(p.to, null);
  }
  return sent;
}

// A player moved (or the game ended): their friend's Live Activity for this
// game shows it, if the friend has one. Sent whether or not the friend is
// online, since the activity is on their Lock Screen either way. Returns
// whether it went to Apple.
export async function liveUpdate(room: Room, from: string, state: LiveState,
  deps: RemindDeps): Promise<boolean> {
  if (!deps.cfg || !deps.signer) return false;
  const check = await room.checkLive(from);
  if (!check) return false;
  const r = await send(deps.cfg, deps.signer, {
    address: check.address,
    payload: livePayload(state, deps.now() / 1000),
    kind: "liveactivity",
    topic: LIVE_TOPIC,
    expires: deps.now() / 1000 + LIVE_TTL_S,
  }, deps.fetch);
  if (state.winner || addressGone(r)) await room.setLive(check.to, null);
  return r.ok;
}
