# Technical design

How Xoria is built, for the lead developer. Owner: the lead developer, Claude Code (Production plan tab). Everything marked **Default, to confirm** is the lead developer's call.

## Engine

**Godot 4.8, scripted in GDScript.**

- **Open source (MIT licence),** so it sits well under the org's AGPL-3.0 rule.
- **Ships to the web,** so a web export deploys to GitHub Pages like project-template, murmur and envdock, with an `omniship-project.json` for the org homepage. As in murmur and envdock, `project.config.json` is the editable source of the project's facts, and the deploy writes `omniship-project.json` next to the web export. Desktop, iOS, Android and headset exports come from the same project.
- **Camera and feel built in:** camera nodes, tweens, particles, a UI theme system and a visual scene editor.
- **Testable in CI:** Godot runs headless in GitHub Actions with a test framework.
- **GDScript, not C#,** because C# web export is not yet in a stable Godot release.

| Engine weighed | Why not |
| --- | --- |
| Bevy (Rust) | Pre-1.0 with breaking changes most releases and no visual editor |
| Unity | Closed source with a history of licence changes; poor fit for an AGPL org |
| Defold | Smaller community, Lua, less room to grow in 3D |
| Phaser (JS) | A framework, not a full engine; too little 3D depth |

**Escape hatch for speed:** if Expert or Mirrow is too slow in GDScript on the web, the rules and search move to Rust through godot-rust as a native extension, reusing the org's Rust from eyeread. It waits until a measurement says it is needed.

## Architecture

Three layers, and each one only calls the layer below it.

