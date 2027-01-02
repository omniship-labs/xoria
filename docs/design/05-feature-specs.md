# Feature specs

One short brief per feature of the first release, in the shape studios use: what the player gets, the rules, states and edge cases, what it depends on, and how to check it is done. Each brief becomes one or more tracked issues once the repo exists. Screens with no brief of their own (Title, New game, Menu) are built from the UX spec. Owner: MJ, with the lead developer.

## 1. Rules core

- **Player gets:** ultimate tic-tac-toe that always plays by the rules in section 1 of the Game design tab.
- **Rules:** sending, winning and tying lands, being sent to a closed land, winning and drawing the game, and the rule toggles: three off by default, and early draw on.
- **Edge cases:** the very first move; a move that wins a land and sends to a closed land in the same turn; the last open field on the board; a game won while lands are still open.
- **Depends on:** nothing.
- **Done when:** every edge case has a test and the headless test run passes in CI.

## 2. Play view and choosing a field

- **Player gets:** the land to play in seen at a slant, glowing in their colour, with fields easy to tap on a phone.
- **Rules:** a hover (or the keyboard cursor) shows a see-through mark and lights the land it would send the other player to; a click, tap or Enter places it at once, with no confirm step. The view holds on the new mark for 2 seconds before the next turn. When the player may play anywhere, every open land glows.
- **States:** your turn, their turn, the computer thinking, play anywhere, input locked during animations.
- **Edge cases:** tapping a closed or full field does nothing and gives a soft shake; hovering a different field moves the preview there.
- **Depends on:** 1.
- **Done when:** a tester finds the land and the open fields in under a second on a phone, and one click or tap places a mark.

## 3. Drone flight between turns

- **Player gets:** a bird's flight to the next land, low over the ground, about 3 to 5 seconds between neighbours and up to 6 corner to corner, that shows where the game is going and what the lands look like from the ground.
- **Rules:** it swoops down while it turns to face the next land and lifts its gaze to the horizon, flies between things like a drone smaller than the people: 0.8 m over the ground, slower there than on its way down and up, along the low places between houses, trees and rocks and under branches and decks with room to spare, rising only over what is not worth going round and sinking back after it, and over any villager or animal in its way or walking into it, then climbs over the next land and turns back into the play view, north up. It faces the way it flies. Back down the board it looks far enough down that the lands, not the empty sky past the edge, fill the picture, and where a flight runs out over the south edge it turns less or keeps facing the lands and backs away. The first flight of a game that crosses the pirate cove's bay dips under the water for about two seconds and takes 3 seconds longer. All of this can be tuned under Flight camera on the camera rig in the Inspector, also while the game runs. It glides to rest on the play view with no snap. A tap or click eases it into its stop in about 0.3 seconds. A setting turns flights off and cuts straight there. The level route is straight for now; a land may later give its own route.
- **Camera touch:** the drone touches the world on the way, as section 3 of the Game design tab describes; the Technical design tab's Camera section has the build.
- **Edge cases:** the first move of the game, or a send to any land (the camera rises to show the whole world and the player picks a land); the next land is the same land; reduced motion is on (a fade instead of a flight, no dips).
- **Depends on:** 2.
- **Done when:** a skipped flight lands on the same view as a finished one, the last frames of a flight slow smoothly into the play view, and turning flights off never leaves the camera between lands.

## 4. Placing a mark

- **Player gets:** a mark built from the land's own material, rising out of the ground in about a second, with villagers cheering.
- **Rules:** marks keep their land's natural colour, and shape alone tells cross from ring; a soft glow on the ground round every mark, the same for both players, helps it read at a glance.
- **Depends on:** 2. Play mode 1 uses grey marks; each land's own marks come with its issue in the Land art epic.
- **Done when:** the grey cross and ring read from the play view in play mode 1, and then, per land through the Land art epic, every land has its cross and ring and both read from the play view on a phone.

## 5. Winning or tying a land

