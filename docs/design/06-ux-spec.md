# UX spec

Every screen, what it holds, how players move between them, and the states each must handle. The canvas shows the look; this tab is the list a builder checks off, and it owns the controls and the words on screen. Owner: MJ.

## Screens

| Screen | What it holds | Mockup board |
| --- | --- | --- |
| Title | The world from high above, the Xoria logo, Play, Explore, Achievements, Settings. A drone's view low over the south edge, reached by a glide at launch and from Explore (decision log, 19 Dec) | Title screen; Brand tab |
| New game | Who to play: the computer (with its level) or a friend; for a friend, Offline (take turns on this device) or Online (each on your own device). Who starts (Online too: You, Your friend or a coin toss, carried by the invite) and the rule toggles. Level cards show only the character's name. With Online picked, Start reads Find a friend and opens Play online | New game: the computer or a friend, offline or online; Phone: new game, a friend online |
| Play view | The land at a slant, a card for each player (name, mark and whose move it is), undo, moves, menu, All lands, overview map | Play view, phone in portrait |
| Flight | The drone flight; a tap skips it | Drone flight frames |
| Menu | Resume, Restart, Rules, Settings, Leave game; in an offline game with a friend, Go online | Menu; Phone: Menu, go online |
| How to play | The rules in five short illustrated steps, Back and Next. Opens from Rules in the menu and from Settings | None yet: built in the menus' glass style |
| Game over | The winning line of lands, the scoreboard against this opponent, Rematch, Menu (and Replay once it exists); after an offline game with a friend, Play again online | Game over, with a draw and a player leaving |
| First game | Starts by itself for a new player, before the name is asked. Wisp says hello and tells how the first land rose, over the title view with the logo; then three in a row on the village green alone, with no map or Undo; then the whole world and a real game against Wisp. Wisp's lines sit in a glass bubble at the bottom, with Next where they wait, and Skip while the story is told. An invite from a friend comes first instead | None yet: built in the menus' glass style |
| First open | After the first game: What should friends call you?, a playful default name (or the player's Game Center or Google Play Games name when signed in), shuffle, Play | Phone: first open, your name |
| Play online | One list of friends, each row saying in words how things stand with one button to go on: Your turn (Play), Their turn (Open, and Remind while the friend isn't there), Finished (Open), Ready to play (Play), or an invite still waiting (Show). Your turns come first. No dots and no searching line (Decision, 25 Dec). Under it, Invite a friend (the share sheet); Have a code? | Phone: play online |
| A friend wants to play | A banner with the friend's name, Later and Play, low on the title and Play online only, so it never covers a menu or a game | Phone: a friend wants to play |
| Have a code? | Their code and Join; your code and its QR code, which a friend can read out or scan to play in the browser. Kept above the phone's keyboard | Phone: one code screen |
| Invite sent | The 6-letter code to read out, Send again, Copy link, Wait here; the game starts by itself when the friend joins | Phone: invite sent, waiting |
| Achievements | Each achievement as a badge, earned or still to earn (an earned one shows its drawing, the same medal as Game Center; one still to earn shows its glyph in a dashed ring; a hidden one shows as Secret until earned), the tapped one described under them, and win rates against friends and each computer level. The ones from games and the ones from exploring take turns, with a switch over the badges. Wide screens show badges and win rates side by side; phones have three tabs, Games, Exploring and Win rates, so none scrolls | Achievements and win rates (desktop); Phone: achievements; Phone: win rates |
| Explore | Free flight, Back, Walk, the photo button | Explore; Explore photo mode |
| Settings | Your name, theme, camera flight, sound and music, vibration, reduced motion, text size and high contrast, How to play, rule toggles, Mirrow's games and Forget, the scoreboard and Reset, and About | Settings (Scoreboard card not drawn yet) |
| About | One glass panel with Close: the app icon, the name, the version and the copyright; a link to the nightly builds and who made it; Source and licence (open source, AGPL-3.0, GitHub); Legal (Privacy policy, Assets and licences: LICENSING.md); Our first explorers (the alpha testers, by the names in `game/ui/testers.gd`); the OmniShip Labs footer, a link to the studio. Opens from Settings (the About card's Show, or its row in the phone's list); Close and Escape go back to Settings. Every link opens in the browser. Modelled on the About window of the studio's other apps (decision, 20 Dec) | None: built in the menus' glass style |
| Replay | Step through a finished game | Later |

## How players move between screens

0. A new player: the First game at once, then First open for the name when they leave it, then Title.
1. Title, then Play, then New game, then the Play view.
2. Title, then Play, then New game with A friend and Online, then Find a friend, then Play next to a friend in Ready to play (who taps Play on their banner), then the Play view.
3. Title, then Play, then New game with A friend and Online, then Find a friend, then Invite a friend; the friend taps the link and Play on their banner, then the Play view.
4. Play view, then Game over, then Rematch (back to the Play view) or Menu (back to the Title).
5. The menu button opens Menu from the Play view at any time; closing it resumes.
6. Opening the app with a saved game shows Continue above Play on the Title.

**Explore mode:** the Explore button on the Title opens free flight with only a Back button, a Walk button and a camera button for photo mode on screen.

- **Desktop:** drag to move, scroll to zoom, right-drag to turn and tilt, double-click a spot to fly there; WASD or the arrow keys to fly, Space and Shift to rise and sink.
- **Phone:** two thumb sticks laid out like a drone controller's: the left climbs, sinks and turns, the right flies forward, back and sideways. A slider above the right stick looks up and down. Everywhere else on the screen, drag to move (a quick drag slides on and slows to a stop), pinch to zoom, twist to turn, double tap to fly there.
- **Controller:** the same as the thumb sticks: left stick to climb, sink and turn, right stick to fly, the triggers to look down and up.
- **Walk:** a Walk button beside Back glides the camera down behind one of the land's people, and the player goes about as them; the same button, now Fly, hands back to the drone. Computer: WASD or the arrow keys to walk, Shift to run, Space to jump, drag to look round, scroll for closer or further. Phone: a thumb stick at the left (all the way to run), a Jump button at the right, drag anywhere else to look round, pinch for closer or further. Controller: left stick, A to jump, right stick to look. In water they swim by themselves, and climb out by swimming at a bank or jumping. Pushing at anything steep (rock, a trunk, a ladder, a wall) takes hold of it: ahead climbs, back goes down, sideways goes along or round, and Jump springs further up, or off when not pushing ahead. They hold on for as long as you like, haul themselves over the top, and stand in the very top of a tree. Leaves between the camera and them turn see-through. Walk starts as somebody near where the drone looks, and the whole island is open, up to a soft stop at the rim. Photo mode keeps them in the picture.
- **Photo mode:** pauses the world, hides the buttons, and saves to the photo library or downloads on the web.
- **Edges:** near the ground the drone glides at its lowest height and rises softly over rocks, roofs and trees, and it never lands. At the top or at the outer edge it slows and stops softly, with no wall or message.
- **During a game:** dragging while the other side plays lets you drift around the current land; on your turn the camera eases back by itself.

**The whole board (moves):** the list button in the play view opens it above the button. It shows all 81 fields, each mark numbered by its move, the shown move lit and won lands marked large; under it, what that move did and where it sent the other player. A bar with a dot per move scrubs through the game (drag, tap or arrow keys) and a play button plays it back. It opens on the latest move and jumps to it after a new move or an undo. Tapping a land flies to it (and closes the panel on a phone).

## States every screen must handle

- **Loading:** the world fades in; buttons wait until it can play.
- **The computer thinking:** the computer player's card says Thinking; input stays open for camera moves only.
- **Reconnecting:** a quiet banner, Reconnecting, with a count; the board stays visible.
- **Friend away:** with a friend who shares a game code the board stays open and moves wait for them; Continue opens a saved game at once, and a friend's move shows a banner with Play anywhere else in the game (Decision, 25 Dec). Only a friend close by with no code: Your friend is away, your game is saved, with Play something else and Wait here; the game waits in Your games and picks up when they return.
- **Versions differ:** Update to play together, on the older device.
- **Your friend's turn:** in an online game the friend is not beside you for, one quiet line while the friend thinks; the player can leave and come back.
- **Achievement earned:** a short toast at the top with the badge and the achievement's name, about 4 seconds, one after another when several are earned at once. Achievements are earned when a game ends, so on Game over it sits just under the headline and never covers the board during a move. On a walk in Explore they are earned on the way, and it sits at the top, under the buttons on an upright phone (board: Phone: achievement earned toast). A player signed in to Game Center sees Apple's banner instead, never both.
- **No local network permission (iOS):** one line on what to allow, with a button that opens Settings.
- **Play anywhere:** on the first move and whenever a send lands on a closed land, every open land glows and the camera rises to show the whole world.

## Controls

| Action | Mouse | Touch | Keyboard |
| --- | --- | --- | --- |
| Pan | Drag | One-finger drag | Arrows or WASD |
| Zoom | Wheel | Pinch | Plus and minus |
| Preview a field | Hover | None | Arrows move a cursor between fields |
| Place | Click | Tap | Enter or Space |
| Cancel preview | Right click or Esc | None | Esc |
| Zoom to a land | Double-click | Double-tap | Number keys 1 to 9 |
| Whole board | Double-click empty space | Double-tap empty space | 0 |
| Recentre | Middle click | Two-finger tap | C |
| Skip flight | Click | Tap | Any key |

## Layout

- **Phone portrait** is the main layout: the land fills the width, the players' cards and the overview map sit above it, and controls sit in the bottom third within thumb reach.
- **Phone landscape and desktop:** the land fills the screen, the players' cards sit in the top corners with the overview map between them, and the controls along the bottom.
- **Small phones:** every menu fits a 390 by 700 point screen (iPhone SE, a 360 by 640 dp Android phone) without scrolling, using a compact layout of its own where the wide one would not fit:
  - New game keeps its choices side by side with short words (Computer, A friend; Coin toss), the computer's level cards shrink to fit their names, and the rules fold into one row (which rules are on, and Change) that opens a sheet with the switches. Back and Start stay pinned at the bottom, and the top Back arrow goes.
  - Settings is a short list of its sections, each with a line under its name; a section opens alone on its own page, titled with its name, and Back returns to the list.
  - Only larger text, a long scoreboard or a long list of friends may still make a screen scroll.
- **Phones held sideways** (the apps, and the website on a phone) use the wide layouts on a short base about 480 points tall, so text and buttons keep about their upright size instead of shrinking to the desktop's. Every menu fits without scrolling, down to an iPhone SE sideways (854 by 480 base):
  - New game keeps its full words, uses the phone's small level cards and rules row with sheet, and puts Back and Start on the rules row.
  - Settings is the phone's list of sections, two side by side; each section opens alone.
  - How to play shows the picture beside the words and buttons.
  - Paused tightens its spacing.
  - Desktop windows keep the regular wide layout.
- **Foldables, closed** (iPhone Duo, Pixel and Galaxy folds) use the phone layouts, sized for the part of the screen that the clock, the camera and the home bar leave free. A closed iPhone Duo keeps its clock in an 84 point column down the right, and every menu still fits without scrolling. Opening or closing the phone keeps the game where it was and lays the screen out again.
- **Foldables, half open** keep the hinge out of the way in play. Stood like a laptop, the land is on the upper half and everything else on the lower one: the controls, the running score against this opponent, the pause menu (two buttons across) and Game over. Held like a book, the land is centred on one page and the controls and menus are on the other; the world still fills both. The longer screens, such as Settings and New game, use the whole screen. On iPhone this needs iOS 27.1 or later; on Android it waits for a plugin that reads the hinge.
- **Tablets and opened foldables** (iPad, Android tablets, any screen at least 600 dp on its short side) use the wide layouts both ways round, never the stretched phone ones:
  - Held upright, the base is 744 to 960 points wide, so text and buttons stay near their designed size on every tablet. Sideways, the base narrows with the screen's shape in the same way.
  - Where the players' cards, the overview map and the buttons don't fit side by side, the map sits under the cards and the rare buttons above the row.
  - Settings shows its list of sections where two columns don't fit.
  - Game over gives the island at least half of a low screen: a smaller headline, and the two lesser buttons side by side.
- **Small windows** (split screen, a window dragged small) under 600 dp get the phone layouts: the upright one up to a little wider than square, the sideways one beyond that. On iPad the game's top row sits below the window's own buttons.
- Controls stay inside the safe areas around notches and rounded corners, and the land in play is framed between the controls, wherever those sit.
- A line of help sits between the in-game buttons where the screen is wide enough for both, and above them where it is not.
- Touch targets are at least 44 points (switches, sliders and segments included), and every field at the play zoom is bigger than that.

## Words on screen

A game with a friend is Offline (one device) or Online (each on their own device). How an online game reaches the friend, on the same network or over the internet, is for the team only: no screen, button or line says nearby, close by or far away (Decision, 18 Dec).

Short labels that say what a button does, like Rematch or Explore. Lands carry no names during play. The How to play screen shows the rules in five short illustrated steps, each picture a short loop that builds up the idea (still under Reduced motion). It opens from Rules in the menu and from Settings, and never by itself.

**Learning by playing.** New players are taught inside the game, in the words of Wisp, the easiest opponent (Game design, Teaching by playing). In a player's first three finished games, one line at the bottom each turn says where to play and why, such as "You played the top right field, so I have to play in the top right land." Against Wisp it is Wisp talking; in any other game it is a plain line with the players' names. It never covers a field that can be played or takes a tap meant for the board, and it steps aside for menus.

Menus and labels use the reading font and titles the display font, as set in the Art bible's Logo and type section. Xoria is always written with a capital X.

## Accessibility

- Cross and ring differ in shape as well as colour, so the game works for colour-blind players.
- Settings has an Accessibility section:
  - **Text size:** Normal, Large (15% bigger) or Largest (30% bigger). The whole interface grows with it. Nothing runs off a screen or is cut at any size: a segmented choice slims and then stacks, a row of buttons stacks, panels keep within the screen, and a menu may then scroll (`tests/test_no_clipping.gd` checks every screen on a small phone, a 360 wide phone and a sideways phone at all three sizes).
  - **High contrast:** solid panels and buttons, stronger edges, lines and switch tracks, small text close to the strong text colour, and a blue focus ring.
- Reduced motion (in Look) turns flights into fades, stills the pirate cove waves, calms the villagers and holds the How to play pictures still.
- Screen readers: every button, switch, slider and text field has a name (icon buttons use their tooltip's words, and short phone labels keep their full names), and switches say whether they are on. During play a quiet line reads out each move by position and whose move it is next, or how the game ended. Godot 4.8 reaches screen readers on Windows, macOS and Linux; phones follow when Godot adds mobile support.
- Every action works from the keyboard on desktop; switches flip with Enter or Space.
- Vibration can be turned off.

## In a headset

- **Start:** the headset finds a table, or asks the player to point at one, and the board rises out of it.
- **Menus** float on a small panel at the near edge of the table, within reach, and fold away during play.
- **Controls:** point and pinch to preview, pinch again to place, pinch in empty air to cancel. Grab the board with both hands to turn it or pull to scale it. Controllers use the pointer and trigger.
- **Next land:** a trail of light and a lifted, glowing land, never a moving view.
- **Comfort:** a seated mode lowers the board to lap height; full VR keeps a fixed horizon.
- **Text** is large and kept to a word or two, since it is harder to read in a headset.

## Boards still to draw on the canvas

The states above and Xoria on a table in a headset, so the builder has a picture for every screen.
