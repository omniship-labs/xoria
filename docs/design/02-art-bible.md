# Art bible

The visual source of truth for Xoria: the look, the logo and type, the nine flavours, how borders blend, how art is made and what it must meet. Land sheets add what is special to each land. Owner: the art lead, an AI agent (Production plan tab); MJ signs off every asset.

## Visual pillars

1. **One painted world.** Every land is painted by the same hand. Each has its own colours and touches, and ground, paths and seams flow across every border.
2. **Play reads first.** From straight above, you can tell the fields, the marks and whose turn it is in under a second.
3. **Handmade and warm.** Even the rust feels made with care, never grim or cold.
4. **Xoria's own.** Nothing copies a named game, film, show, studio or artist.

## The shared style

Fantasy concept art: loose, visible brush strokes; layers of mist and cloud that fade distant land into soft blue-grey; huge skies with towering clouds; cliffs and peaks on an epic scale; a soft, slightly muted palette with a few saturated accents and warm light breaking through. The reference paintings set the mood only; nothing is traced or copied from them.

What the key art and flights aim for:

- **Strong value layers:** dark, rich silhouettes up close, mid tones in the middle, pale misty land far away.
- **Vertical scale:** cliffs, spires and falls that tower over tiny people and rafts.
- **Light shafts:** warm beams breaking through cloud and mist onto one spot.
- **A few glowing accents:** one saturated glow or colour (a rune, a sail, red leaves) against the muted rest.
- **Painted shapes, not filtered ones:** edges lost in mist and found where it matters, which needs a concept artist's hand, not a filter over a render.

**The play space as a place.** A round stone plateau with a ring of carved glyphs, fenced by posts and rope over a misty chasm with rope bridges to the cliffs around it, is the model for cliff falls: its fields cut into the plateau top, bridges as paths to the neighbouring lands, and one warm shaft of light on the field in play.

**Keeping play readable.** The painted haze belongs to the flights, the title and the menus, and even there it only softens the farthest land: every land keeps its full colour. At the play view the fields, paths and marks stay crisp and evenly lit, and the mist sits at the land's edges and in the distance.

**Default, to confirm:** the same lighting model, brush texture, shading softness and outline (none) in every land. It lives in the materials, not in screen effects, so phones and headsets show the same world as desktop.

**Lit without ray tracing first.** Desktop has an Ultra setting with ray-traced light (Technical design tab). Art is lit and approved without it, so every platform sees the finished painting; then the art lead checks each land in Ultra, so the extra light deepens the painted look and never turns it photoreal.

## Logo and type

**Chosen by MJ on 11 Dec:** Almendra for the logo and the display type. The canvas's Brand tab shows the logo, the app icon and the reading font.

- **Wordmark:** XORIA in capitals, with the X drawn as the cross mark in the cool blue and the O as the ring mark in the warm amber, the other letters in a warm cream or deep ink. Under it, smaller and widely spaced in Inter Bold: ULTIMATE TIC TAC TOE, the same in the game as on the website and in the README.
- **Logo files (14 Dec):** `assets/ui/logo/`, built by `art/brand/make_logo.py` from vector shapes and the repo's fonts, with every letter turned into outlines. The X and O are drawn as the game's cross and ring, not set as Almendra letters. On light grounds the marks use the deeper pair, cross #1f8fd6 and ring #e0782a, so they keep their contrast on cream.
- **App icon (14 Dec):** for now, the ring and the cross on warm dark glass, which stays sharp down to 16 px; `icon-small.svg` is the heavier cut for favicons. Once the painted lands are finished, a painted version of the floating island (the nine lands on the cliff island from the key art, with a cross and a ring) can replace it as the app icon, keeping the marks icon as the favicon.
- **Liquid Glass icon (2 Jan):** iPhone, iPad, the App Clip and the Mac use a layered version, `addons/xoria_native/ios/Icon/AppIcon.icon`: the ground, the ring and the cross apart, in the same places, without the baked rim and outline. The marks are solid with sharp edges and no glass shine or shadow on them, since that draws a bevel; only the rim of the whole icon is glass, which the system adds. `make_logo.py` writes it; change it there, not in Icon Composer, or the next run overwrites it. The default look has a light cream ground with the deeper blue and orange; the dark look has the warm dark ground with the bright pair; in the clear and tinted looks the cross is white and the ring grey, so the two stay apart without colour.
- **Display font:** Almendra, a calligraphic storybook face, for the logo, the title screen, screen titles and the big moments (a land won, the game won). It is free under the SIL Open Font Licence, so it can ship inside the game.
- **Reading font**, for menus, buttons and small text: the text font from design-beacon's tokens, so the game matches the org's other apps. The canvas uses Inter as a stand-in.
- **Rules:** the logo always keeps the blue X and amber O; in the game it sits on the sky or on a painted scene, never boxed, and flat light and dark versions serve the store, the web and print; Almendra is never used below 24 px or for body text.