- **Player gets:** the winning line lights up, the small marks sink and one great mark rises over the land; a tied land fades to grey.
- **Rules:** about two and a half seconds, then the flight. In the pirate cove a win also calms the sea.
- **Edge cases:** the move that wins a land also wins the game (the game win plays instead).
- **Depends on:** 1 and 4.
- **Done when:** the grey win and tie play in play mode 1, and then, per land through the Land art epic, every land has its win and tie; none blocks input for longer than its animation.

## 6. Game over

- **Player gets:** the winning three lands joined by light, and Rematch and Menu. A Replay button appears only once replay exists (feature 11).
- **Layout:** the headline and its line always fit the screen's width: smaller first, then the name on a line of its own. The world is framed in the space really left between them and the panel, and an upright phone shows the whole island where there is room.
- **Edge cases:** a draw; the other player goes away during nearby play (the game is saved, not ended).
- **Depends on:** 5.
- **Done when:** each ending reaches this screen and Rematch starts a clean game with the other player first.

## 7. Local two players

- **Player gets:** two people on one device, taking turns.
- **Rules:** the screen shows whose turn it is; undo takes back one move.
- **Depends on:** 1 to 6.
- **Done when:** a full game plays from title to rematch on the web and desktop. The same check on a phone comes at alpha, with the phone builds.

## 8. Computer opponents

- **Player gets:** Wisp (Beginner), Mist (Casual), Nimbus (Strong) and Thunderhead (Expert, shown as Impossible), from learning the rules to hard to beat.
- **Rules:** methods and feel as in section 6 of the Game design tab. The computer player's card says Thinking while it thinks.
- **Edge cases:** the player undoes during the computer's turn (undo takes back both moves); the app goes to the background mid-think (thinking resumes on return).
- **Depends on:** 1.
- **Done when:** each level beats the one below most of the time in seeded matches, and Expert answers within its time budget on a mid-range phone.

## 9. Mirrow, the computer that learns from you

- **Player gets:** an opponent that learns their habits and plays them back, a little better each time.
- **Rules:** learns from every finished game on the device and keeps games close. It always uses Expert's search; a new profile thinks for a shorter time, so it plays about as well as Strong, and its time budget grows as it learns, blending in what it learned over the first 10 games (**Default, to confirm**).
- **States:** new (nothing learned yet), learning, settled; Settings shows how many games it has learned from and has Forget.
- **Edge cases:** games against Mirrow itself count; a game left unfinished doesn't; forgetting mid-game takes effect from the next game.
- **Depends on:** 8.
- **Done when:** Mirrow picks up a scripted habit within 5 games in a test, and its saved games never leave the device.

## 10. Nearby play

- **Player gets:** two devices near each other play with no account and no internet, in two taps: tap a friend's name, the friend taps Play.
- **Rules:** no Host or Join choice and no technical words on screen. Each player has a name chosen on first open. Friends close by are listed by name; tapping one sends an invite the friend accepts or puts off. The inviting device checks every move. Several nearby games can be in progress; a game with a friend who goes away is saved and resumes when they return. A player can ping a friend close by to pick up a shared game or start a new one. A code and QR code sit behind "Have a code?".
- **States:** looking, a friend wants to play, connected, reconnecting, friend away, versions differ.
- **Edge cases:** a short drop reconnects on its own; a friend away for hours (the game waits, the player plays other games); a friend without the app scans the QR code and plays in a browser; iOS asks for local network access; two friends invite each other at the same time (one invite wins).
- **Depends on:** 1 to 7.
- **Done when:** two phones, and a phone and a browser, find each other and finish a game with no internet; a game interrupted by a friend leaving resumes later from the same move.

## 10a. Online play