1. **core/**: the rules and the computer players, in plain GDScript classes with no nodes or scenes. It runs headless, and nearly every test lives here.
2. **game/**: the scenes (world, camera, marks, villagers, sound and screens). One GameSession object holds the current game, asks core whether a move is legal, and tells the scenes what changed.
3. **net/**: play with a friend on another device, behind one transport interface, so the game never knows whether the other player is on the same Wi-Fi, on Bluetooth, in a browser or far away behind the relay.

## Repo layout

```
xoria/
  project.godot, export_presets.cfg
  core/            rules.gd, board.gd, record.gd, scoreboard.gd, achievements.gd, settings.gd
  core/ai/         levels.gd, one file per level, minimax.gd, mcts.gd, profile.gd (Computer players track)
  game/            world/, camera/, marks/, play/, input/, photo/, villagers/, ui/, audio/
  net/             transport.gd and one transport per link (enet, socket, ble, relay), the lobby, codes, invite links, Game Center
  addons/          gut (tests), xoria_native (the iPhone and iPad native code)
  server/relay/    the online play relay, a Cloudflare Worker in TypeScript (Game track)
  assets/art/<land>/    glTF exported from Blender (Graphics track)
  assets/audio/<land>/  sounds (Audio track)
  art/             Blender and texture sources, with art/audio/ for the Audio track (Godot skips it)
  tests/           test suites for core/ and net/, with tests/ai/ for the Computer players track
  site/            the info page, privacy page and install banner served at /about/, and what the deploy adds to the game page (edges.js colours a phone browser's bars from the picture)
  tools/           design-beacon theme export, light baking, CI and site scripts, the one that writes omniship-project.json
  .github/workflows/  build.yml (every PR and main), tests.yml (every test, shared by build.yml and release.yml), pages.yml (web to Pages), nightly.yml, release.yml, testflight.yml, relay.yml, visual.yml
  project.config.json (the project's facts for the homepage manifest), AGENTS.md, README.md, LICENSE (AGPL-3.0), LICENSING.md
```

Each folder belongs to one of the four tracks in the Production plan tab, and anything not marked belongs to the Game track, so each track's Claude Code session edits only its own folders.

## Game state

- **Board:** each small board is two 9-bit numbers, one per player. The big board keeps a 9-entry list of who owns each land (nobody, cross, ring or tied) and the land the next player is sent to, or any.
- **Move:** a number from 0 to 80 (land times 9 plus field).
- **Wins:** a 512-entry table says whether a 9-bit pattern holds three in a row, so every win check is one lookup.
- **Applying a move** returns a new state and pushes the move on a history list, so undo just pops it.
- **Game record:** the rule toggles plus the list of moves. The same record serves saves, replays, nearby play and Mirrow's learning, so there is one format to test.

## Turn flow

Title, Setup, then a loop of Choosing, Placing, Land won or tied, and Flight, until Game over. There is no confirm step: a click or tap places the mark. Input is locked while a mark is placed (the view holds on it for 2 seconds) and while a land-win plays, apart from a tap that speeds up the flight. The computer starts thinking as the flight begins, so most of its thinking is hidden behind it.

## Computer players

- **One interface:** every level answers think(state, time budget) with a move.
- **No stutter:** the search runs on a worker thread on desktop and phones, and in small slices each frame in the web build, which has no threads.
- **Time budgets, Default, to confirm:** Casual 50 ms, Strong 300 ms, Expert and Mirrow 1.5 s on desktop and 1 s on a phone.
- **Seeds:** every level takes a random seed, so tests can replay a game exactly.
- **Mirrow's profile:** Mirrow always uses Expert's search. A new profile gets a shorter time budget, so it plays about as well as Strong, and the budget grows to Expert's as it learns. The profile is a small file in the save folder with plain counts: first moves, lands chosen when free to play anywhere, the lands you send it to, and your usual reply in positions seen before. In Expert's search Mirrow plays your usual reply where it has one, more often as it learns (**Default, to confirm:** from never to 7 times in 10 over your first 10 games). Forget deletes the file. Plain counts mean it learns from the first game and costs almost nothing on a phone.
- **Master level, later:** a small network trained by self-play guides MCTS. A few megabytes, run in the Rust core through an ONNX runtime such as tract, which also builds for the web.

## World and rendering

- **Renderers:** Forward+ on desktop, Mobile on phones and headsets, Compatibility (WebGL 2) on the web. The art must look right in Compatibility first, since most people see the web build first.
- **Phone render scale:** phones draw the 3D world under a pixel budget and stretch it to the screen, with the interface at full size (`game/world/phone_tier.gd`). The stretch uses MetalFX's spatial upscaler on iPhone and iPad (Metal, iOS 16 or later) and FSR 1 wherever the Forward+ renderer runs; Godot 4.8 has neither in Android's Mobile renderer or in the web build, so those stay bilinear. Temporal upscalers are left out: they cost more on a phone.
- **Phone shadows and detail:** on phones the sun's shadow map is drawn in two passes, not four, and props lower than 0.5 m cast none (the baked shade still grounds them). Simpler versions of meshes take over sooner (4 pixels of error, not 1). Together about a third fewer triangles a frame than the desktop settings (`game/world/phone_tier.gd`). The still, solid props that are left throw their shadow through one simple shape per land (`game/world/shadow_shapes.gd`), simplified to about a pixel of the shadow map and never seen itself. Props that move, swing on ropes or have cut-out leaves keep casting their own. `tools/world/bake_shadows.gd` makes the shapes; rerun it after changing a land's art, or `tests/test_shadow_shapes.gd` fails.
- **The painted look:** one shared material for terrain, props and villagers, with a brush-stroke texture and soft shading, and a palette per land mixed at the borders by the land map. A painted sky dome and distance haze give the depth. The haze begins past the far edge of the board, as seen from the highest view, so the lands and fields in play stay crisp and full in colour.
- **Atmosphere** (`game/world/atmosphere.gd`): a sky shader with towering clouds round the horizon and thin high cloud (no steps, left out of the reflection cubemap; they drift by a global uniform, because any change to the sky's own material or to the sun redraws that cubemap over several frames, so in the Sky theme the light moves only once the sun or moon has moved 0.1 degrees), the engine's depth haze, a low mist on five faint level sheets that never read the picture's depth (raymarching it did, which made the graphics chip draw the picture in two goes, and cost a phone and a MacBook Pro over a quarter of the frame), and soft light shafts as plain cones of added light. How steeply the camera looks down picks the look, with every play view (30 degrees or more below level) on the play side: the play and whole-world views keep the haze past the board, the mist on the seams and rim and no shafts; flights, Explore and the title bring in a light haze from 30 m on, thin mist and the shafts.
- **The painted light:** every lit land surface shares one light ramp (`assets/art/painted_light.gdshaderinc`): even lit planes, a short soft turn into shadow, cool shadows filled by the sky's light, and a faint rim on shadowed edges. Each look in `game/world/world.gd` sets the shadows' colour and strength (`shade`), so it follows the sky clock. Plain surfaces from the art take the shared painted material (`assets/art/painted.gdshader`) at load. Decision (20 Dec): soft painted steps, not crisp cartoon bands. A `light()` function, so it works in every renderer, the web build included.
- **Whole-picture effects:** each build adds what its renderer can draw, so the world reads as one painting. Every build has a soft glow on the brightest light (the sun on the sky, lanterns, runes, the marks' seams) and a light colour grade that pulls the palette together with cool shadows and warm highlights, never enough to grey the play view. The web has a faint bloom and a touch less saturation; the apps have no bloom, which would lay a pale veil over the whole picture, and a touch more saturation and contrast, because their sky fill softens the colours. Lit ground and marks stay under the glow's threshold, so the board stays crisp. Compatibility (the web) uses its own lighter glow. Photo mode adds depth of field on Forward+ and Mobile, focused where the middle of the frame meets the ground; the web has none, so web photos stay sharp. Phones glow on fewer levels and draw depth of field at a lower quality, battery saver drops the glow and keeps the grade, and a headset has none until its play mode measures them. All of it lives in `game/world/post_effects.gd`.
- **Terrain:** one mesh for the board and a lower-detail ring beyond it. A land map texture stores which land each point belongs to; the art blend, the sound blend and the villagers' land all read it. The grid lines are drawn by the ground's own shader.
- **Baked shade:** soft ambient occlusion baked into each painted land, because the web build can't afford soft sun shadows and phones in a browser draw no sun shadows at all. `tools/world/bake_shade.gd` casts rays over the sky above every upward-facing surface and saves one small picture per land and height band (`assets/art/land_shade.res`, about 120 KB). In the game each picture is a decal over its band (`game/world/land_shade.gd`), so the shade needs no change to any material, falls on the marks and villagers too, and works in all three renderers. Anything drawn without light (mist, shafts, spray, glows) goes on `XoriaLandShade.KEEP_OUT_LAYER`: a decal costs time for every pixel of every layer it may touch, and on the phones' mist that was more than the mist itself. It doesn't depend on the sun's direction, so it holds in every theme, including the Sky theme's moving sun. Rerun the bake after changing a land's art; `tests/test_land_shade.gd` fails until you do.
- **Picking a field** is maths, not physics: a ray meets the ground, or in the pirate cove the raft under it at its current position, and the point gives the field.
- **Marks:** one scene per land, built from its material, with a shared rising and settling animation.
- **Grass, trees and props:** MultiMesh instances, culled by land. The region in focus draws at full detail and distant parts use simpler versions.
- **Villagers:** ways between lands come from `game/world/walk_ways.gd`: the engine's own search over the links first, then over the grid between them, one long search a frame at most. Up close it is simple steering over the walk map (`game/world/walk_map.gd`, a baked grid of where the ground is solid, level and dry, out to the island's rim, with the bridges, jumps and ladders that link its separate pieces), with a cap of 40 on phones and 120 on desktop (**Default, to confirm**).
- **Animals:** the same rules on the same walk map, which also holds the open water for those that swim. `animal_gait.gd` poses each kind as plain maths, `animal_brain.gd` decides, `animals.gd` places them and sends `called(kind, at)` for their sounds. The lands' water is solid, so swimmers are drawn slightly nearer the camera and tinted.
- **Falling water** (`assets/art/waterfall.gd`): a land's build script only lays a flat ribbon where water falls, in a material named `fall`. On import it becomes a sheet rounded across, with the seconds a drop takes to reach each point stored along it, so one scrolling pattern speeds up and stretches on the way down. The water starts clear, whitens and tears into strands, and a ring of moving foam lies on the pool in the same surface. Each mesh's falling water is one draw and one see-through layer with back faces left out, and nothing reads the scene's depth. The snowy ridge's frozen fall is solid ice made the same way.
- **Water that things move** (`game/world/water_waves.gd`): the wave equation, worked out on the graphics chip over a 7.7 m square that goes along with the camera (192 cells a side, two small pictures a frame). Bodies push aside the water they take the room of, and the drone's downwash and the falls beat on it. Every water shader reads the result through `water_waves.gdshaderinc`. It stops while nothing stirs, when the camera is over 11 m up, and with reduced motion. Waves run under banks and rafts rather than bouncing off them.
- **Pirate cove waves:** a water shader sums two or three slow waves, and the same wave function in GDScript sets each raft's height and tilt every frame, so what you see and what you tap agree. Reduced motion sets the waves to zero.
- **Ultra on desktop:** a setting for graphics cards with ray tracing (NVIDIA RTX 20 series or newer, AMD RDNA2 or newer, Intel Arc) on the Forward+ renderer. It adds soft shadows, reflections in wet paths and water, and bounce light, such as gold light glowing through pine needles. When this was written (Godot 4.7) the engine had only the low-level Vulkan ray tracing groundwork, so until a stable release ships ready-made effects, Ultra uses Godot's own bounce lighting (SDFGI), screen-space reflections and volumetric fog, and the ray-traced versions arrive later as a normal engine upgrade. NVIDIA's experimental path-tracing build of Godot is not used. The web, phones and headsets never use ray tracing. Ultra's effects come on top of the glow and grade every build has.

## Camera

- **The rig** has a target, height and pitch, and three states: play (down at a slant), flight (a curve from the current land to the next, sped up by a tap or skipped by the setting) and free flight (Explore mode, and drifting during the other side's turn).
- **The camera touches the world** during flights and free flight (`game/world/drone_touch.gd`), while it is within about 3 m of what is under it. Grass, crops, leaves, ivy and the rope bridges lean away from it and swing back a little past their rest: their shaders read where the drone is and where it was half a second ago from two global uniforms (`assets/art/drone_touch.gdshaderinc`), which costs nothing on the processor and one test a corner when the drone is high up, as in the play view. Flying low it blows up what lies on each land's ground (needles, powder snow, red dust, chaff, sand, petals, leaves, heather) and throws spray over water; its wake is the moving water's. Rafts it skims tip and settle, through the field poses that taps, marks and people already follow. A fast, low drone startles shy animals and scatters flocks, and a hovering one doesn't. Reduced motion keeps the bending and the startled animals and drops what flies about and the rocking. Not built: the dip under water (**Default, to confirm**), lanterns and bunting that swing (they are part of the lands' still meshes), and a headset's hands doing the touching.
- **Free flight** runs from a floor about 0.35 m above the ground, grass and water (waist high to the lands' people, so the drone reads as smaller than they are) to a ceiling high enough to frame all nine lands and the horizon. In Explore it goes on past the island's rim, 24 m beyond the board, and down to 18 m beside the cliffs (**Default, to confirm**): `XoriaRimShape`, baked with the terrain heights, says how far out the rock stands in every direction and at every depth, so the drone eases to a stop 1.2 m in front of it, is led round an overhang as it rises, and lifts over the edge when it comes at it from just below. Down there the lands hidden behind the rock are not drawn (`XoriaBehindRim`), or the cliffs and the lands together would be the most a phone ever draws. Leaving Explore or starting a walk from below the ground's level fades instead of gliding through the island. The floor follows terrain and props softly, so the drone never lands or clips; only what is in its own narrow path lifts it, so it fits between houses and trees, and it flies slower close to the ground. It goes through gaps too, under a bridge, a branch or a deck and between posts: `XoriaDroneRoom`, baked from the lands' own triangles, keeps every stretch of height at every spot that the drone fits in and can reach from open air. Flying low at something with a gap a little to one side, it lines itself up with the gap; flying higher, it goes over. Flights between lands use the same gaps where there is also room to rise over a person, and a drawn route uses any the drone fits through. Explore runs the world, villagers and weather with no GameSession. Photo mode pauses the world's time, not the renderer, adds depth of field where the renderer has it, and saves the frame. Walk (`game/explore/`, a prototype on the village green) is the one use of the engine's physics (Jolt): the land's hard meshes become one solid shape when a walk starts, the beds under its water are lowered so there is depth to swim in, and a capsule moves over it in physics steps while the figure and camera are drawn between them. Drifting during the other side's turn is clamped to the current land and returns along a short curve when input unlocks.
- **Walk** (`game/explore/`; `XoriaWalkDeeds` tells the achievements what has been done on it): `XoriaWalkGround` makes solid ground for the whole island from the lands' own meshes when the walk starts: the land they stand on at once, the rest about 3 ms a frame, nearest first. `XoriaWalker` moves on it with Jolt physics. Whatever is steeper than about 50 degrees is climbed by feel (a small shape cast at chest height); trees and rope ladders are climbed along a line of their own, a tree's found from its bark and leaves, so branches and overhangs never stop anyone. Leaves between the camera and the walker are dithered out in the plants' shaders (`see_through.gdshaderinc`)

## Nearby play

Players never see or choose any of this: the screens only show friends by name (UX spec). Which link the game uses depends on the two devices:

- **App and app on the same Wi-Fi:** Godot's ENet over UDP (`net/enet_transport.gd`), on every platform that has an app: iPhone, iPad, Android, Windows, Mac and Linux. Each app shouts a small beacon by UDP broadcast, and sends the same beacon straight to every device it has heard from or found, so one side finding the other is enough for both.
- **Finding iPhones and iPads:** iOS keeps sending and hearing broadcasts for apps with the multicast entitlement (`com.apple.developer.networking.multicast`, granted by Apple on request). Xoria does without it. The iPhone app registers a Bonjour service, `_xoria._udp`, which only needs the player's yes to the local network, and looks for the same service on other iPhones (`XoriaLan` in the native code). Every other app asks the network for that service with one small question (a one-shot mDNS query, `net/lan_finder.gd`); iOS itself answers, and where the answer came from is where the beacons go. The service is named after a short token made from the player id, never after the player or the device.
- **App and app with no shared Wi-Fi:** Bluetooth LE (`net/ble_transport.gd`), between iPhones, iPads and Android phones in any pairing, and between any of them and a computer. The radio is the app's own native code (below); each phone advertises Xoria's service and scans for it at once, the phone with the smaller token connects, and messages go over in chunks that fit the link. The token is in the name an iPhone advertises; Android can't choose that name for one app, so there it is in the service's data. On Android it needs Android 12, because earlier ones only let an app scan that may know the player's location, which Xoria doesn't ask for. The Mac runs the iPhone's code, so it plays with all of them and with other Macs. Windows and Linux only look and connect, whatever the tokens say, so they reach phones, tablets and Macs but not each other. A browser would join by Web Bluetooth (below). When both links reach a friend, the game uses whichever is up, Wi-Fi first.
- **A browser joins an app:** the host app serves the web build on the local network and the browser plays over a WebSocket, no internet needed. The host shows the address, the code and a QR code that opens both.
- **A browser joins by Bluetooth, not built yet:** Web Bluetooth, in Chrome and Edge only. A browser can't host over Bluetooth.
- **Two browsers play:** through the online play relay (below), which needs internet. A WebRTC data channel over the Wi-Fi, for two browsers with no internet, is not built.
- **The Mac App Store build has no Wi-Fi play** (Decision, 30 Dec): its preset sets the `relay_only` feature, the game then opens no port, and the app asks for no permission to take incoming connections. Close by, friends find it over Bluetooth; anyone else joins by invite link or 6-letter code, through the relay. The Mac download from the website plays on the local network too.
- **A browser can't** search the local network or reach a raw socket, so it always joins by a code, a QR code or an invite link.

**Native code on iPhone and iPad** (`addons/xoria_native`): the share sheet, invite links that open the app, and the Bluetooth radio. There is no prebuilt library: Godot's Xcode template already compiles an empty Swift file, and at export the editor plug-in puts `ios/XoriaNative.swift` and `ios/XoriaBle.swift` in its place and adds a few lines of C++ that start it as the app loads, so Xcode compiles it with the rest of the app (CI checks it went in, and the Mac check compiles it). Godot can't call Swift, so the Swift side listens on a TCP socket on the phone itself (127.0.0.1) and puts the port and a one-time token in the `XORIA_NATIVE` environment variable; `net/native_bridge.gd` connects, says hello with the token, and both send one JSON object per line. Everywhere else the variable is missing and nothing connects.

**Native code on Android** (`addons/xoria_native/android`, Kotlin): the share sheet, invite links that open the app, and the Bluetooth radio. Here too there is no prebuilt library: both Android presets use Godot's Gradle build, and at export `android_export.gd` copies the Kotlin files into its build template and names the class in the manifest, so Gradle compiles it with the rest of the app (CI checks it went in, `tools/ci/check_android_native.sh`). Godot starts it as the engine singleton `XoriaNative`, and `net/native_bridge.gd` sends and takes the same JSON lines as on the iPhone. What needs no Android has its own test (`tests/android/run.sh`).

**Bluetooth on computers** (`native/bluetooth`, Rust on Windows and Linux, Swift on the Mac): a small program beside the game, because Godot can't reach the radio there and a separate program can't take the game down with it. `net/bluetooth_helper.gd` starts it when Play online first opens and speaks the same JSON lines with it as `net/native_bridge.gd` does with the phones, over a socket on this computer that takes only a caller with the one-time token. On the Mac they talk through the program's input and output instead, because the App Store app may not listen on any socket; there the program runs in the app's own sandbox (`tools/ci/sandboxed_helper.entitlements`). The Rust one uses the btleplug library (MIT), whose licences ship beside it; the Mac one shares `XoriaBle.swift` with the iPhone and goes into both Mac apps just before they are signed (`.github/actions/mac-notarize`, `testflight-mac`), since only a Mac can build it. `tools/ci/build_bluetooth.sh` builds all three; CI plays the Rust one against a pretend phone, and starts the others on a real Windows and a real Mac.

The protocol:

- **Presence:** while Play online is open (and while a nearby game is open), each app advertises its player's name and a stable random player id on every link it can use. No device names are read.
- **Transport:** advertise, discover, connect to a peer or a code, send, receive and peer-left, with one adapter per link above.
- **Messages:** hello (game version, player id and name), invite (new game or a game id to resume, rule toggles, seats), accept (which says whether that app knows early draw; the host plays without it otherwise), decline, move, ack, resign, rematch and ping. The device that sent the invite hosts that game and checks every move against core, so a bad message can't break a game; on resume the same device hosts again.
- **Games:** each nearby game has a game id and is saved on both devices with its game record and the friend's player id, so several can be in progress at once.
- **Versions:** if the two devices run different rule versions, the older one is asked to update.
- **Codes:** behind "Have a code?", a 4-character code of letters and digits, such as K7RM, that stands for the device's local address, and a QR code holding a link to the game served by the app, with the code in it.
- **Dropped links:** a short drop reconnects on its own. Longer, the friend shows as away and the game stays saved on both devices until it ends or a player deletes it. The move list is the truth, so resuming replays it.

## Online play

Online play is one more transport behind the nearby play interface, so the lobby, the games and the messages stay the same (Decision, 17 Dec).

- **The relay:** a Cloudflare Worker on the free plan, in `server/relay` (TypeScript), deployed by CI from main to `xoria-relay.omniship.dev`. Each 6-letter code is one Durable Object that holds the two players' WebSockets, with hibernation so idle games cost nothing. It passes messages between the two players and holds a message for a player who is away until they come back, then deletes it.
- **What it keeps:** for each code, the two random player ids and names, messages not yet delivered, and the push address of a player who allowed notifications (see Reminders). Codes idle for 30 days are deleted. It keeps no game records, accounts or emails, and serves no game files, so it is not game hosting.
- **Reminders:** on iPhone and iPad the game asks for notification permission when the player first plays a friend far away (`net/push_notes.gd`, the native side's `XoriaPush`), and gives each of its codes the push address Apple hands the device (`_push`). Remind on a friend far away who is away sends `_remind`; the relay answers `_reminded` with why or why not (sent, online, no_push, too_soon, off, failed). A friend who leaves while a game waits on their move gets a turn ping (`_turn`, from `net/turn_pings.gd`) after 30 seconds, once per move. The ping names the game and its board (`game`, `state`); the relay adds them to the push with `content-available`, and the friend's device, woken for a moment, puts the move into the snapshot its widgets read (iOS doesn't do this for a game the player swiped away, and may delay it to save battery). The relay sends each through Apple's push service (`server/relay/src/push.ts`, token-based ES256 auth) with a 24-hour expiry and one collapse id per code, so a new one replaces the last; one reminder per player per code every ten minutes. When the 24 hours are up the room's alarm sends a silent push asking the device to take the notification away, which iOS treats as best effort, and opening the app clears Xoria's notifications. The Apple push key goes in the `relay` environment on GitHub (`APNS_KEY`, `APNS_KEY_ID`, `APNS_TEAM_ID`) and each relay deploy copies it into the Worker's secrets; without it Remind answers "off". A game's Live Activity on the friend's phone is kept up to date the same way: the friend's device gives the code where its activity is reached (`_live`), and after each move the mover sends the game as the friend sees it (`_state`), which the relay checks and pushes to the activity (`liveactivity` push, its own topic), ending it when the game has a winner. Android and the web get no notifications yet.
- **Limits:** two players per code, a few new codes a minute per address, and the same 16 KB message cap as nearby play.
- **Codes:** 6 characters in the same Crockford alphabet as nearby codes, made at random by the relay. A code stands for a game, not a device.
- **In the game:** `net/relay_transport.gd` implements the transport over Godot's WebSocket, which works on every platform including the web build. The inviting device still hosts and checks every move, and both devices save the game, so the relay is only a messenger.
- **Moving a game online:** while a nearby game runs and both devices have internet, they register a relay code for it in the background; if the local link drops, moves go through the relay. A one-device game can be sent as an invite carrying its record.
- **Taking turns apart (Decision, 25 Dec):** a saved game opens at once and plays on whether or not the friend is there. Opening it, and any link coming back or changing between close by and the relay, sends the friend the game as it stands (an invite with the record); a device that has that game saved never asks its player, it brings both copies level and answers with the moves the other side missed. A move that arrives while its board is closed goes into the saved game and shows a banner. Each move is answered with an ack, and a last move nobody acked is sent again when the friend can be reached.
- **The connection log:** `net/net_log.gd` keeps the last 300 things the link did (links opening and closing, friends coming and going, messages by kind, never names or whole codes), kept between runs. The frame meter's Connection log button shows it with Share.
- **Invite links:** `https://xoria.omniship.dev/?join=CODE&from=NAME` (`net/invite_link.gd`). The name only fills the friend's banner before anything connects. The web build reads its own address, takes the join part off it so a reload doesn't join again, and shows the inviter's banner on the title once the player has a name; Play joins the code. Universal links (iOS) and app links (Android) open the app when it is installed, from files under `/.well-known/` on the site: `tools/web/write_well_known.py` writes them on each Pages deploy from the `APPLE_TEAM_ID` secret in the `nightly` environment (the one the iOS builds use) and the SHA-256 fingerprints of the Android signing certificates in `tools/web/android_certs.txt` (the release key and Google Play's own). On iPhone and iPad the export carries the Associated Domains entitlement (`applinks:xoria.omniship.dev`), and the native code hands the opening link to the game (the Swift side wraps Godot's scene delegate to catch it). On Android the export adds an intent filter for the site's front page and Android's own check of those files (`autoVerify`), and the native code there (below) hands the link over. The share sheet is the native code's too, on both. Computers can't give a web link to an app, so on an invite the web page offers Open (`site/install/banner.js`), which uses the app's own link, `xoria://invite?join=CODE&from=NAME` (`net/app_links.gd`): the Mac app declares it, and the Windows and Linux apps register it for the player on their first start. If the game is open already, the copy the system starts passes the link to it over a port on that computer only and closes. The same offer shows in Android browsers inside other apps, which keep web links to themselves.
- **Why not WebRTC:** a move every few seconds gains nothing from a direct link, WebRTC still needs a relay for signalling and a TURN relay for blocked networks, and Godot builds it in only on the web. It stays an option for live voice or a real-time mode later.
- **Free plan headroom:** roughly 10,000 games a day. Past it, Workers Paid is 5 US dollars a month with a spending limit.

**Game Center and Google Play Games** sit on top and never carry a game. Game Center through the GameCenterKit add-on (MIT, iOS 14 and up, fetched by CI with a pinned checksum): quiet sign-in, the player's name as a suggestion, achievements and leaderboards. It has no friends or invites, so invites go through relay codes and share links. Google Play Games through the Google Play Games Services plugin for Godot (MIT, Play Games v2, only its Android library, fetched by CI with a pinned checksum into the Google Play bundle): quiet sign-in, achievements and leaderboards; it has no multiplayer, so Android invites go through the share sheet. Store ids stay on the device and are never sent to the relay.

## Widgets and other native surfaces

Widgets, Live Activities and other surfaces outside the game are native code beside it, because Godot can't run there (plan: issue #295). On iPhone and iPad they are app extensions in `addons/xoria_native/ios/<Name>/`; CI adds each to the exported Xcode project with `tools/ios/add_targets.rb` (the xcodeproj gem), with the app's team, version and build number. The game and its extensions share the App Group `group.dev.omniship.xoria`: the game writes what they show there through the native code, and they never run Godot. The first extension, `XoriaWidgets` (`dev.omniship.xoria.widgets`, iOS 17 and later), holds a widget that opens the game until the Your turn and Stats widgets arrive.

## Widgets and other native surfaces

Widgets, Live Activities and other surfaces outside the game are native code beside it, because Godot can't run there (plan: issue #295). On iPhone and iPad they are app extensions in `addons/xoria_native/ios/<Name>/`; CI adds each to the exported Xcode project with `tools/ios/add_targets.rb` (the xcodeproj gem), with the app's team, version and build number. The game and its extensions share the App Group `group.dev.omniship.xoria`: the game writes what they show there through the native code, and they never run Godot. The first extension, `XoriaWidgets` (`dev.omniship.xoria.widgets`, iOS 17 and later), holds two widgets: Your turn (small, medium and large on the Home Screen, plus the Lock Screen shapes) and Record (wins, losses, ties, lands and achievements). What the widgets show comes from `game/widget_feed.gd`: every few seconds it builds a snapshot (games with friends in progress, those waiting on the player first, each with its 81 fields, its lands, the last move and where it sends; and the player's wins, losses, ties, lands won and achievements) and, when it changed, sends it to the native side (`widgets`), which keeps it in the App Group as `widgets.json` and asks WidgetKit to redraw. The format is at the top of `widget_feed.gd`.

The Your turn widget draws one game on a single joined map of the nine lands (`World` in the extension's asset catalog), with each land's marks on small discs over its fields, the won lands showing one big mark, and the land the next move is sent to glowing. The Lock Screen shapes and notifications use one small picture per land (`Land*`). The widgets say where the move goes by position (top left, middle and so on), never by land name. The pictures are drawn as vector shapes by `tools/widgets/land_pictures.py` and rendered to PNG by `tools/widgets/make_pictures.py`; run that again after changing them. Nothing is played inside a widget: a tap opens the game through the `xoria://` URL scheme (`xoria://game?id=<game id>` asks the friend to carry on with that game, `xoria://achievements` opens Achievements), which the native side passes to the game like an invite link (`link`) and `XoriaWidgetFeed.parse_link` reads.

A game with a friend online also has a Live Activity (`XoriaLive.swift` in the same extension; iOS 16.2 and later): on the Lock Screen the world with the marks, whose move it is, where it goes and the lands each side holds; in the Dynamic Island the land the player was sent to with "Go" or the friend's name, opened out to the world and an Open game button, and shrunk to the little land beside another app's activity; the Watch Smart Stack shows the small views. `game/live_feed.gd` picks one game (the one being played, else the most recently played online game in progress), starts or updates the activity through the native side (`live`, `live_end`) and passes on where Apple reaches it (`live_token`) to the relay (`_live`). After each of this player's moves, and at the game's end, it sends the relay the game as the friend sees it (`_state`), so the friend's activity follows the game while their app is closed. The activity's shape (`XoriaGameAttributes`) is written in both the app's and the extension's Swift, and a test keeps the two the same. The app's Info.plist says it supports Live Activities.

The iMessage game is a Messages extension, `XoriaMessages` (`dev.omniship.xoria.messages`, iOS 17 and later), that plays without Godot. `add_targets.rb` copies XoriaKit's Swift files in beside its own (`shared`), so it plays by the same rules. The game travels in each bubble's URL (`ChatGame`: the moves and the two players' Messages ids), so it needs no server. Whoever starts plays cross, and the first other person in the chat to move takes ring. The extension shows the joined world with every mark and the lands to play in glowing. A tap flies into a land, a tap on a field picks the move, and Send posts a new bubble in the same session with a picture of the board, its caption naming whose turn it is by Messages' own name for that person (`$<id>`). It uses the same pictures as the widgets, and `tools/widgets/make_pictures.py` also draws its app icon.

The App Clip, `XoriaClip` (`dev.omniship.xoria.Clip`, iOS 17 and later), opens a friend's invite link (`https://xoria.omniship.dev/?join=CODE&from=NAME`) on a phone without the game. Godot can't run in an App Clip: App Clips may not use low-level sockets, which Godot's WebSocket and the native bridge need, and the engine is large. So it is native SwiftUI, added by `add_targets.rb` as an on-demand-install app embedded in `Xoria.app/AppClips`, with the app's entitlements naming it. It asks the player's name, opens the relay room for the code with `URLSessionWebSocketTask`, and plays through XoriaKit's `FarGame`, which acts like the game's side that opens a code: it invites the friend and hosts, or picks up a game the friend is sending (crossing invites settled the lobby's way). The board is the iMessage game's (`XoriaShared/XoriaBoardViews.swift`, compiled into both). At the end, Apple's overlay offers the full game. `write_well_known.py` lists it under `appclips` in the site's association file, and App Store Connect needs an App Clip experience for the invite links.

## Saves and settings

- Everything lives in Godot's user folder, which is browser storage on the web.
- Achievements and stats live there too, kept by one module in `core/` fed by game-over events; store reporters in `game/` send unlocks and scores on when signed in.
- The current game saves after every move and resumes on launch.
- Settings: theme (System, Light, Dark, Sky; Light until the player picks another), camera flight on or off, sound and music levels, vibration, reduced motion, the rule toggles, and Mirrow's games with Forget.

## Theme, logo and fonts

Colours come from design-beacon: `tools/theme/export_theme.mjs` reads its colour tokens at a pinned commit, lays Xoria's skin over them (`tools/theme/xoria.css`, in the same format as the project skins in design-beacon) and writes `game/ui/theme_tokens.gd`, one set of colours for Light and one for Dark. The UI reads colours only through `XoriaPalette`, so it holds no raw colour values. design-beacon is a public repository, so the export needs only Node, no token; CI checks that the committed file matches the export. To change a colour, change the skin and run `node tools/theme/export_theme.mjs`. The reading font stays Inter, the stand-in the canvas uses, until design-beacon offers one that suits the game.

Light is the morning and Dark the night: Light gives frosted cream glass with dark text, Dark the warm dark glass of the canvas, and the world's sun, sky, ambient light and fog follow (a fresh early sun, or a cool moon under a deep blue sky). System follows the device where it can say, and Dark where it can't. Sky follows the real sky: `XoriaSkyClock` (core) works out the sun's and moon's position from the device's local clock and date at a fixed latitude of 45 degrees north (no location is asked for) and the moon's phase from the date; once a second the world's light comes from whichever of the two gives more, blending from moonlight or starlight through a golden hour to full day, with shadows that move with it, and the menus use Light while the sun is up. The game changes theme at once, without a restart: `XoriaThemeSwitch` swaps each colour on screen for the same token of the other theme.

The display font, Almendra, and the logo are game assets in `assets/ui/`, as the Art bible and the canvas's Brand tab set out.

## Performance budgets

**Default, to confirm:**

| Budget | Desktop | Mid-range phone | Web on a laptop | Quest 3 |
| --- | --- | --- | --- | --- |
| Frames a second at the play view | 60 | 30 | 30 | 72 at least, 90 aimed for |
| Triangles on screen | 80,000 | 30,000 | 30,000 | 100,000 for both eyes |
| Draw calls | 600 | 200 | 200 | 150 |
| Memory | 1.5 GB | 600 MB | 500 MB |  |
| Time to the title screen | 5 s | 8 s | 10 s |  |
| Download | Under 300 MB | Under 150 MB | Under 40 MB to start |  |

**On a computer:** the game draws up to about 60 frames a second. While its window can't be seen (minimised, on another desktop, behind other windows) it runs at 10 frames a second, enough for a friend's moves to arrive (`set_frame_cap` in `game/main.gd`). A screen of more than 4 million pixels, such as a Mac's Retina screen or a 4K one, gets two edge-smoothing samples a pixel instead of four (`desktop_msaa` in `game/world/phone_tier.gd`).

**A computer stays cool and quiet** (`game/world/phone_tier.gd`; goal, 27 Dec: no loud fans while playing). It draws about 60 frames a second however fast its screen, at a rate the screen divides into, and no more 3D pixels than a 2560x1440 screen has; a sharper screen gets the picture stretched up, by MetalFX on a Mac and FSR elsewhere.

**A device that can't keep up** (`game/ease.gd`; goal, 27 Dec: smooth on low end computers and cheap Android phones). The frame rate gives way first on a phone. When 30 frames a second on a phone, or 60 on a computer (or its screen's own rate, if lower), comes out short for about three seconds of play, the picture goes down one of four steps, each with fewer pixels in the 3D picture; the interface stays sharp:

| Step | Also leaves out |
| --- | --- |
| 1 | on a phone the mist and the shafts of light; on a computer half the edge smoothing and the finest shapes in the distance |
| 2 | the glow; on a computer the mist, the shafts and the rest of the edge smoothing |
| 3 | the sun's shadows; from the next launch, all but two villagers and two animals in each land |
| 4 | the baked shade |

It never goes back up during play. The step is kept for the next launch, and the first launch of another day tries one step up. If the last step is no faster than the full picture, the picture wasn't the cause (a browser holding frames back, for one), and it all comes back. The performance check's report names the step. A web page opened at `?full` always draws everything, which the screenshot tests use.

**Menus:** a menu with a dimmed background holds the world still. The world is drawn once into a picture (`game/world/still_world.gd`), its own drawing stops, and the menu gets a frame rate of its own, up to the screen's (30 with Battery saver on; [how it is found](../phones.md#how-many-frames-a-second)). A setting redraws the light only when it changes the light.

The performance check beside the frame meter shows what each part of the picture costs on a real device ([how to run it](../phones.md#finding-what-slows-a-phone-down)).

## Testing and CI

- GitHub Actions runs the tests headless on every pull request and blocks the merge when they fail.
- On main it exports the web build and deploys it to GitHub Pages with the org's project manifest. Nightly test builds for every platform go to GitHub Releases and TestFlight; stable builds come from release tags. The README's Builds and releases section has the channels.
- **Tests that must exist:** every rules edge case in section 1 of the Game design tab; each computer level beating the one below in a seeded match of 100 games; Mirrow picking up a scripted habit within 5 games; game records surviving a save and load; the nearby play messages over a fake transport; and tap picking on a swaying raft.
- **XoriaKit** (`native/XoriaKit`) is the rules in Swift, for native surfaces that play without Godot (the iMessage game, the App Clip, the Watch), and `FarGame`, which plays an online game through the relay. The GDScript rules stay the reference: `tests/test_rules_cases.gd` checks seeded games with every rule toggle against a shared cases file, and the `xoriakit` job replays the same file with `swift test`; both are part of the required check, so the two can't drift.
- Scenes, art and feel are checked by hand on real devices, and a pull request says plainly when they haven't been.

## Licence and stores

The code is AGPL-3.0 like the rest of the org. AGPL and Apple's App Store terms clash, so the iOS and Vision Pro apps need the same dual-licence setup eyeread has. The web, desktop and Android builds are fine as they are. The web build uses Godot's export without threads, which runs on GitHub Pages with no special server headers.

## Built ready for headsets

Headsets come after the first release, but adding them must not mean reworking the game or changing engines. The first release follows these rules from the first sprint, and a pull request that breaks one is not merged.

- **Same engine:** Godot 4.8 runs Meta Quest and Android XR headsets through OpenXR.
- **The world is one scene at real scale:** the board is built in metres under one root node, and nothing in it depends on where the camera is. The headset build only scales that node and puts it on a table.
- **The camera stays out of the game:** GameSession never moves the camera; it says the turn changed. In a headset the same signal lights a trail to the next land, and the view never moves.
- **Input arrives as a ray:** game code gets "point along this ray" and "select", never mouse or touch positions, so mouse, touch, controllers and hands all feed one field picker.
- **Screens can live in the world:** menus and the in-game bar are Control scenes that also render on a panel in 3D, with no layout that needs the whole screen.
- **Whole-picture effects switch off in a headset** until the headset play mode measures them on a Quest, and the art works in the Mobile renderer as well as Compatibility.
- **Sized for the headset:** each land has a lower-detail version inside the Quest budget.
- **Sound in 3D:** marks, villagers and land sounds play from where they happen.
- **A headset check from day one:** a small XR test scene puts the real board on a table and runs on a Quest 3 at every stage.

## Headsets and phone AR

- **Meta Quest:** Godot's OpenXR support with the Godot OpenXR Vendors plugin (version 5 needs Godot 4.6 or later) gives passthrough, hand tracking, the room's tables and walls, and spatial anchors. The build is an Android export for the Meta Horizon Store. The board goes on the table from the room setup, else on a detected flat surface, else in front of the player at table height, and is saved as an anchor. A pinch is the click. Mobile renderer with foveated rendering, dynamic resolution and Application SpaceWarp.
- **Two Quests at one table:** Meta's shared spatial anchors, if the vendors plugin exposes them; until then each headset places its own board and nearby play keeps the games in step.
- **Apple Vision Pro:** Godot 4.8, which the game already uses, runs games natively on visionOS in full, mixed and progressive immersion with the Mobile renderer and hand tracking. Immersive sound uses Apple's PHASE through a plugin, and a window beside other apps uses the GodotRealityKit plugin. Until Godot can find a real table on visionOS, the board sits in front of the player at table height.
- **Phone AR:** Android through the GodotVR ARCore plugin, which is early; iOS needs a native ARKit plugin, since Godot 4 has no maintained one. Plugin work beside the game, not a rework.
- **Order:** Quest, then Vision Pro, then phone AR.
- **Testing:** the rules and AI tests don't change; everything in a headset is checked by hand on the device.

## Open technical questions

- Whether Expert fits its time budget in GDScript on the web, or needs the Rust core.
- Whether the Compatibility renderer carries enough of the look on the web, or the web build gets a simpler profile.
- Whether the OpenXR Vendors plugin supports Meta's shared spatial anchors.
- Whether Godot can find a real table on visionOS.
