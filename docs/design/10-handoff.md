# Handoff

How game studios document a design and hand it to the people who build it, and how Xoria follows that. This tab owns the acceptance checks, the decision log and the open questions.

## How studios do it

- **One living set of documents.** The game design document (GDD) starts as a concept and grows with the game. It is updated whenever the build changes, and split into parts so each person keeps their own part current.
- **A document per craft.** Beside the GDD, studios keep an art bible (visual rules and asset specs), a story bible (world, characters, tone), a technical design (engine, architecture, budgets) and a production plan.
- **A one-page overview first.** Pitch, pillars, audience and platforms on one page, so anyone can check a decision against it.
- **Specs a builder can check.** Each feature gets a short brief: what the player gets, the rules, states and edge cases, what it depends on, and acceptance checks.
- **A decision log.** What was decided and why, so settled questions stay settled.
- **Docs linked to tickets.** Each feature links to its tracked issues, so a design change shows which work it touches.
- **Stages.** Prototype, vertical slice (one small part finished to final quality), alpha (every feature in), beta (all content in, then fixing and polish), and release.
- **A walkthrough to hand off.** The designer walks the builders through the documents and mockups, and questions get answered in the documents, not in side chats.

Sources: [Game design document, Wikipedia](https://en.wikipedia.org/wiki/Game_design_document) and [The living GDD real studios use, allo.io](https://allo.io/blog/en/game-design-document-template/).

## Xoria's document set

Each fact lives in one tab, and the others point to it.

| Document | Where | Owns | Owner |
| --- | --- | --- | --- |
| One-page overview | At a glance, top of the Game design tab | Pitch, pillars, platforms | MJ |
| Game design (GDD) | Game design tab | Rules, modes, camera, the world, villagers, computer opponents | MJ |
| Art bible | Art bible tab | The style, flavours, logo and type, Blender steps, land prompts, asset specs | Art lead, an AI agent (Production plan tab) |
| Story bible | Story bible tab | Backstory, the lands' people, words we use | MJ |
| Land sheets | Land sheets tab, and one board per land on the canvas | Each land's mood, work, goofing, animals, camera touch and villagers | MJ |
| Technical design | Technical design tab | Engine, architecture, repo, nearby play, budgets, headset build, licence | Lead developer, Claude Code (Production plan tab) |
| UX and mockups | UX spec tab, and the Xoria visuals and UX canvas | Screens, flows, controls, words on screen, headset UX | MJ |
| Feature specs | Feature specs tab | One brief per feature | MJ and the lead developer |
| Audio brief | Audio brief tab | Every sound and the music | Audio designer, an AI agent (Production plan tab) |
| Production plan | Production plan tab | Team, tracks, play modes, priorities, dependencies, stages, risks, cuts | MJ and the lead developer |
| Decisions and open questions | This tab | Acceptance checks, decision log, open questions | MJ |

## Acceptance checks for the first release

- **Rules:** every edge case in section 1 of the Game design tab has a test, and the headless test run passes in CI.
- **Readability:** in every land and on every border, a tester can find the land to play in, the open fields and each mark in under a second from the play view, on a phone.
- **Look:** the world matches the shared style and each land its flavour in the Art bible, every border fades over its band with no hard line, and every land holds up at ground level in Explore.
- **Computer:** each level beats the one below most of the time; Mirrow picks up a scripted habit within 5 games; Expert answers within its time budget on a mid-range phone.
- **Nearby play:** two phones, or a phone and a browser, find each other and finish a game with no internet, in two taps when both have the app; a game with a friend who goes away resumes when they return.
- **Speed:** the performance budgets in the Technical design tab hold.
- **Privacy:** Mirrow's saved games never leave the device, and forgetting them clears them.
- **Headset-ready:** the rules under Built ready for headsets in the Technical design tab hold, and the XR test scene runs on a Quest 3.

## Decision log

Decisions that stand, all by MJ. Anything replaced has been taken out of the tabs.

| Date | Decision |
| --- | --- |
| 10 Dec | Mockups and design first; someone else builds the game |
| 10 Dec | A 3D world where the nine lands touch and blend, with tall mountains as borders only in some places |
| 11 Dec | Top-down play camera with a drone flight between turns |
| 11 Dec | Engine: Godot (4.8 since 18 Dec) |
| 11 Dec | World named Xoria; title Xoria: Ultimate Tic Tac Toe |
| 11 Dec | The first release ships computer players, including Mirrow, the Watcher, who learns from your games (name suggested by Claude) |
| 11 Dec | A pirate cove whose raft fields sway on the waves |
| 11 Dec | Each handoff document gets its own tab |
| 11 Dec | One shared painterly style in the manner of fantasy concept art, with a light flavour for each land, because nine full styles made the map look patchy |
| 13 Dec | Pine wood fields are dirt, with mossy ways between them, so the grid reads at a glance (MJ) |
| 13 Dec | Marks keep their land's natural colour, with no blue or amber paint or glow: the cross and ring shapes are enough to tell them apart (MJ) |
| 14 Dec | Tall props stay where the art puts them; in the play view, anything that stands in front of a field of the land in play fades see-through, and comes back when the view moves on (applies to every land) |
| 11 Dec | Headsets come after the first release with no rework or engine change, in the order Meta Quest, Apple Vision Pro, phone AR |
| 11 Dec | Explore mode in the first release: drone flight low or high, no walking, with a photo mode; every land polished at ground level |
| 11 Dec | A desktop Ultra setting for ray tracing, on top of a look that works without it |
| 11 Dec | Lands are written up one at a time in the Land sheets tab, each with work, goofing, animals, a concept sketch, a story and four villagers |
| 11 Dec | Ice masons live on the snowy ridge |
| 11 Dec | The village green and the river plains merge into one village green; the new land is the blossom hills of cherry and almond orchards |
| 11 Dec | The camera touches the world (grass, water, light props) on drone flights between lands and in Explore; there is no opening flight behind the falls |
| 11 Dec | Story shots show example lands, since every game visits the lands in a different order |
| 11 Dec | Xoria gets a logo and its own display font, Almendra (MJ's pick), shown on the canvas's Brand tab |
| 11 Dec | AI agents build Xoria with free tools only, assigned to each role in the Production plan tab; MJ merges and approves |
| 11 Dec | Play and Play nearby merge into one Play button; New game offers a friend nearby |
| 11 Dec | Free art and audio run on MJ's Mac first, pooled with Kaggle and other free GPU tiers |
| 11 Dec | Every asset is MJ's or no one's: outputs of open models MJ runs, CC0 or public domain. Tools whose free outputs someone else keeps rights in, such as Meshy's CC BY models, are out |
| 11 Dec | Public domain painters, Raja Ravi Varma among them, are references to blend from, never to copy |
| 11 Dec | The build runs in Claude Code on MJ's existing Claude plan |
| 12 Dec | The work splits into four tracks, Game, Computer players, Graphics and Audio, each with its own folders, label, epic and Claude Code session, a priority and what it depends on |
| 12 Dec | The game is built one play mode at a time, starting with local play on one device, then the computer, Explore, nearby play and later headsets |
| 12 Dec | The first Claude Code session only organises and sets up the work (installing the tools, repo, CI, labels, epics, milestones, issues and a project board) and writes no game code |
| 12 Dec | Fonts must be open source (such as the SIL Open Font Licence) or free to use with attribution; their licence and credit are recorded in LICENSING.md |
| 12 Dec | The repo is omniship-labs/xoria (public since 12 Dec), work is tracked in GitHub issues with a project board, and the design lives in the repo's docs/design folder |
| 12 Dec | Art and sound come only from open models MJ runs, plus CC0 or public domain. ChatGPT, Gemini, Cloudflare's FLUX.1 schnell and Stable Audio are out: key art, the sky and store art move to Z-Image-Turbo, and one-shot sounds and ambient beds move to ACE-Step and CC0 packs |
| 12 Dec | Hunyuan3D is dropped. 3D starting shapes come from TRELLIS.2 through the trellis-mac port on MJ's Mac, in model mode (12 GB cap); Meta's DINOv3 licence, which it uses, is accepted. RMBG-2.0 (CC BY-NC) is not used, because input pictures already have transparent backgrounds |
| 12 Dec | Play mode 1 runs on grey meshes only. All land art is one Land art epic, one issue per land with its borders, marks and win looks, plus one Game task that puts every land into the grid. This replaces the two finished lands in the vertical slice |
| 12 Dec | Play mode 1 is done when a full game plays on the web and desktop; the phone check comes at alpha with the phone builds |
| 12 Dec | Replay is low priority in play mode 2 and first on the cut list; Game over hides the Replay button until replay exists |
| 12 Dec | Mirrow always uses Expert's search; a new profile thinks for a shorter time, playing about as well as Strong, and the budget grows as it learns |
| 12 Dec | project.config.json is the editable source of the project's facts, and the web deploy writes omniship-project.json next to the export for the org homepage, as murmur and envdock do |
| 12 Dec | The drone flight dips to villager eye height (about 2 to 3 m) and flies level to the next land so you see it as the people living there do, then rises and turns to look straight down: about 3 s between neighbours and 4 s corner to corner, a tap eases it into its stop, it glides to rest on the play view with no snap, and each land may give its own route once its model exists |
| 12 Dec | Player colours are cross #55c8ff (sky blue) and ring #ffa04d (amber), from the mockups canvas |
| 13 Dec | The autumn grove is replaced by jungle falls: a dense jungle with a tall mountain and a tall waterfall (MJ) |
| 14 Dec | Nearby play has no Host or Join step. Everyone on the A friend nearby screen can be seen by friends close by: you tap a friend's name, they accept, and the game starts. No screen names the link (Wi-Fi, Bluetooth, network, address or browser), and the screens carry no explanations beyond a one-line hint |
| 14 Dec | Each player chooses a name the first time the game opens, with a playful default they can shuffle or change. Device names are not used, because phones and browsers don't reliably share them |
| 14 Dec | Several nearby games can be in progress at once. When a friend goes away the game is saved on both devices and resumes when they return; meanwhile the player is free to start other games. A player can ping a friend who is close by, to pick up a shared game or start a new one |
| 14 Dec | The code and QR code are a fallback behind "Can't find them?": the QR code lets a friend without the app join from a browser, and the code covers devices without a camera or when finding each other fails |
| 14 Dec | The scoreboard keeps wins, losses and draws per opponent on this device only. It shows as a line on the Game over panel and as a Scoreboard card in Settings with Reset; the Title screen gets no new button |
| 14 Dec | The play and world views look down at a slight slant, 30 degrees off straight down, instead of straight down, so trunks, sides and places read as a 3D world. Drone flights start and end on that view |
| 14 Dec | The Light theme is the morning and the Dark theme is the night, for the menus and for the light in the world. Dark keeps the canvas's warm dark glass; Light is frosted cream glass with dark text. Both are made in the game engine from design-beacon's tokens, with no new art |
| 14 Dec | A fourth theme, Sky, follows the real time of day and moon phase: the sun moves across the sky with the device's clock and casts moving shadows, the moon lights the night as brightly as its phase, and the menus use Light while the sun is up and Dark after sunset. No location is asked for; the game assumes a middle latitude |
| 14 Dec | Snowy ridge: the fields are panes of thin ice; a cross is two ice bars on the pane, a ring a hole broken through it. Tall peaks on its north edge, with a frozen waterfall into the cut lake |
| 14 Dec | Logo: XORIA with the X and O drawn as the cross and ring marks and RIA in Almendra, with ULTIMATE TIC TAC TOE under it. The app icon is the two marks on warm dark glass for now; a painted floating island of the nine lands may replace it once the lands are finished |
| 15 Dec | Lands are not held to a rigid grid. A land places its own fields: anywhere inside it, with gaps, at their own heights, tilted, square or round, and may shrink or move them. Each field keeps its order (nearer its own grid spot than any other). Marks, taps and the field cursor follow each field; where the game did not allow a layout, the game changes (issue #185) |
| 15 Dec | The playable web build is hosted at xoria.omniship.dev now, updated on every merge to main, with the info page at /about/. itch.io and Steam wait |
| 15 Dec | The play view slants further, 60 degrees off straight down (was 30), so the land fills the screen and reads as a place. The whole-world view keeps 30 degrees so all nine lands stay in view. Drone flights start and end on the new view |
| 15 Dec | Jungle falls: the fields are nine old mossy stone platforms lifted and tilted by roots (concept `jf-concept-ruins_s103`). The slim mountain stands in the land's south-east corner, on the island; the south border is the island's cliff, with the pool's overflow pouring over it |
| 15 Dec | Jungle falls marks: the cross is two carved stone columns bound with lianas, one broken and fallen across the other; the ring is a carved stone ring of worn blocks |
| 16 Dec | The island's edges (concept `edge-lands_s103`): each land carries its own edge down the island's side (granite and roots under the pine wood, ice under the snowy ridge, slate under the cliff falls, red sandstone under the rust wastes, pale limestone under the pirate cove, mossy stone and blossom under the blossom hills; the jungle falls and standing stones keep their own cliffs), all joining one tapering rock whose point is lost in the cloud sea. The pirate cove's sea ends 12 m past the board and pours off the edge. The cloud banks lie a few metres under the rim near the board so the edges show |
| 16 Dec | The island is round (concept `round-island_s102`, R2): the nine lands sit in the middle of a circle 29 m from the board's centre, each outer land trimmed to it and filled out to it with its own ground and props (the jungle falls with a strip of its mossy edge ground and trees, the standing stones with heath of turf, heather, gorse and boulders). Each land's own edge runs round the circle, over one cone of rock that narrows to a point just above the cloud sea, which now lies lower so the whole rock shows |
| 16 Dec | All nine lands share one scale: a villager is 1 m tall and village green's cottages are the anchor for buildings. Props that don't fit the scale reference in `02-art-bible.md` are resized to it, and later lands follow it from the start (issue #202) |
| 16 Dec | How to play shows on its own once, before a player's first game, so new players learn the rules before their first move. It can be skipped, and is reachable again from the menu and Settings |
| 17 Dec | Online play: friends in different places play through one small relay, a Cloudflare Worker on the free plan, over the same messages as nearby play. No WebRTC or TURN, since a turn-based game gains nothing from a direct link. The relay serves no game files and keeps no game records: both devices save each game, and the relay only holds a message until the friend receives it. Players invite by a link or a 6-letter code; not from Game Center, whose add-on has no invites (18 Dec). A game can move to online play mid-game or between games |
| 17 Dec | The two cloud giants who stood for the players are dropped from the game and the story. The players' cards show who is playing |
| 17 Dec | Achievements and stats on every platform: the game keeps its own achievements and win rates on the device, with an unlock toast and an Achievements screen. On Apple devices unlocks and scores also go to Game Center, on Android to Google Play Games. Leaderboards: online wins, online win rate, win rate against each computer level and Mirrow (each after 10 games), and fewest moves to beat Expert, each also weekly. A hidden joke achievement is earned by losing to Beginner |
| 17 Dec | Small screens and accessibility: every menu fits a small phone (390 by 700 points) without scrolling, with a compact layout of its own where the wide one would not fit (New game's rules on a sheet, Settings as a list of sections that open one at a time). Settings gains an Accessibility section with Text size and High contrast; every control has a screen reader name and touch targets are at least 44 points |
| 18 Dec | Phones held sideways get a layout of their own instead of the desktop one at half size: the wide layouts on a short base about 480 points tall, so text keeps about its upright size, with New game, Settings, How to play and Paused pulled in so nothing scrolls. The website on a phone follows the same rules, using the browser's pixel ratio |
| 17 Dec | The achievement list in Feature specs 13b and the Achievements screen and toast boards on the canvas are approved as drawn. Achievements open from a button on the title; on phones the screen is two tabs so nothing scrolls |
| 18 Dec | The game moves to Godot 4.8 |
| 18 Dec | Casual is easier for new players: it looks one or two moves ahead and plays about three moves in ten hastily. The computer levels get cloud names: Wisp (Beginner), Mist (Casual), Nimbus (Strong) and Thunderhead (Expert, shown as Impossible); names only, looks later |
| 18 Dec | Play modes are two kinds of game: the computer, or a friend. A friend game is Offline (take turns on this device) or Online (each on your own device). Nearby play and online play become one mode for players, Online, on one screen, Play online, with one code screen; whether a friend is reached on the same network or over the internet stays internal and is never shown. An offline game can Go online mid-game (was Send to a friend far away) and Game over offers Play again online; an online game stays online. Far and away counts any online win. Boards in the Play modes row of the canvas, approved as drawn. |
| 19 Dec | The opening at launch is off for now: no studio card on a blanket of cloud and no clouds parting. The game goes from the launch screen straight to the title, with the clouds already open. The code stays, so it can be turned back on |
| 19 Dec | The first frame at launch draws no 3D, only the launch screen, so the world's shaders compile after iOS has seen a frame (an iPhone build was closed for taking more than 10 s to show one). The phone apps compile the clouds' lighter path only, which they already used |
| 19 Dec | Bluetooth for nearby play is built now, iPhone and iPad first, since Wi-Fi discovery between iPhones needs Apple's multicast entitlement. Native iPhone code (share sheet, invite links that open the app, Bluetooth) is Swift compiled into the exported Xcode project, with no prebuilt library, and the game reaches it over a local socket |
| 19 Dec | On a phone the launch glides: the launch screen fades into the title view as it was (the long lens over the board), and the camera then glides for about 3 s down to the title's resting shot, a drone's view low over the south edge where the blossom hills meet the jungle, looking north over the village to the snowy ridge, with the play lens. The logo fades in at its usual place as the glide slows, and the buttons just before it lands; a tap lands it at once. Wide screens, reduced motion and flights off go straight to the title. Starting a game from the title glides on from that shot into the first view instead of cutting |
| 19 Dec | Wide screens (the website and desktop) get the launch glide too, ending on their own framing of the same drone shot, a little higher and further back so the snowy ridge still shows under the logo. The title rests on that shot with the play lens on every screen. Leaving Explore glides from wherever the drone is back to the title shot (reduced motion fades) instead of cutting |
| 19 Dec | Leaving a game for the title glides back to the title shot too, as leaving Explore does. A phone held sideways uses the wide framing of the shot, and turning the phone during a glide carries it on to the new framing instead of cutting |
| 20 Dec | Screens fade in when a button opens them, and switches, segmented choices and choice cards slide or fill in instead of jumping, everywhere in the game; reduced motion keeps them instant. The dimming behind a screen reaches the screen's edges, under the clock and the home bar |
| 20 Dec | The New game level cards show only the character's name, easiest to hardest from left to right, with no strength word and no line under them; screen readers still hear the level |
| 20 Dec | Who starts shows for Online too (You, Your friend, or a coin toss). The choice goes with the invite: a friend who opens the code starts the game the way the sender chose |
| 20 Dec | Invite sent shows only once the share sheet says the link was sent; closing the sheet without sending leaves the player where they were |
| 20 Dec | The flat cloud sheet under the island is off |
| 20 Dec | On Play online, a saved game with a friend who is away says when it was last played and has Remove; a reminder ping waits for push notifications. Ready to play's empty line says friends close by show up there, and to invite friends far away |
| 20 Dec | Push notifications on iPhone and iPad: Remind on a friend far away who is away sends them one notification, and a friend who leaves while it is their move gets a turn ping. Each lasts 24 hours, after which the relay asks the device to take it away; opening the app clears them |
| 20 Dec | The cloud sea under the island and the blanket of cloud that parted at launch are taken out of the code, not just switched off. The ring of 3D cloud banks round the island went too (23 Dec): since the round island it lay too low and thin to show, yet every frame still paid for it. The clouds painted into the sky and the low mist stay. The studio card opening stays in the code, still off |
| 20 Dec | The air round the island (concept paintings: layered mist, pale far land, huge skies, light breaking through): the sky is painted in the engine with towering clouds round the horizon and thin high cloud; on drone flights, in Explore and at the title the haze comes in close enough to turn the snowy peaks and far lands pale blue-grey; low mist lies along the seams between lands and round the island's rim, and in those views drifts thinly over the lands too; soft shafts of light fall onto a few spots. At the play and whole-world views the haze stays past the board, the mist keeps to the seams and rim and the shafts are off, so the fields stay crisp. All of it is plain geometry or the engine's own haze, so every build shows it |
| 20 Dec | Whole-picture effects are allowed where each renderer draws them, replacing the earlier rule of none outside desktop Ultra: glow and a colour grade on every build, depth of field in photo mode on desktop and phones, lighter on phones and with battery saver, none in a headset until measured |
| 22 Dec | A computer player is always called by its character's name (Wisp, Mist, Nimbus, Thunderhead, Mirrow), never "the computer", wherever a game shows its players; New game keeps The computer as the choice against A friend |
| 22 Dec | Computer players' names take a colour of their own, violet (token `COMPUTER`), whichever mark they play, so a computer is never mistaken for a person. People keep their mark's blue or amber, and the marks and maps keep blue and amber for both |
| 22 Dec | Early draw: a game ends and is announced as a draw as soon as neither player can still make three lands in a row, instead of being played out. It is a rule setting, on by default. With most boards wins on, it ends only once the land count can no longer change the result. Online, it is used only when both apps know it |
| 22 Dec | The blossom hills cross is made of thick boughs, about as heavy as the ring; the earlier thin branches were hard to see on the gravel |
| 22 Dec | The village green's fields are modelled, not painted: every crop stands in turned soil, plots have worn edges and the canals wander a little. The Bell Mill moves wholly inside the land so cliff falls no longer cuts into it |
| 22 Dec | The cliff falls' fields are modelled too, not painted: each stack top is worn to its own shape and carries its own cliff-top meadow of grass, flowers, ferns and slate, inside a kerb of rough slates |
| 22 Dec | The standing stones' marks are always stone; the second look in heather is gone |
| 22 Dec | Every mark on the board, small and great, has a subtle glow on the ground round it, in the light of its own land: gold in the pine wood, ember orange in the rust wastes, turquoise in the cove, rune pink at the standing stones and so on (`GLOW_COLOURS` in `game/marks/marks.gd`). It is the same for both players, so marks keep their natural colour and shape alone still tells cross from ring (revises the no-glow part of the 13 Dec decision) (MJ) |
| 22 Dec | The play view is clear and in full colour again: no scenic haze or drifting mist at any play angle (only on flights, in Explore and at the title), a lighter colour grade on every build, and the pine wood's leaves back to teal and olive greens from near-black |
| 22 Dec | Widgets and push notifications are built next. On iPhone and iPad the widgets are an app extension that CI adds to the exported Xcode project, sharing the App Group `group.dev.omniship.xoria` with the game; small and Lock Screen widgets use the mini map look, medium and large a top view of the lands (plan: #295) |
| 23 Dec | The flight between lands feels like a bird's: it swoops down, always faces the way it flies, and follows the land closely, rising over roofs, trees and hills and sinking back after them, with the mountains and the sky in view, then climbs and turns back into the next play view, on phones as on wide screens. This replaces two rules of 17 Dec: that the view shows the lands only on the way, and that it leans at most 30 degrees to the side |
| 23 Dec | The line under XORIA on the title screen is set in Inter Bold, the same as the wordmark on the website and in the README. Almendra stays for XORIA itself and for titles |
| 23 Dec | All music is code: every piece is written as notes from the main theme and played with CC0 instrument samples by script, with no AI audio in the game. Title (small orchestra), menus (storybook folk) and win (village band) are arrangements of the main theme; the ACE-Step sketches are reference only. Each land's version has its own character, and the whole-world view plays a music box version from the same sheet |
| 23 Dec | New players learn by playing. The first game starts by itself before the name is asked: a short lesson on one land, then the whole world against Wisp. How to play no longer shows by itself (replaces the 16 Dec decision) |
| 23 Dec | Characters may speak. Wisp tells a little of the backstory and teaches the rules in a few short lines around the first game, and one line of help each turn shows in a player's first three games. This replaces the rule that nothing is explained in words during play |
| 23 Dec | The title, the flights and Explore are clear and in full colour too: the haze only softens the farthest land and the mist is thin. The wash behind the interface is drawn in the Dark theme only, since in the Light theme it paled the lands. This replaces the 20 Dec look of pale far lands in those views |
| 23 Dec | The iPhone, Android and desktop apps show the same full colour as the web game: no bloom over the whole picture, thinner mist and a touch more saturation and contrast in their renderers |
| 23 Dec | Music: four tunes, each with one job. The music box waltz is the main theme with a version per land; small orchestra plays on the title screen, village band at the end of a game and on land wins, storybook folk in menus, pauses and at night. Land versions stay in step so they crossfade; with the whole world in view, the main theme plays as sketched. A theme choice in Settings may come later |
| 23 Dec | No screen clips or runs off at any text size: choices and button rows that do not fit slim down or stack, and the Who starts pill keeps more room round its mark and word |
| 23 Dec | Villagers are little people: a big round head with a simple face, a tunic, short legs and real arms, each with a hat, colours and a tool of their own (picked from four looks). Every land has its four named villagers, plus a child and a helper where the device shows six. They are posed in the shader instead of on a rig, so each one is a single draw |
| 23 Dec | Every villager has a mind of their own, run by simple rules on the device: needs, mood, a friend, two quirks, a side they take and a memory of the last five games in their land, kept between games. No AI model and no internet. Someone let down three games running changes sides, except a true fan (**Default, to confirm**) |
| 23 Dec | Jungle falls is rebuilt as an Amazon jungle, without palms (replaces the stone ruin of 15 Dec): nine moss-topped slabs lifted by roots over a jade river, at clearly different heights and tilts; a flat-topped red-brown mountain on the west side with the tall fall in the play view; kapoks with buttress roots. Its marks are two pale kapok limbs lashed with lianas, and a ring of two twisted lianas. Leaves are solid shapes, for phones |
| 23 Dec | The village green's Bell Mill is a windmill, not a water mill: a round whitewashed tower with a timber stage, a thatched cap with the village bell and four big canvas sails that turn. It keeps its corner and its name, and the sails' whole circle stays inside the land |
| 23 Dec | The village green's houses are in the style of an old Dutch village, to go with the windmill: a green timber farmhouse under thatch, a brick bakery with a stepped gable and a striped awning, and a blue timber cottage under clay tiles, all with white trim, painted shutters and tulip boxes. They replace the plain whitewashed cottages and stay on the same spots |
| 23 Dec | Jungle falls is turned round east to west: its mountain, fall and kapoks stand on the east side (replaces the west side of the rebuild), because the title's resting shot looks north across the west side and they hid the snowy ridge on phones and wide screens. Only low trees stand on the west side |
| 23 Dec | Rust wastes is reworked as a salvage yard (replaces the packed-sand fields and flagstone lanes of 14 Dec): nine riveted decks of an old machine, half swallowed by red dunes, each in its own worn paint (teal, cream, ochre or bare iron), height and lean. The land steps down from 1.6 m in the north-west to ground level in the south-east, on terraces of banded sandstone, with a dry riverbed through it. The Old Engine is modelled in full and stands in a dug-out yard where the play view sees it, with banded sandstone buttes and an arch behind. The pipe cross and the gear ring stay. **Default, to confirm** after a look in the game |
| 23 Dec | Every land gets its own animals, sea life included. Each kind moves the way it does in nature, lives only where it really would, and greets, plays with and chases the others and comes up to villagers. Their minds are simple rules on the device, without memory |
| 23 Dec | Waterfalls look like real falling water in every land that has one: clear at the lip, faster and whiter on the way down, torn into strands, with moving foam and light spray where they land. The snowy ridge's fall stays frozen, now as fluted ice with icicles. The sea that runs over the pirate cove's outer edge thins away into the clouds |
| 24 Dec | Flights back down the board never stare at the empty sky past its edge: the camera looks down at the lands, turns north again sooner, and on flights that run out over the south edge it keeps facing the lands and backs away. This narrows the 23 Dec rule that a flight always faces its way. Where the camera looks is tuned under Flight camera on the camera rig |
| 24 Dec | Villagers do more of what the game design lists (issue #54). At dusk each land's lamplighter walks from lamp to lamp lighting the ones a hand can reach (Wick on the village green, Lumi in the blossom hills; Default, to confirm: Pip in the pine wood and Ondo in the rust wastes); lamps nobody can reach, or that nobody comes to, light themselves. At night many rest and goof about by the lit lamps. Bryony leaves a loaf at the foot of each new mark on the green, Pell lets a small reed boat drift past it along the nearest canal, and Ysolde shakes petals down over each new mark in the hills; loaves and petals stay until a new game. Friends who are each other's friend, and a child and their grown-up, often walk together (Default, to confirm: this stands in for couples and families). When both players are a land away from a line of lands, every land gets restless: more pacing and fretting, less rest and goofing. In the pirate cove villagers hop aboard rafts that have no mark and aren't being chosen, ride the swell and hop back, and hop off a raft about to be played |
| 24 Dec | Explore on phones flies like a drone controller: a left thumb stick to climb, sink and turn, a right one to fly, and a slider to look up and down (replaces the fly pad of 23 Dec). Game controllers use the same layout. The outer edge stays a soft stop with no message |
| 24 Dec | The Explore drone is smaller than the lands' people and flies like it: lower (0.35 m, was 0.5), between things instead of over everything near, and slower close to the ground |
| 24 Dec | The flight between lands belongs to the same small drone as Explore's, smaller than the people: it flies 0.8 m over the ground (was 2.4), between houses, trees and rocks instead of over them, and slower near the ground. Flights take a little longer for it (`flight_seconds` 3.4, was 3) |
| 24 Dec | The pine wood has no mountains: the five peaks past its north edge are gone and the pines at the back of the wood grow taller in their place, all lower than the Old Pine (replaces the peaks of 13 Dec and their raise of 16 Dec). The north rim's mountains start at the snowy ridge |
| 24 Dec | The blossom hills' nine beds lie on one gentle slope instead of sagging between raised corners. The stream runs almost level from a spring to the pond, its bridges are vermilion with a pale wooden deck, and swimming koi take the place of the still blocks that stood for them |
| 24 Dec | The lands' people are no longer kept to their own land's fields. They walk out to the edges of the island, visit the other lands and talk to whoever they meet there, cross the bridges on the cliff falls, the pirate cove and the blossom hills, jump between slabs in the jungle falls and work on the Old Engine in the rust wastes; every land has such places to work. They still belong to their own land, its edges included, and spend most of their time there (about two thirds to three quarters; Default, to confirm). Four rope ladders are added where no bridge or jump leads up (Default, to confirm) |

## Open questions

- Which store opens first for the first release. The web build is already live.
- Whether the game gets a domain of its own, such as xoria.game or xoria.gg, or stays at xoria.omniship.dev.
- Whether lands stay looks-only, or later change play.
- Kaggle's and Lightning AI's terms for a game that will be sold, and how Modal bills past its free $30: to check before relying on them.

## Handing it over

This is how the build started on 12 Dec 2026, kept as a record; steps 1 to 4 are done. Day to day, `AGENTS.md` has the way of working.

1. Open Claude Code on MJ's Mac and give it the setup prompt from the handoff bundle (every tab as markdown, a starter AGENTS.md and one prompt per session). The first session only organises and sets up the work, and writes no game code (MJ, 12 Dec 2026). It starts by installing the free tools every track needs, after MJ's yes: git, the GitHub CLI, Godot 4.7 with export templates, the test framework, the Godot and Blender MCP servers, Blender, Draw Things or mflux, ACE-Step 1.5 and trellis-mac.
2. It reads At a glance, this tab and the Production plan, reports anything that contradicts itself, and shows MJ the plan: four track labels and epics, one milestone per play mode, and every feature brief, stage and acceptance check as issues, marked with their priority and what they depend on.
3. Once MJ says yes to the plan and the repo, it creates the repo with the layout in the Technical design tab, the starter AGENTS.md, the design tabs under docs, and a CI check that runs the headless tests, then the labels, epics, milestones, issues and a project board ordered by priority. Then it stops.
4. Start the vertical slice, stage 2 in the Production plan, with play mode 1, local play on one device, on grey meshes: the Game and Graphics sessions first, then Computer players once the rules core merges, then Audio at alpha. One issue per pull request, and MJ merges each one.
5. Record any change in the decision log first, then update the tab it touches, then the issues.