- **Player gets:** a game with a friend anywhere, in two taps: pick A friend and Online, then Invite a friend and send the link; the friend taps it and plays, with or without the app.
- **Rules:** same as nearby play: names only, no technical words, the inviting device checks every move, no undo. The link and a 6-letter code are the only ways in. A game waits while a friend is away and picks up from the same move.
- **Taking a game with you:** a nearby game carries on online when a friend leaves Wi-Fi range, with no taps. A game on one device can go online mid-game with Go online in the Menu. Game over offers Play again online. An online game stays online: there is no way back to one device.
- **One mode (Decision, 18 Dec):** nearby play and online play are one mode for players, Online, on one screen, Play online. The game reaches a friend on the same network first and over the internet otherwise, and the screens never say which. One code screen, Have a code?, takes either kind of code.
- **States:** waiting for the friend to open the link, your friend's turn, friend away, reconnecting, versions differ, the relay busy (Try again in a little while; saved games stay safe).
- **Edge cases:** the link opened twice (only the first device joins), a code mistyped, both friends without internet, the friend opening the link in a browser on the same phone that has the app.
- **Depends on:** 10.
- **Done when:** an iPhone, an Android phone and a browser in different places each finish a game with each other; a nearby game whose friend walks away finishes online; a game left for a day resumes from the same move.

## 11. Undo, history and replay

- **Player gets:** undo in local and computer games, a move list, and a replay of a finished game.
- **Rules:** no undo in nearby play. Undo comes with play mode 1; replay is low priority in play mode 2 and first on the cut list, and Game over shows no Replay button until it exists.
- **Depends on:** 1.
- **Done when:** undo after a land win restores the land exactly, marks and all.

## 12. Save and resume

- **Player gets:** a game picks up where it was left, even after the app is closed.
- **Depends on:** 1 and the game record.
- **Done when:** closing the app at any moment and reopening it shows the same position.

## 13. Settings and themes

- **Player gets:** theme (System, Light, Dark, or Sky, which follows the real sun and moon), camera flight, sound and music, vibration, reduced motion and the rule toggles.
- **Done when:** every setting survives a restart and every screen follows the theme.

## 13a. Scoreboard

- **Player gets:** a running tally of wins, losses and draws, one per opponent: each computer level and Mirrow, the two people sharing this device (Player 1 against Player 2), and each friend nearby. Against the computer or a friend it also keeps the current and best run of wins.
- **Rules:** a game counts once, when it reaches Game over, including a friend nearby giving up; leaving partway doesn't count. The tally is kept on this device only and never sent anywhere. Reset in Settings clears all of it after a second tap.
- **Shown:** on the Game over panel, the tally against this opponent; in Settings, a Scoreboard card with every opponent and Reset.
- **Depends on:** 6 and the game record.
- **Done when:** the tally survives a restart, every play mode adds to the right opponent, and Reset leaves nothing on the device.

## 13b. Achievements and stats

- **Player gets:** achievements and win rates on every platform, an unlock toast and an Achievements screen; on Apple devices the same in Game Center, with leaderboards; on Android, in the version from Google Play, the same in Google Play Games, with the leaderboards behind a button on the Achievements screen.
- **The list:** First win (win a game); Far and away (win a game against a friend online, on the same network or not); All nine lands (win each land at least once, across games); Wisp away, Through the mist, Head in the clouds and Stormbreaker (beat Wisp, Mist, Nimbus and Thunderhead); Beat Mirrow; Not a single land (win without losing a land); The whole world (win all nine lands in one game); Empty-handed (finish a game without winning a land); Ten friends (play 10 different friends); Nobody's land (a tie); Weathering the storm (a tie with Thunderhead); and Humble pie (lose to Wisp, the Beginner), hidden and shown only once earned. Seven more come from walking about in Explore: First steps (go for a walk); Wanderer (walk in all nine lands); Top of the world (stand on the highest snowy peak); Treetop view (climb to the top of the Old Pine); Up a tree in every wood (climb to the top of all seven kinds of tree: pine, snowy pine, almond, cherry, maple, kapok and jungle tree); In at the deep end (swim in the seven lands with water: all but the pine wood and the rust wastes); and Round the rim (walk all the way round the island's edge, over as many walks as it takes, counted in eighths). Each is earned once and never reset. `core/achievements.gd` holds the list the game uses.
- **Stats:** win rate against friends and against each computer level, built on the scoreboard (13a).
- **Leaderboards:** online wins; online win rate; win rate against each computer level and Mirrow; fewest moves to beat Expert. A win-rate board lists a player only after 10 games against that opponent. Each board also has a weekly version.
- **Rules:** unlocks are kept on the device first and sent to the store when signed in, so nothing is lost offline. Undo or leaving a game partway earns nothing. What is done on walks adds up from one walk to the next.
- **Depends on:** 13a.
- **Done when:** every achievement unlocks from a test game, survives a restart, and shows in Game Center on an iPhone.

