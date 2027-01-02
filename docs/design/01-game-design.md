# Xoria: Ultimate Tic Tac Toe, game design

Xoria: Ultimate Tic Tac Toe is a game for omniship-labs in the nine-boards-in-one genre of tic-tac-toe, built in Godot 4.8. Each small board is a land in one living 3D world, and a drone camera carries the player between them. This tab owns the rules, the modes, the camera and the world as the player meets it. Anything marked **Default, to confirm** is a proposal still waiting for a yes.

## At a glance

- **Pitch:** ultimate tic-tac-toe played across nine lands of a living 3D world, painted in one style with a flavour for each land.
- **Pillars:** the rules stay pure and easy to read; one painted world where every land has its own flavour; the world reacts to every move; it plays anywhere, offline.
- **Audience, Default, to confirm:** board and puzzle game players from about age 10, families, and anyone who knows tic-tac-toe and wants more depth.
- **First release:** the web, iOS, Android and desktop, with local two players, five computer opponents (one of them Mirrow, which learns from your games), play with a friend on their own device, close by or far away, and Explore mode.
- **Playable now:** all of the above, in early access. The README has where to play it and the state of each milestone.
- **After the first release:** Meta Quest, then Apple Vision Pro, then phone AR, with no rework or change of engine.
- **Where everything lives:** the look, logo and art pipeline in Art bible; each land in detail in Land sheets; the world's backstory and names in Story bible; how it is built in Technical design; one brief per feature in Feature specs; every screen in UX spec; the sound in Audio brief; team, stages and cuts in Production plan; checks, decisions and open questions in Handoff.

## 1. Rules

**Board.** One big 3x3 board. Each of its nine cells holds a small 3x3 board, so 81 cells in all.

**Turns.** X moves first. The first move can go in any cell of any small board.

**Sending.** The cell you play inside a small board picks the small board your opponent must play in next. Play the top-right cell of any small board, and your opponent must play in the top-right small board.

**Winning a small board.** Three of your marks in a row inside a small board wins it. That small board is then closed and shows your mark big.

**Tied small board.** A small board that fills up with no line is closed and counts for nobody.

**Sent to a closed board.** If you are sent to a small board that is won or full, you may play in any open cell of any open small board. This is the edge case most players argue about, so the game shows it clearly: every open land lights up.

**Winning the game.** Three won small boards in a row on the big board wins.

**Draw.** If every small board is closed and nobody has three in a row, the game is a draw. With early draw on (the default), the game ends as soon as neither player can still make three lands in a row, instead of being played out.

**Rule toggles, off by default:**

- Most boards wins: on a draw, the player with more won small boards wins.
- Open won boards: a won small board stays playable until it is full.
- Swap rule: after X's first move, O may choose to switch sides, since moving first is a known advantage.

**Early draw, on by default:** a land is still live for a player while they own it, or while nobody has won it and some line in it has no opponent mark. Once neither player has three live lands in a row, the game is a draw and ends there. With most boards wins on, it ends only once the land count can no longer change who is ahead (or that it is level), and whoever is ahead wins. The result is always the one playing on would have given. It can be turned off with the other rules, in New game and Settings.

## 2. Game modes

1. **Local two players** on one device, taking turns (Offline in New game). First release.
2. **Versus computer** with five opponents: Wisp, Mist, Nimbus, Thunderhead and Mirrow (section 6). First release.
3. **Nearby play:** two devices near each other play with no account and no internet, between phones, tablets, computers and a plain browser. There is no hosting or joining to choose: on Play online (A friend, then Online, in New game), friends close by appear by the name they picked, you tap one, they accept, and the game starts. The game picks the link itself and never shows it. Several nearby games can be in progress; if a friend goes away the game is saved and picks up when they return, and you can ping a friend close by to carry on or start a new game. A code and QR code sit behind "Have a code?" for a friend without the app or when finding each other fails. Moves sync turn by turn. First release, with the phone apps.
4. **Explore mode:** no game and no timer. From the title you fly the drone freely over all nine lands, from just above the ground to high over the whole map, skimming grass, diving into the cove or climbing until all nine lands and the horizon fit in one view. The drone never lands. A Walk option (24 Dec) lets you go about all nine lands as one of the little people instead, to walk, run, jump, swim, and climb ladders, mountains and trees. A photo mode pauses the world to frame and save a shot. During a game, while the other side takes its turn, you can drift around the current land, and the camera eases back on your turn. First release.
5. **Puzzles, later:** set positions where you must win in N moves, checked by the Expert computer.
6. **Replay and analysis, later:** step through a finished game, with Expert showing which moves were mistakes. Plain replay may come earlier, as a low-priority part of play mode 2 (Feature specs, feature 11).
7. **Online play:** friends in different places play each other, between phones, tablets, computers and a plain browser. You pick A friend and Online, tap Invite a friend and send the link the game gives you, or read out its 6-letter code; the friend taps the link and plays, in the app or in the browser without it. Like nearby play there is no hosting or joining to choose, and no technical words. A game waits while a friend is away, so a game can also be played a turn a day. A nearby game moves online on its own when a friend walks away, and a game on one device can Go online mid-game or between games. For players, nearby play and online play are one mode, Online: the game picks how to reach the friend and never says (Decision, 18 Dec). Milestone M6, after nearby play.

