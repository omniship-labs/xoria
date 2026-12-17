# Xoria relay

The online play relay (Technical design, Online play): a Cloudflare Worker with one Durable Object per 6-letter code. It passes the nearby play messages between two friends far apart and holds a message for a friend who is away until they come back. It keeps no game records and serves no game files.

- `GET /room/<code>?id=<player id>&name=<name>&new=1` takes a fresh code the game made at random and opens the inviting player's WebSocket; the friend opens the same code without `new=1`. A socket that can't join is closed at once with 4004 (no such code), 4009 (taken or full), 4029 (too many new codes) or 4000 (replaced by a newer socket).
- The relay sends `{"t":"_room","peers":[...]}` first, then anything held for the player, then the friend's messages. `{"t":"_peer","id","name","online"}` says the friend came or went.

```
npm ci
npm run check   # TypeScript
npm test        # node --test
```

Deployed from main by `.github/workflows/relay.yml`.
