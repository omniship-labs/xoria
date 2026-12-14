# Audio brief

What Xoria sounds like, for the audio designer. Owner: the audio designer, an AI agent (Production plan tab). Everything here, except the ownership rule under Making it free, is **Default, to confirm**.

## Direction

Warm, playful and calm, a fable you hear more than a score you listen to. Sound tells the player what happened before they look: whose turn it is, that a mark landed, that a land was won. Every land has its own sound world, and the sound blends across borders the same way the land does.

## What each land needs

- An ambient loop of 60 to 90 seconds.
- A placing sound: the land's material rising and settling, in a cross and a ring version.
- A short sting when the land is won, and a softer one for a tie.
- A few villager reactions: a murmur, a cheer and a groan, with no words.

| Land | Ambient | Placing | Win |
| --- | --- | --- | --- |
| Pine wood | Wind in the pines, a creek, a woodpecker far off | Logs knocking together | Wooden chimes |
| Snowy ridge | Soft wind, snow sifting | Ice blocks clinking | A glass bell |
| Cliff falls | The waterfall, mist, swifts | Slate clacking | A rising string flourish |
| Rust wastes | Hot wind, creaking metal, engines far off | Scrap clanging | An engine revving under a cheer |
| Village green | Birds, chatter, slow water round the islands, the mill wheel | Hay and reed bundles thumping | The village bell |
| Pirate cove | Waves on the rafts, creaking rope, gulls | Barrels and planks knocking | A squeezebox jig and a cheer |
| Blossom hills | Bees, breeze in the blossom, a small stream, lantern chimes | Petals settling with a soft hush | A flute and soft chimes |
| Jungle falls | Falling water, dripping leaves, frogs and birds | Soft wood knocks | A bright wooden flute |
| Standing stones | Night insects, a low hum | Stone grinding | A choir swelling |

## Music

One main theme, played on the instruments of whichever land the camera is over, so the flight between lands changes the colour of the same tune. It stays quiet under play and rises on the title, on a land win and at the end of a game.

## Shared sounds

- **The giants:** a deep, soft breath of cloud as a giant reaches down, and a rumble of laughter on a win.
- **Mirrow:** a small rolling storm, distant thunder that grows a little each game it learns.
- **Flight:** a gentle rush of air that rises and falls with the camera, with the swish of grass, a splash on water and a muffled hush under it where the drone touches the world.
- **Screens:** soft taps and a confirm sound, the same in every land.
- **Turn change:** a short two-note cue in the next player's key, cool for the cross and warm for the ring.

## Mixing rules

- Play cues (your turn, placed, land won) always sit above the ambience and music.
- The land map that blends the art also blends the ambience: across a border, both loops play, weighted by where the camera is.
- Phones get a lighter mix with fewer layers and nothing below 80 Hz that small speakers lose.
- Haptics on phones match the placing and win sounds.

## Making it free, and keeping it ours

Every sound and note must be MJ's or no one's (MJ, 11 Dec 2026). Use only what you make with an open model whose terms leave the output with you, or what is CC0 or public domain. Checked 11 Dec 2026.

| Source | Use it for | Who owns the result |
| --- | --- | --- |
| ACE-Step 1.5 (MIT), on MJ's Mac | The main theme and its land versions, title and win music, plus placing sounds, stings, villager murmurs, the giants, Mirrow, flight air and short ambient beds | MJ. Its makers allow commercial use and claim nothing; they say it was trained on licensed, public domain and royalty-free music |
| Kenney sound packs (CC0) | Screen taps, confirm sounds, and one-shots ACE-Step can't make well | No one: public domain, no credit needed |
| Freesound, CC0 filter only | Field recordings for ambient loops: wind, water, birds, insects | No one: CC0 |
| Public domain music | Folk tunes and old melodies to rework into land themes | The tune is no one's, but a recording has its own copyright: use only recordings marked public domain or CC0 (check each one, Musopen's included), or play the tune with ACE-Step |

Not used, because someone else keeps ownership or adds conditions: Stable Audio (its free licence stops at US$1M a year; MJ, 12 Dec 2026), Freesound sounds under CC BY or NC, the Sonniss GDC bundle (licensed, not given), Pixabay Music (can trigger copyright claims on videos), Incompetech's free route (needs credit), BBC Sound Effects (commercial use needs a separate licence) and any "royalty-free" track whose maker keeps the copyright.

**Where it runs:** MJ's Mac first, in model mode (`tools/model-mode.sh`, other apps closed, 20 GB cap). ACE-Step 1.5 has a Mac version and needs under 4 GB with its language model off or on the CPU. Kaggle and Colab take batches of ambient loops and music takes, and Modal can train a small ACE-Step LoRA on the approved main theme so every land version stays one tune. Keep the prompt, seed and model of every kept sound in `art/audio/`, so its origin can be shown later.

## Delivery

- Ogg Vorbis at 48 kHz; loops cut on a zero crossing with loop points marked.
- Loudness around minus 16 LUFS for the full mix.
- Names follow land, thing and variant, such as `cove_place_ring_a`, into `assets/audio/<land>/`.
- Sources kept in `art/audio/`.