**Achievements and stats.** Every device keeps its own achievements and win rates, shown on an Achievements screen and announced with a short toast. On Apple devices they also show in Game Center, and on Android in Google Play Games, both with leaderboards for online play and for each computer opponent.

**Headsets, after the first release.** In a headset you tower over the world. Xoria sits on your real table as a living diorama you play with your hands, or you look down on it from a cloud in full VR. The view never flies: a trail of light shows the next land instead. The UX spec has the player's side and the Technical design tab the build.

## 3. Camera and interaction

**The play view.** While you play, the camera looks down on the land you must play in at a slant, 60 degrees off straight down, so the land fills the screen and looks like a place while every field stays easy to read and tap. The whole-world view looks down at 30 degrees off straight down, so all nine lands stay in view.

**The drone flight.** Between turns the camera flies like a bird: it swoops down from above the land just played while it turns to face the next land and lifts its gaze to the horizon, finds its way between the houses, trees and rocks like a drone smaller than the people, 0.8 m over the ground (rising only over what it cannot get round), then climbs over the next land and turns back into the play view, north up. It faces the way it flies, and back down the board it looks down at the lands instead of the empty sky past the edge; where a flight runs out over the south edge it keeps facing the lands and backs away. It comes down just as low on a phone held upright, whose play views stand near 30 m.

