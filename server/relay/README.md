# Xoria relay

The online play relay (Technical design, Online play): a Cloudflare Worker with one Durable Object per 6-letter code. It passes the nearby play messages between two friends far apart and holds a message for a friend who is away until they come back. It keeps no game records and serves no game files.

- `GET /room/<code>?id=<player id>&name=<name>&new=1` takes a fresh code the game made at random and opens the inviting player's WebSocket; the friend opens the same code without `new=1`. A socket that can't join is closed at once with 4004 (no such code), 4009 (taken or full), 4029 (too many new codes) or 4000 (replaced by a newer socket).
- The relay sends `{"t":"_room","peers":[...]}` first, then anything held for the player, then the friend's messages. `{"t":"_peer","id","name","online"}` says the friend came or went.
- Reminders (Technical design, Online play, Reminders): `{"t":"_push","token":"<hex>","sandbox":false}` gives the code this player's push address (`"token":""` takes it away). `{"t":"_remind"}` sends the friend a notification through Apple's push service if they are away and gave an address, answered with `{"t":"_reminded","ok","reason"}`; `{"t":"_turn"}` sends a turn ping, with no answer. Each expires after 24 hours, and the room's alarm then sends a silent push asking the phone to take it away.
- The Apple push key goes in the `relay` environment on GitHub as `APNS_KEY` (the whole `.p8` file), `APNS_KEY_ID` and `APNS_TEAM_ID`; each deploy copies them into the Worker's secrets. Without all three, Remind answers `"off"` and nothing is sent.

```
npm ci
npm run check   # TypeScript
npm test        # node --test
```

Deployed from main by `.github/workflows/relay.yml`.
