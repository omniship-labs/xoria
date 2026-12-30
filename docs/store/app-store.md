# App Store listing

The text on Xoria's App Store page, kept here so the repository and App Store Connect say the same thing. Change it here first, then copy it into App Store Connect. The story follows the [story bible](../design/03-story-bible.md).

## App

| Field | Value |
| --- | --- |
| App name | Xoria |
| Subtitle | Ultimate Tic Tac Toe |
| Bundle ID | `dev.omniship.xoria` |
| SKU | `xoria` |
| Apple ID | 6848474895 |
| Primary language | English (U.S.) |
| Category | Games (Board, Strategy); second category Entertainment |
| Platforms | iOS, macOS |

## Version page (English, U.S.)

**Promotional text** (170 characters at most, can change without a new version)

> Tic-tac-toe, but every square is a whole world. Outthink a friend beside you, a friend far away or the cloud players, across nine lands.

**Description**

> Before there was ground, there was only sea and sky. Marks of light drifted through the clouds, crosses and rings, and every one of them was gone by morning.
>
> One evening a ring fell too far. It dropped through the clouds, struck the sea and stayed. A cross fell beside it, and that stayed too. Where the marks landed, the sea turned to ground, and the world that grew there took its name from them: Xoria.
>
> More marks followed, and the ground grew into nine lands. People came, drawn by the light that falls with every mark: painters in the pine wood, ice masons on the snowy ridge, cheerful pirates in the cove. Each land took on a little of its people.
>
> The marks still fall, one at a time. Now you are the one placing them.
>
> Xoria is ultimate tic-tac-toe. Nine boards sit inside one big board, and where you play decides where your opponent must play next. Win three lands in a row to win the game.
>
> Play a friend on one device, or each on your own, whether they sit beside you or live across the world. A game with a friend far away waits for their turn, so you can play a move a day.
>
> Or take on the cloud players, from gentle Wisp to Thunderhead, who almost never loses. Mirrow watches how you play and plays it back, only a little better.
>
> Between games, wander the nine lands, watch their people go about their day, and take pictures of the world you play on.

**Keywords** (100 characters at most, comma separated)

```
ultimate,tic tac toe,tictactoe,strategy,board game,puzzle,noughts,crosses,two player,multiplayer,xo
```

| Field | Value |
| --- | --- |
| Support URL | https://xoria.omniship.dev/about/ |
| Marketing URL | https://xoria.omniship.dev/about/ |
| Copyright | 2026 omniship-labs |
| App Review and TestFlight feedback email | support@omniship.dev |

## Screenshots

Rendered from main with the game itself (title, a game in play, the whole world; the Mac set adds Explore), in the sizes App Store Connect asks for:

| Set | Size |
| --- | --- |
| iPhone 6.9" | 1320 x 2868 |
| iPad 13" | 2064 x 2752 |
| Mac | 1440 x 900 |

The app icon comes from the build, so it is not uploaded here.

## App Privacy answers

What the game sends off the device is described on the [privacy page](https://xoria.omniship.dev/about/privacy/). Apple counts data as collected when it is kept longer than it takes to serve a request, and the relay holds a few things for a friend who is away, so these are declared:

| Data type | What it is | Use | Linked to the player | Tracking |
| --- | --- | --- | --- | --- |
| Identifiers: User ID | the random player id the game makes | App functionality | No | No |
| Identifiers: Device ID | the push address, only if notifications are allowed | App functionality | No | No |
| User content: Gameplay content | the chosen name and the moves of a game with a friend far away | App functionality | No | No |

Nothing is used for tracking, ads or analytics. Game Center data stays with Apple.

## Still to do in App Store Connect

- Publish the App Privacy answers above, content rights, price and availability, App Review contact.
- Upload the screenshots and pick the build for review.

## Mac: why it listens on the network

The Mac app has `com.apple.security.network.server` because it takes incoming connections from a friend on the same network. Apple's automated check asked about it on 28 December 2026 (1.0.0, build 600359). It has to stay, since nearby play stops working without it, so the answer is to explain it. The code is in `net/enet_transport.gd` and `net/web_host.gd`.

This goes in App Store Connect on the macOS version, under App Sandbox Information (key `com.apple.security.network.server`) and at the end of the App Review notes, and in the reply to App Review:

> Xoria needs com.apple.security.network.server for playing with a friend on the same local network. The Mac accepts the incoming connection from the friend's device.
>
> When the player opens online play (Play > A friend > Online > Find a friend), the app listens on these ports:
> - UDP 47863: finds other copies of Xoria on the network.
> - UDP 47864: the game connection from a friend's app.
> - TCP 47865 and 47866: a friend without the app can play in a web browser. Xoria serves its web version from the Mac and exchanges moves over a WebSocket.
>
> To see it on one Mac: open Xoria, go to Play > A friend > Online > Find a friend, and leave that screen open. Then open http://localhost:47865 in Safari on the same Mac. The page is served by the app.

## Writing rules for store text

- Tell the story and the game, not small features (no "plays offline" or theme lists, no camera talk).
- No cloud giants: they are not part of Xoria any more.

## Images

The files are in [`images/app-store/`](images/app-store/), rendered from the game with captions added (25 December 2026). The iMessage shots are uncaptioned simulator captures of the iMessage game.

| Asset | Size | File |
| --- | --- | --- |
| Product page header | 3840 x 1646 PNG | `header.png` |
| Search results banner | 3840 x 2560 | `search.jpg` |
| iPhone screenshots | 1320 x 2868 | `iphone/` |
| iPhone Duo screenshots | 2853 x 2007 (its inner screen; the slot also takes 2007 x 2853, and 1398 x 2034 either way up for the outer one) | `iphone-duo/` |
| iPad screenshots | 2064 x 2752 | `ipad/` |
| Mac screenshots | 2880 x 1800 | `mac/` |
| iMessage app screenshots | 1206 x 2622 (iPhone 6.3") and 2064 x 2752 (iPad 13") | `imessage/` |

The product page shows a badge saying the app is made for iPhone Duo as soon as that slot has screenshots, so fill it only for a version built with the iOS 27.1 SDK or later. An older build runs in a phone-sized box on the opened phone. Apple requires the slot from April 2027.