- About 3 to 5 seconds between neighbouring lands and up to about 6 seconds corner to corner: turning round to fly south takes the longest, and a phone held upright has further to come down. The flight is one smooth curve that slows to rest exactly on the play view, with nothing snapping on arrival. A tap or click during the flight eases it into its stop in about 0.3 seconds. A setting turns flights off and cuts straight to the next land.
- Today the drone flies a straight line between the lands. Once the land models exist, a land can give its own route in and out, along its lanes, rivers or over its bridges (the Import format in the repo's docs has the format).
- When the next player may play anywhere, including the first move of a game, the camera rises to show the whole world instead of flying to one land.
- The game itself never moves the camera: it says the turn changed, and the camera rig flies.

**The camera touches the world on its flights.** As the drone flies low between lands, and in Explore mode, grass and crops bend away and spring back, reeds, lanterns and sails sway, and birds and leaves scatter. Over water it leaves a wake and throws spray. Where a flight crosses deep water it can dip under for a moment: the sound goes muffled, light falls in shafts, bubbles rush past, and it breaks the surface with a splash. Only the first flight of a game that crosses the pirate cove's bay dips (decision, 2 Jan), so later turns stay quick. Reduced motion keeps the bending and the wake and drops the dips. In a headset your hands do the touching instead. Each land sheet lists what the camera touches there.

**Moving the camera yourself.** Players can pan, zoom, jump to a land or see the whole board at any time, within limits that keep the board on screen. A small overview map in a corner shows the big board and where the camera is. The UX spec has the controls for mouse, touch, keyboard and controller.

**Showing the rules on screen.**

- The land you must play in glows in your colour, and the others dim. When you may play anywhere, every open land glows.
- A hover shows a see-through mark and lights the land that move would send your opponent to; a click or tap places the mark straight away, with no confirm step. The view then stays on the new mark for 2 seconds before flying on.
- A won land shows one great mark; a tied land fades to grey.

**Around the board.** Whose turn it is, undo (local and computer games only), move history, restart and settings.

**Teaching by playing.** A new player's first game starts by itself and teaches the rules in three steps: three in a row on one land, which most people know already; then all nine lands and three lands in a row; then, as it happens, how the field you play sends the other player. Wisp explains in short spoken lines, never more than one at a time, and one line of help each turn stays for the first three games. The glow and the preview of where a move sends carry on teaching after that, and How to play, in the menu and Settings, keeps the rules in five illustrated steps. In the one-land lesson Wisp leaves the player's row open and doesn't finish its own, so the first win comes easily, and nothing about the lesson is counted.

## 4. The world

The nine lands touch and make one 9 by 9 grid of fields, with no platforms and no gaps. The grid's lines are paths, lanes and low walls laid into the land, so zoomed out it reads like a map of nine lands and zoomed in you look down on one land's fields. The rules are the same in every land; a land changes how play looks and sounds, never how it plays (**Default, to confirm** for the first release).

| Board | Land | What you see there |
| --- | --- | --- |
| Top left | Pine wood | Tall pines round mossy clearings, mist and gold light shafts, the painters' camp under the Old Pine |
| Top centre | Snowy ridge | A raised snowfield at dawn, the ice masons' glowing Ice Hall and the lake they cut blocks from |
| Top right | Cliff falls | A plateau under a tall slate cliff, a waterfall into a turquoise pool, mist and rope bridges |
| Middle left | Rust wastes | Red dunes, painted decks of a half-buried machine, the Old Engine, sandstone buttes, tinkerers and buggies |
| Centre | Village green | Cottages on grassy islands in a slow braided river, plank bridges, a windmill, the warmest light in the world |
| Middle right | Pirate cove | A sheltered bay whose fields are rafts swaying on the waves, a beached ship and a lookout post |
| Bottom left | Blossom hills | Terraced orchards of pink cherry and white almond, drifting petals, beehives and paper lanterns |
| Bottom centre | Jungle falls | An Amazon jungle: mossy slabs lifted by roots over a jade river, tall kapoks, and one tall, thin waterfall dropping from a flat-topped mountain |
| Bottom right | Standing stones | A ring of stones with glowing runes on a heath at dusk, fireflies |

**One continuous world.** The lands blend at every seam: ground colour, grass, trees, height and even the colour of the paths change gradually, so the ridge rises out of the pine wood and the green slopes down to the sand of the cove. Past the board, hills and forest roll on for several times its width to snowy mountains on the horizon, so the world feels far bigger than the game.

**Borders vary.** Tall peaks stand only on the north rim from the snowy ridge eastward, and between the snowy ridge and cliff falls, apart from the one mountain inside jungle falls. Elsewhere a seam is a river with bridges, an old wall with a gate, hedgerows, a forest belt, a cliff edge or low foothills. The Art bible has how the blend is built.

**Fields grow out of the land.** Each field is a clearing kept open and evenly lit in the middle, where marks land. Its edge is a lane, path, plank walk or leaf litter that suits its land, never a line drawn on top.

**The players.** Nobody stands for the players in the world: earlier drafts had two cloud giants, which were dropped (decision, 17 Dec). Two cards at the top of the screen show who is playing, whose move it is and when the computer is thinking, with cool blue for the cross, warm amber for the ring and violet for a computer player's name.

**Marks are made of the land.** Every land builds its crosses and rings from its own material (the Art bible lists them). The shape never changes and the material keeps its natural colour: the cross and ring shapes alone tell them apart. A subtle glow on the ground round every mark, in the light of its land and the same for both players, helps it stand out.

**Placing a mark.** About one second. The material rises out of the ground into the shape, throwing up dust, and settles with a soft ring of light while villagers rush in to cheer. A rumble as it rises, a chime as it settles, and a light buzz on phones for your own mark. The next turn can start as it settles.

**Winning a land.** About two and a half seconds, then the flight. The winning line lights up, joined by a streak of light. Its small marks sink, and one great mark of the same material rises across the whole land in a column of light while villagers celebrate. A tied land keeps its marks and fades to grey.

**Rafts that sway.** In the pirate cove the fields are rafts riding the waves. They rise and fall together on a slow swell and each tilts a little on its own (**Default, to confirm:** up to about 30 cm of rise and 3 degrees of tilt, one swell every 4 to 6 seconds). Play stays easy: in the play view the camera rides the shared swell so only the small tilts show, the field you hover steadies, marks ride their raft, and taps match where each raft is right now. When a player wins the cove the sea calms; reduced motion stills it.

## 5. Villagers

**Today** every land's own people live in it, each with a mind of their own (`game/villagers/villager_mind.gd`): needs for work, rest, company and curiosity, a mood, a friend, a player they lean towards, two quirks (`villager_lives.gd` lists everyone's) and a memory of the last five games in their land. Let down three games running, they change sides; a true fan never does. They step off a field that is about to be played, gather round new marks, and wave at a drone that flies close. Memories stay on the device. At dusk the lamplighter walks from lamp to lamp lighting them and the others gather by the lit lamps; the baker leaves a loaf at the foot of each new mark, an orchard keeper shakes petals over it and a ferry-keeper lets a reed boat drift past it (`villager_props.gd`); friends and families walk together; a close game makes every land restless; and in the pirate cove they hop aboard the rafts that are free. Still to come from this section: the rest of the quirks listed below (the piper, the twins, the sledder, the dog that barks at marks), a daily routine with a meal at noon, and the celebration at dusk after a land is won.