## Nine flavours

Each land keeps a light touch of its own, carried only by palette, sky, props, particles and one signature touch in its materials. Shapes, lighting and shading stay shared, so the map reads as one painting.

| Land | Palette and sky | Signature touch | Marks made of |
| --- | --- | --- | --- |
| Pine wood | Deep greens, cool morning light, low mist | Soft bands of mist between the trunks, like a watercolour wash | Logs |
| Snowy ridge | White, slate blue, pale sky | Warm lantern light glowing through walls of cut ice | Ice blocks |
| Cliff falls | Saturated blue sky, towering white clouds | Firmer shadow edges and sparkles on the falling water | Stacked slate |
| Rust wastes | Red dust, rust, hazy orange sky | Scrap and chrome props, dust devils and blowing dust | Salvaged stone and welded scrap |
| Village green | Warm gold light, silver water; the base look | Light glinting on the slow river between grassy islands | Bundles of hay and reeds |
| Pirate cove | Turquoise water, pale sand, bright sails | Barrels, ropes and sails; the raft fields sway | Barrels and ship planks |
| Blossom hills | Soft pinks and whites, a pale spring sky | Petals drifting and pooling on the paths, paper lanterns | Thick almond boughs and a sakura wreath |
| Jungle falls | Bright leaf greens, jade water, red-brown rock and flower reds | Broad solid leaf shapes, moss, thick roots | Pale kapok limbs and twisted lianas |
| Standing stones | Dusk violet heath | Runes glowing pink and violet, with soft bloom on the runes only | Grey stones, the cross carved with plain runes |

## What never changes between lands

