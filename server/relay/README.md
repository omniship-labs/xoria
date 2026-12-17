# Xoria relay

The online play relay (Technical design, Online play): a Cloudflare Worker with one Durable Object per 6-letter code. It passes the nearby play messages between two friends far apart and holds a message for a friend who is away until they come back. It keeps no game records and serves no game files.

- `POST /new` gives a fresh code: `{"code":"K7RM2Q"}`.
- `GET /room/<code>?id=<player id>&name=<name>` opens a player's WebSocket. The relay sends `{"t":"_room","peers":[...]}` first, then anything held for the player, then the friend's messages. `{"t":"_peer","id","name","online"}` says the friend came or went.

```
npm ci
npm run check   # TypeScript
npm test        # node --test
```

Deployed from main by `.github/workflows/relay.yml`.