Every land has its own people (the Story bible says who), and every villager is a person, not part of a crowd. Each has a look, a home land, a job, a favourite spot and a day: work in the morning, a meal at noon, gathering by the lamps at dusk. Nothing on screen names them or puts words in their mouths, so you learn who they are by watching. A saved game keeps the same villagers.

**Work, goofing off and animals.** In every land some villagers are always at work and some are always goofing off, and animals live alongside them. The goofing grows as the land fills with marks (**Default, to confirm**). Each land sheet lists its work, goofing, animals and four named villagers.

**Animals today.** Every land has its own animals, 62 in all, each where it would really live: swimmers only in open water, herons, crabs and frogs beside it, walkers on dry ground (`game/animals/`). Each kind moves in its own way: hares bound, deer walk and trot, herons stalk, seals flop, turtles row, octopuses jet and dolphins arc and leap. They get hungry and tired, sleep at night (owls wake then), greet each other nose to nose, play chase, and come up to a villager for a pat. When a mark lands near them the shy run off, the curious come to look and the calm look up. They follow the villagers' rules: never on a field being chosen or marked, never in front of a mark. Phones show the first four of each land.

**Out and about.** Nobody is bound to their own fields (decision, 24 Dec). People walk out past the fields to the island's edges, call on other lands, stop to talk to whoever they run into there, watch a mark being cheered next door, and go home when they miss it: home is their own land with its edges, and they spend about two thirds to three quarters of their time there (**Default, to confirm**). They get about the way each land asks for: over the rope bridges on the cliff falls and the red bridges in the blossom hills, by jumps between the jungle's slabs, over the walkways from raft to raft in the pirate cove, and up four rope ladders. Each land has places to work besides everyone's own post (`SITES` in `villager_lives.gd`), such as the Old Engine in the rust wastes, the ice on the snowy ridge's lake, the pier and the Festival Tree. A mark closes its field, and any bridge or jump that lands on it, until the next game.

**With the game.** Villagers walk the lanes and tend the fields, crowd the edge of the field a player is about to choose, and gather round a new mark to touch it, sit, dance and cheer. They never stand on a field being chosen and never hide a mark from the play view, and they never hold up play.

**Quirks.** Each villager gets two from a shared list:

- The baker leaves a loaf at the foot of every new mark in their land.
- The old fisher turns their back and grumbles whenever the cove is won, by either player.
- A child copies the lead villager, pointing when they point and folding their arms when they wait.
- The shy one only comes to a mark once the crowd has gone.
- The show-off climbs onto every new mark and waves at the sky.
- The napper falls asleep leaning on a warm mark.
- A dog follows one villager everywhere and barks at every new mark.
- A ferry-keeper lets a small reed boat drift past each mark on the village green.
- An orchard keeper shakes a branch so petals fall on each new mark in the blossom hills.
- The worrier runs to the edge of the field being chosen and holds their head.
- The fan always cheers for one player and sulks when the other wins.
- The piper plays a tune whenever a land is won.
- The collector carries off a pebble or a leaf after each mark rises.
- The stargazer only comes out at dusk.
- The twins do everything a beat apart.
- The elder claps slowly, once, for every land won.
- The sledder rides down the ridge after every move there.
- The lamplighter lights the lamps as the light turns gold.

