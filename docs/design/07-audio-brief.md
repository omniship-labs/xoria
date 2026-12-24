# Audio brief

What Xoria sounds like, for the audio designer. Owner: the audio designer, an AI agent (Production plan tab). The music, ambience, placing sounds, land and game stings, achievement sounds and the voices of villagers and animals are in the game (`game/audio/`, 23 Dec 2026); the shared sounds for screens, flight, turns and Mirrow are not made yet. Everything here, except the ownership rule under Making it free, is **Default, to confirm**.

## Direction

Warm, playful and calm, a fable you hear more than a score you listen to. Sound tells the player what happened before they look: whose turn it is, that a mark landed, that a land was won. Every land has its own sound world, and the sound blends across borders the same way the land does.

## What each land needs

After making any sound, run `art/audio/pack_lossless.py`: it packs the Ogg files smaller and checks that every sample stays the same.

- An ambient loop of 60 to 90 seconds. Each land has one of 72 seconds, `assets/audio/<land>/<key>_ambient.ogg`, made by `art/audio/ambience/make_ambience.py` (23 Dec 2026): mostly synthesised, with a few CC0 samples.
- A placing sound: the land's material, a note on its music's plucked instrument and a touch of its feel (wind, crickets, bubbles), bent the way its music bends the tune; one for each of the seven notes of C major, cross an octave above ring. The game plays the note that fits the chord of the music at that moment, so marks join the tune (23 Dec 2026). Win, tie and lose stings play the theme's opening on the land's lead instrument: in full for a win, cut off on an open chord for a tie, falling in minor for a loss. Made by `art/audio/sfx/make_sfx.py` from the same CC0 samples as the music.
- A short sting when the land is won, a softer open one for a tie, and a gentle falling one in minor when the player loses it (23 Dec 2026).
- Voices with no words, for the villagers and the animals, all synthesised by `art/audio/voices/make_voices.py` (23 Dec 2026). They come from where the figure stands and fade out by 36 m (`game/audio/voices.gd`).
  - **Villagers** share ten sounds in three takes each: murmur, cheer, groan, laugh, hum, hello, gasp, snore, grumble and clap. Each person has their own pitch, higher for small ones. What they are seen doing picks the sound: they cheer or groan at a mark or a land win straight away, take turns to murmur when friends meet, and now and then hum at work or snore in a nap.
  - **Animals** have one sound per kind, played when the animal does something. Lizards, tortoises, turtles, fish, butterflies and fireflies are silent.
  - Everyday sounds leave 1.6 to 3.6 seconds between them, so a land is never full of chatter. Cheers and groans don't wait.

| Land | Ambient | Placing | Win |
| --- | --- | --- | --- |
| Pine wood | Wind in the pines, a creek, a woodpecker far off | Logs knocking together | Wooden chimes |
| Snowy ridge | Soft wind, snow sifting | Ice blocks clinking | A glass bell |
| Cliff falls | The waterfall, mist, swifts | Slate clacking | A rising string flourish |
| Rust wastes | Hot wind, creaking metal, engines far off | Scrap clanging | An engine revving under a cheer |
| Village green | Birds, chatter, slow water round the islands, the windmill's sails | Hay and reed bundles thumping | The village bell |
| Pirate cove | Waves on the rafts, creaking rope, gulls | Barrels and planks knocking | A squeezebox jig and a cheer |
| Blossom hills | Bees, breeze in the blossom, a small stream, lantern chimes | Petals settling with a soft hush | A flute and soft chimes |
| Jungle falls | Falling water, dripping leaves, frogs and birds | Soft wood knocks | A bright wooden flute |
| Standing stones | Night insects, a low hum | Stone grinding | A choir swelling |

## Music

One main theme, played on the instruments of whichever land the camera is over, so the flight between lands changes the colour of the same tune. It stays quiet under play and rises on the title, on a land win and at the end of a game.

All music is code (MJ, 23 Dec 2026): written as notes from the one main theme and played with CC0 instrument samples by script, with no AI audio in the game. Each piece comes from `art/audio/main-theme/sheet/arrange_lands.py` (notes, as MIDI) and `render_samples.py` (sound).

| Piece | Instruments | Job |
| --- | --- | --- |
| Main theme | Music box: glockenspiel, kalimba, harp | The whole world in view; a version for each of the nine lands |
| Title | Small orchestra: string section, flute, harp, cellos, timpani | The title screen |
| Menus | Storybook folk: alto recorder, nylon guitar, pizzicato bass | Menus, pauses and night |
| Win | Village band: trumpet, horn, tuba, snare and cymbal; the last four bars and a held chord | A land won, and a game won |
| Lose | Storybook folk in minor: the last four bars softly, ending on a quiet minor chord; kind, not harsh | A game lost |