- **Marks and player colours.** The marks on the board keep their material's natural colour, told apart by shape alone; the game adds a subtle glow in the land's own light on the ground round every one, the same for both players. Where a player is shown by colour (logo, interface), the cross is cool blue (#55c8ff) and the ring warm amber (#ffa04d); no land uses those two hues near its fields. A computer player's name is violet instead, whichever mark it plays, so it never reads as a person's.
- **Play signals.** The glow on the land to play in, and the see-through mark look the same everywhere.
- **Fields.** Clearings stay open and evenly lit, so the 3 by 3 reads in every land.
- **Villagers.** One shared look and one way of moving; their clothes and props take a touch of their home land's colours.

## How the borders blend

- **Flavour weights.** A low-resolution map over the terrain stores how much of each land's flavour applies at every point. Across a border band it fades from one land to the next, with painted noise so the seam is never a straight line. **Default, to confirm:** a band about 4 m wide, a third of a land.
- **What fades:** ground colour and texture, grass and foliage tint, fog colour and the sky above. The shared shader mixes the two neighbours' palettes by the weight.
- **Props mix.** In the band, props of both lands appear at random spots, thinning out away from their land, and the physical seam (river, wall, hedge or forest belt) gives each border a shape.
- **Seams tell the story.** Where the wastes meet the green, scrap fences turn into hedges; where the cove meets the falls, the spray turns to surf. The Story bible calls this the Weave.

## Making the art in Blender

**Default, to confirm:** keep .blend files as the source and commit exported .glb files, so teammates and CI don't need Blender.

1. **Set up.** An official Blender release. Sources in `art/` with an empty `.gdignore` so Godot skips it, exports into `assets/art/<land>/`. One .blend per land, plus shared files for marks, villagers and props.
2. **Scale.** 1 Blender unit is 1 metre, as in Godot. A field is 4 m across, a land 12 m, the whole board 36 m, a villager 1 m tall and a mark about 3 m wide; every other prop follows the scale reference below. Apply rotation and scale before every export. A prop's origin sits at the centre of its base, a land's at its centre.
3. **Look.** Soft rounded shapes, coloured with vertex colours or one shared palette texture, not a large texture per object. A material name ending in `-vcol` makes Godot use its vertex colours. Switch backface culling on in each material before export. Only the marks' seams and the rune stones glow.
4. **Triangle budgets.** A tree 300 to 800, a rock 50 to 200, a cottage 1,000 to 2,000, a villager 900 to 1,500, a mark piece 50 to 150. Grass, flowers and falling leaves are scattered in the engine, not modelled. Godot builds the lower-detail versions on import.
5. **Lands.** Model each land's ground with its own height and shape, but keep the nine field centres flat and clear. Keep every edge at the shared border height so neighbours meet without a step. Add an empty at each field centre named `field_0` to `field_8`, top left to bottom right. Draw the lanes, paths and walls to match the grid exactly.
6. **Paths for villagers.** A flat mesh over the lanes named with `-navmesh` becomes the navigation mesh. Lands need no collision meshes, since fields are picked by position.
7. **Marks.** For each land, the pieces of one cross and one ring in its material, with the same footprint everywhere. Each piece is a separate object with its pivot at its base so the engine can raise them one by one, plus a thin seam strip with a material named `seam`, in a plain natural colour that the game leaves alone. The animations are made in the engine.
8. **Villagers.** One body for all, with different hats, colours, sizes and things they carry. `art/villagers/scripts/people.py` lists who lives in each land and `figure.py` builds them, all into one `villagers.glb`. There is no rig: every corner says in its UV which part it belongs to (body, head, arms, legs) and `villager.gdshader` turns the parts round shared joints, so a villager is one mesh, one material and one draw. The poses (walk, wave, point, cheer, dance, sit, nap, work, sulk, clap) are in `game/villagers/villager_figure.gd`.
   Animals are made the same way (`art/animals/scripts/`): one mesh in vertex colours each, up to 1,500 triangles, with parts turned round their joints by `animal.gdshader`. A flock or a shoal is one mesh too, and `flock.gdshader` moves its members. Pale colours are held back, or the colour grade burns them out.
9. **Export.** glTF 2.0 as .glb, +Y Up, Apply Modifiers on, Animation on only for rigged files. One .glb per land and per shared set.
10. **Check in Godot.** Next to a 1 m test cube and a villager, check that the field empties line up with the grid, and fix things in Blender, never in the imported scene.

### Scale reference

Every land is built to one scale, so props match across borders (decision, 16 Dec). The yardstick is a villager 1 m tall, and village green's cottages are the anchor for buildings. Heights run from a prop's base to its top; ships are measured by length. `tests/test_land_scale.gd` measures each land's props against this table.

| Prop | Size | Examples |
| --- | --- | --- |
| Villager | 1 m | the lead villagers; a child is about 0.7 m |
| Door | 1 to 1.4 m tall | cottage doors, hut doors: a villager walks through without ducking |
| Sheep, goat | 0.35 to 0.55 m | village green and standing stones sheep |
| Deer, stag | 0.9 to 1.15 m, antlers included | |
| Dog, fox, hare, goat and other small animals | 0.1 to 0.7 m | shown a little larger than life so they read from the play view; `art/animals/scripts/animals.py` |
| Bush, fern | 0.3 to 1 m | |
| Cart, buggy, small machine | 0.8 to 1.8 m | the rust wastes buggy |
| Young tree | 1.2 to 2.5 m | pine wood's young pines |
| Cottage, hut, pavilion | 1.8 to 2.8 m | village green's cottages, standing stones huts, the ice hall, the tea pavilion |
| Ordinary tree | 1.8 to 4.5 m | pines, orchard trees, sakura, jungle trees |
| Palm | 2.2 to 4 m | pirate cove and cliff falls palms |
| Standing stone | 1.2 to 2.6 m | |
| Hall, mill, tower | 2.6 to 4.5 m | the bell mill, the pagoda |
| Big machine | 2.6 to 4 m, chimney included | the Old Engine |
| Ship | 5 to 7 m long, masts 4 to 6 m | the cove's ships |
| Tall pine at the back of the pine wood | 3 to 6.8 m | grows toward the back, always lower than the Old Pine |
| Landmark tree | 5 to 7.5 m | the Old Pine, jungle falls' kapoks |
| Mountain, cliff, rim peaks | 5 to 14 m | the north rim starts at the snowy ridge (up to 11 m) and runs on to cliff falls; the pine wood has none; these are the largest set pieces allowed, and nothing on the board is taller |

**Starting assets, Default, to confirm:** free CC0 packs restyled to match, replaced with Xoria's own models over time.

## Public domain references

Painters whose work is free to use (MJ, 11 Dec 2026). Use their pictures for mood and reference, never as a picture to copy: blend two or three for each piece so Xoria keeps an original style of its own. Attach the painting rather than writing a painter's name in a prompt.

| Painter | Take from them | Good for |
| --- | --- | --- |
| J. M. W. Turner (1775 to 1851) | Glowing light through mist and spray | The sky, cliff falls |
| John Constable (1776 to 1837) | Towering clouds, fresh greens | Village green, big skies |
| Caspar David Friedrich (1774 to 1840) | Layered mist, small figures against huge views | Snowy ridge, drone flights |
| Thomas Cole (1801 to 1848) and Albert Bierstadt (1830 to 1902) | Vast valleys, golden haze, epic scale | The world from high above, key art |
| Ivan Shishkin (1832 to 1898) | Pine forests, sunlit clearings | Pine wood |
| Katsushika Hokusai (1760 to 1849) and Utagawa Hiroshige (1797 to 1858) | Clean shapes, flat colour, waves, blossom | Blossom hills, pirate cove, marks |
| Raja Ravi Varma (1848 to 1906) | Rich colour, warm skin tones, draped cloth, lamp-lit faces | Villagers' faces and clothes, warm light |

Get the pictures from the open-access collections of the Met, the Rijksmuseum, the Art Institute of Chicago and the National Gallery of Art, and check that each picture's page says public domain or CC0. Many of Ravi Varma's paintings show gods and epics: take colour, light and cloth from them, not the scenes themselves.

## Land prompts

Briefs for a concept artist or prompts for an image tool. Leave the names of other games, studios and artists out of every prompt. Where a land has a land sheet, the sheet's concept sketch line is the fuller brief.

**Start every prompt with the shared line:** Fantasy concept art painting of a stylised 3D world, loose visible brush strokes, layered mist and atmospheric depth fading to soft blue-grey, huge sky with towering clouds, epic scale, soft muted palette with a few saturated accents, warm light breaking through, an original world, clean readable shapes, open clearings for the fields, no text, no logos. **Then add** "seen from straight above, like a drone photo" for play views, or "seen from a low drone at a slant" for flights, and then the land's line.

- **Pine wood:** A pine wood just after rain. Tall dark pines with orange trunks stand round nine sunlit clearings of moss and ferns, joined by soft dirt paths strewn with needles. Shafts of gold light fall through the branches onto a huge ancient pine with a painters' camp in its shade, and soft bands of mist hang between the trunks.
- **Snowy ridge:** A raised snowfield on a high ridge at dawn. Packed-snow paths lined with marker poles and ice lanterns, a long hall of cut ice blocks glowing gold from within against a slate-blue cliff, and a frozen lake with neat squares cut from it. Pink-gold light on the crests and long blue shadows.
- **Cliff falls:** A round green plateau below a tall grey slate cliff. A waterfall drops into a deep turquoise pool, throwing mist and a faint rainbow across the fields. Stacked slate walls divide the fields, rope bridges cross a misty chasm, ferns and moss cover every rock.
- **Rust wastes:** A sun-baked waste of red dust and rust where a machine age burned out long ago. Nine riveted machine decks in worn teal, cream, ochre and iron half sunk in the dunes, stepping down over terraces of banded sandstone to a dry riverbed, gears and pipes between them, a great old engine under repair, banded sandstone buttes, a patched-up buggy with a tall flag, a dust devil under a hazy orange sky.
- **Village green:** A cosy village green at the heart of the world, where a slow, clear braided river winds between low grassy islands. Dutch village houses in painted timber and brick stand on the islands, joined by plank bridges and shallow fords, iron lamps light the lanes, bunting hangs beside a well, a windmill turns at the river's bend and herons wade in the shallows, all in the warmest gold light in the world.
- **Pirate cove:** A sheltered bay of clear turquoise water ringed by pale sand and leaning palms, open to the sea on one side. The fields are round rafts of lashed planks and barrels, roped together by plank walkways and rocking on small waves, with a weathered ship beached on its side, a lookout post with a patched flag, lanterns and gulls.
- **Blossom hills:** Gentle terraced hills in early spring under a soft pale sky. Rows of cherry trees in pink and almond trees in white, petals drifting across the fields and pooling along the paths, beehives under the trees, paper lanterns in the branches, low stone walls and a wooden footbridge over a small stream.
- **Jungle falls:** A dense, warm Amazon jungle, without palms. Mossy slabs lifted by roots stand unevenly in a jade river; one tall, thin waterfall drops from a flat-topped red-brown mountain on the east side, clear of the title's view over the west side; kapoks with buttress roots tower over broad leaves and red heliconias.
- **Standing stones:** A windswept heath at dusk. A ring of tall grey standing stones circles the centre field, some carved with softly glowing runes, purple heather in the fields, fireflies rising in the blue hour and a thin crescent moon.
- **The whole world:** The nine lands from high above, joined into one square map and blending at their seams through rivers with small bridges, hedgerows, a forest belt and low foothills. Tall snowy peaks only along the north rim, rolling hills and forest far beyond in golden haze, tiny villagers on the paths.
- **Marks:** A cross and a ring, each about as wide as a cottage, built from the land's own material, resting in a clearing, in its natural colours, with a plain binding between the pieces and no coloured light.
- **Villagers:** Small, friendly villagers about knee-high to a cottage door, rounded and simple, faces only suggested, in bright single-colour tunics and hats, each with a look and manner of their own.

## Asset specs

**Default, to confirm**, for the art lead to settle:

- **Budget:** about 30,000 triangles per land on screen on phones and 80,000 on desktop; textures 1024 px at most, one shared atlas for the world plus a small one per land. Phones get fewer grass blades, a coarser ground and lower resolution.
- **Lightening:** after a land's script writes its model, run `art/tools/lighten_land.py <land>`. It drops the triangles no camera can see and simplifies the rest to within a few millimetres (less than a pixel at the closest play view on a phone), so the land looks the same with about a quarter fewer triangles. Then import and rerun the height and shade bakes. `tests/test_land_triangles.gd` holds each land to its own budget.
- **Names:** land, thing and variant, such as `wastes_scrap_tower_a` or `grove_tree_b`.
- **Readable from above:** every asset uses the shared material and its land's palette, and passes a top-down check that fields and marks stay readable at the play zoom.
- **Ground level and high above:** Explore mode flies just above the ground, so every land is finished up close: dense ground cover, close-up detail textures, props finished on every side, no bare terrain or seams. For the high view each land has a distance version, and a far backdrop sits past the outer ring. The level artist signs off each land at both heights.
- **Headsets:** each land has a lower-detail version inside the headset budget in the Technical design tab.

## On the canvas

- **Brand tab:** the Xoria logo in Almendra, the app icon and the reading font.
- **One style, nine flavours:** the whole map in the shared style, each land's flavour and a close-up of the pirate cove. Style direction from renders, not final art.
- **Layout sketches:** each land seen from above to settle its layout, landmarks and light, and a sketch of the sky with Mirrow. Sketches for a concept artist to start from, not final art.
- **One board per land:** its concept sketch, story and four villagers, matching its land sheet. Lands without a sheet yet show their layout sketch until the sheet is written.