## 14. Villagers

- **Player gets:** small villagers who live in each land, gather round new marks and react to wins, with the work, goofing and quirks in section 5 of the Game design tab and each land's sheet.
- **Rules:** they roam the whole island and its edges but are drawn to their own land; they never stand on a field the player is choosing, never set out over a bridge or jump that lands on one, and they never hide a mark from the play view.
- **Done when:** a tester can always see every field and mark with villagers present.

## 15. Pirate cove rafts

- **Player gets:** a cove whose raft fields rise and tilt on the waves, and a sea that calms when a player wins it.
- **Rules:** the camera rides the shared swell, the hovered field steadies, and taps are matched to where each raft is now (see Rafts that sway in section 4 of the Game design tab).
- **Edge cases:** reduced motion stills the waves; a tap at the moment a raft moves still picks the field under the finger.
- **Depends on:** 2 and 4.
- **Done when:** a test taps every field at many moments of the swell and always picks the right one, and testers on phones never mis-tap there more than in other lands.

## 16. Explore mode and photo mode

- **Player gets:** free drone flight over all nine lands from the title, with no game, and a photo mode to frame and save a shot.
- **Rules:** flies from just above the ground to high over the whole map; never lands; Walk (a prototype on one land) goes about on foot and swims, as one of the land's people; the camera touches the world as on flights. Controls as in the UX spec.
- **Gaps:** the drone glides through any gap it fits: under a bridge, between trees and below their branches, under a deck. Low and roughly on course is enough, and it lines itself up; higher up it goes over.
- **Edge cases:** flying into a roof, rock, tree, villager or animal (the drone rises softly over it, and bees, birds and butterflies part round it); the map edge or the ceiling (it slows and stops softly); drifting during the other side's turn in a game (clamped to the current land, eases back on your turn).
- **Depends on:** 3 and every land's ground-level art.
- **Done when:** a tester flies every land low and high without clipping, the frame rate holds the budget, and a photo saves on every platform.

## 17. Meta Quest mixed reality (after the first release)

- **Player gets:** Xoria as a living diorama on their own table, played with their hands, or from a cloud above it in full VR.
- **Rules:** the controls and comfort rules in the UX spec's In a headset section; the view never moves by itself.
- **States:** placing the board, playing, board lost (the anchor can't be found), hands not seen, passthrough off.
- **Edge cases:** no table in the room setup (place it in front of the player at table height); the player walks away mid-game (the board stays and the game waits); a guest on a phone joins through nearby play.
- **Depends on:** 1 to 10.
- **Done when:** a full game plays on a Quest 3 with hands only, the frame rate never drops below 72, the board comes back in the same place after the headset sleeps, and testers report no discomfort after three games.

## 18. Apple Vision Pro (after Quest)

- **Player gets:** the same tabletop game on Vision Pro, with hand tracking.
- **Depends on:** 17 and Godot 4.8.
- **Done when:** a full game plays with hands only and the board stays in place.

## 19. Phone AR (after Vision Pro)

- **Player gets:** the same tabletop board through a phone's camera.
- **Depends on:** 17, and an ARCore plugin on Android and an ARKit plugin on iOS that work with the Godot version the game uses then.
- **Done when:** the board stays put on a real table while the phone moves round it, and every field can be tapped.