The four ACE-Step sketches of 23 Dec 2026 (`art/audio/theme-sketches/`) set the styles and gave the main theme its tune (music box waltz take 2, `b_music_box_waltz_s29`, in C major though F was asked for); they are reference only.

**Samples.** VCSL and VSCO 2 Community Edition (Versilian Studios) and FreePats' distorted guitars and finger bass, all CC0, kept outside the repo in `~/dev/_git/omniship-labs/tools/samples` (`XORIA_SAMPLES`). Choir, wind, crickets, the glassy pad and the cauldron bubbles are synthesised in the script.

A choice of theme in Settings can come later, once the main theme's land versions are done.

**Land versions.** The main theme is written down once as a 16-bar lead sheet, `art/audio/main-theme/sheet/theme.abc`, read from the sketch with Basic Pitch and tidied by hand, and built into `theme.mid` (melody, bass, chords) on one exact grid. Each land has its own character as well as its own instruments (MJ, 23 Dec 2026): rhythm, accompaniment, harmony colour and ornaments change, while the notes, 16 bars and 84 bpm stay, so every version lines up for crossfades. `sheet/arrange_lands.py` writes one MIDI arrangement per land into `sheet/lands/` and `render_samples.py` plays them. Re-voicing the sketch with ACE-Step (audio-to-audio, then cover mode from its melody codes) was tried first on 23 Dec 2026: the first kept the sketch's sound in every land, the second loosened the tune (`art/audio/main-theme/make_land_version.py`).

**What plays where.**

- Over one land: that land's version.
- Across a border: the two versions crossfade, weighted by where the camera is, like the ambience.
- On the title: the title piece. On menus: the menus piece. Game over: the win or lose piece once, then the whole world.
- The whole world in view: the music box version of the main theme, written from the same sheet so it crossfades bar for bar, with each land's ambience low under it. Nine versions at once would be mud.

## Shared sounds

- **Mirrow:** a small rolling storm, distant thunder that grows a little each game it learns.
- **Flight:** a gentle rush of air that rises and falls with the camera, with the swish of grass, a splash on water and a muffled hush under it where the drone touches the world.
- **Screens:** soft taps and a confirm sound, the same in every land.
- **Achievements:** three unlock sounds from the theme's opening, in `assets/audio/ui/`: a music box chime for every achievement, a string and harp swell for the hard ones (beating Thunderhead or Mirrow, the whole world), and a silly sliding tuba for the hidden Humble pie (23 Dec 2026).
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
| ACE-Step 1.5 (MIT), on MJ's Mac | The main theme and its land versions, title and win music, plus placing sounds, stings, villager murmurs, Mirrow, flight air and short ambient beds | MJ. Its makers allow commercial use and claim nothing; they say it was trained on licensed, public domain and royalty-free music |
| Kenney sound packs (CC0) | Screen taps, confirm sounds, and one-shots ACE-Step can't make well | No one: public domain, no credit needed |
| Freesound, CC0 filter only | Field recordings for ambient loops: wind, water, birds, insects | No one: CC0 |
| Public domain music | Folk tunes and old melodies to rework into land themes | The tune is no one's, but a recording has its own copyright: use only recordings marked public domain or CC0 (check each one, Musopen's included), or play the tune with ACE-Step |

Not used, because someone else keeps ownership or adds conditions: Stable Audio (its free licence stops at US$1M a year; MJ, 12 Dec 2026), Freesound sounds under CC BY or NC, the Sonniss GDC bundle (licensed, not given), Pixabay Music (can trigger copyright claims on videos), Incompetech's free route (needs credit), BBC Sound Effects (commercial use needs a separate licence) and any "royalty-free" track whose maker keeps the copyright.

**Where it runs:** MJ's Mac first, in model mode (other apps closed, 12 GB cap). ACE-Step 1.5 has a Mac version and needs under 4 GB with its language model off or on the CPU. Kaggle and Colab take batches of ambient loops and music takes, and Modal can train a small ACE-Step LoRA on the approved main theme so every land version stays one tune. Keep the prompt, seed and model of every kept sound in `art/audio/`, so its origin can be shown later.

## Delivery

- Ogg Vorbis at 48 kHz; loops run end to start with no loop points, and the game sets them looping. `art/audio/main-theme/sheet/export_game.py` cuts the music's.
- Loudness around minus 16 LUFS for the full mix.
- Names follow land, thing and variant, such as `cove_place_ring_a`, into `assets/audio/<land>/`.
- Sources kept in `art/audio/`.