**Moods, bonds and memory.** A villager's mood drifts with the game: pleased when their land goes to the player they favour, gloomy when it goes the other way, restless when the game is close. Some are friends, couples or families who walk together, and two who favour different players argue by the well. They remember the last few things that happened near them, visit the mark on their own field, and after a land is won hold a small celebration at dusk.

**How it's built.** Simple behaviour rules, not an AI model: a daily routine, a few needs (rest, company, curiosity) and quirks that each react to one game event, such as a mark placed, a land won, a field about to be chosen or the drone flying past. About 6 to 12 villagers per land are on screen at once, sharing one rig and its animations.

## 6. Computer opponents

The game is too big to solve by brute force, so the levels mix three methods. Every level runs on the device, offline. Each level is shown as a cloud character, by its name alone, easiest to hardest: Wisp (Beginner), Mist (Casual), Nimbus (Strong), Thunderhead (Impossible), and Mirrow. The level's word is for screen readers and the team; the New game cards don't show it (decision, 20 Dec).

| Level | Method | Feel |
| --- | --- | --- |
| Beginner | Random legal move, but takes a small board win when it sees one | Easy, for learning the rules |
| Casual | Minimax 1 or 2 moves deep with a simple score; about 3 moves in 10 are hasty (it takes a land it can win at once, otherwise any move) | Beatable by a new player. Often misses where it sends you, and sometimes plays without thinking |
| Strong | Minimax with alpha-beta pruning, about 5 to 6 moves deep | Solid club player |
| Expert | Monte Carlo tree search (MCTS) with a time budget per move | Hard to beat; also checks puzzles and analyses games |
| Mirrow | Expert's search, playing against your own habits | Learns how you play and plays you a little better each time |

**The score** for minimax counts small boards won, two-in-a-row threats on the big board and inside small boards, the value of the centre board and corners, and a penalty for sending the opponent to a board they can win or to a closed board, which frees them to play anywhere.

**MCTS** plays thousands of quick random games from the current position and picks the move that wins most often. It needs no hand-written score, which is why it is the strongest level.

**Mirrow, the Watcher.** In the story Mirrow is the Watcher, who has seen every game played over Xoria; its name comes from the way it mirrors you.

- **What it learns.** After every game you finish on the device, against the computer or a friend nearby, it saves the moves and updates a small profile: the openings you like, the lands you favour, the boards you tend to send it to and the traps you set.
- **How it plays.** It runs Expert's search but expects your usual replies instead of random ones, so it steers toward positions you handle badly and stops falling for your favourite trap.
- **Keeping it fun.** It keeps games close: if you win often it thinks longer, and if you lose often it thinks less. **Default, to confirm:** it starts at Strong's level and blends in what it has learned over your first 10 games.
- **Privacy.** Your games never leave the device. Settings shows how many games it has learned from and has a button to forget them.

**Later, a Master level (Default, to confirm):** a small neural network trained by the computer playing itself tells MCTS which moves look promising, as AlphaZero does. Mirrow can then also be tuned on your saved games. A general chat model is not used to play: it plays this game poorly, answers slowly and drains the battery.

## 7. Engine

Godot 4.8, scripted in GDScript. The Technical design tab has why, how the game is built, and the budgets.

## Mockups

The [Xoria mockups canvas](https://claude.ai/artifact/5GcUfP5LrLF35PnbGihACn) is the visual target for whoever builds the game. All its art was made for Xoria and takes nothing from another game.

- **Story tab:** a storyboard of one whole game, with the action, camera, sound and timing of each shot. Its turn shots show example lands; in a real game the lands follow the moves.
- **Gameplay tab:** the title screen, the play view of one land, the drone flight between turns, the marks made from each land's material, placing a mark and winning a land, a phone in portrait, Play online and its code and invite screens, New game, the Menu, Game over (with a draw and a player leaving), Settings, Explore and its photo mode, and a guide to the world.
- **Brand tab:** the Xoria logo in Almendra, in colour and in flat light and dark versions, with the app icon and the reading font.
- **Lands tab:** the shared style with its nine flavours, layout sketches of the nine lands from above and the sky, and one board per land with its concept sketch, story and four villagers.

The [Xoria 3D world](https://claude.ai/artifact/E6NC85BuidHp1dqUnZ8Bw4) is the first playable prototype of the world. It settled the layout; the canvas now sets the look.
