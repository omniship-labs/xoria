# Pine wood: plan and prompts

Land art for the pine wood (issue #83, part of the Land art epic #81). First land in the production order (`docs/design/09-land-sheets.md` was written pine wood first, and it is the only land with a full sheet besides the snowy ridge). Land key `pine_wood`, land 0, top left (`docs/import-format.md`, issue #13).

Sources: `docs/design/02-art-bible.md` (shared style, Nine flavours, Making the art in Blender, Land prompts, Asset specs), `09-land-sheets.md` (Pine wood), `11-art-prompts.md` (how to run Z-Image-Turbo, closing line, marks frame, review list).

## Assets and how each is made

| # | Asset | Made with | Source file (Godot skips `art/`) | What the game loads |
| --- | --- | --- | --- | --- |
| 1 | Land concept, low drone at a slant (key image for the land board, flights, loading) | Z-Image-Turbo in ComfyUI, 1344×768, 4 seeds | `art/lands/pine_wood/paintings/concepts/` | nothing (reference) |
| 2 | Play view, straight above (checks the 3×3 reads) | Z-Image-Turbo, 1024×1024, 4 seeds | `art/lands/pine_wood/paintings/concepts/` | nothing (reference) |
| 3 | Terrain: ground, paths, clearings, pines, Old Pine, camp | Blender, modelled from 1 and 2; the Old Pine and the camp props start as TRELLIS.2 shapes (below) | `art/lands/pine_wood/models/pine_wood.blend` | `assets/art/pine_wood/pine_wood.glb` with `field_0`…`field_8` empties, a `-navmesh` lane mesh, `-vcol` materials |
| 4 | Ground textures: needle-and-moss path, moss-and-fern clearing | Z-Image-Turbo, 1024×1024 straight down, flat light; then made tileable and cut to the 1024 px limit | `art/lands/pine_wood/textures/` | `assets/art/lands/pine_wood/textures/*.png` (one small per-land atlas) |
| 5 | Borders: east to the snowy ridge, south to the rust wastes | Z-Image-Turbo concept, 1344×768; in game the shared border shader plus props from both lands | `art/lands/pine_wood/paintings/concepts/` | props live in the land .glb |
| 6 | Marks: a cross of two crossed logs, a ring of log rounds | Z-Image-Turbo top-down pair for the look; each piece shape on plain white, cut out with `mmk cutout`, then TRELLIS.2 (`mmk 3d`, 512, no texture); cleaned to 50–150 triangles per piece and repainted with vertex colours in Blender | `art/lands/pine_wood/models/pine_wood_marks.blend`, piece pictures in `art/lands/pine_wood/renders/` | `assets/art/pine_wood/pine_wood_marks.glb`: roots `cross` and `ring`, `piece_0…`, a `seam` strip with material `seam` |
| 7 | Win look: the great mark of whole pine trunks, light shafts swinging onto it, painters cheering | Z-Image-Turbo concept, 1344×768 | `art/lands/pine_wood/paintings/concepts/` | the rise and light are engine effects; only the trunk pieces are new meshes (from 6) |
| 8 | Tie look: the land's fields full, no line; the shafts dim and the painters shrug | Z-Image-Turbo concept, 1344×768 (after MJ picks 1) | `art/lands/pine_wood/paintings/concepts/` | engine effect |

Raw model outputs stay out of git (`art/.gitignore` ignores `raw/`); picks are copied in at reduced size for review, and full-size picks are committed only once MJ approves them.

## Settings (all Z-Image-Turbo runs)

ComfyUI workflow from `~/dev/ComfyUI/user/default/workflows/mmk-z-image-turbo-gguf.json` driven through the local API by `art/tools/comfy_batch.py`: `z-image-turbo-Q4_K_M.gguf`, `Qwen3-4B-Q4_K_M.gguf` (lumina2), `ae.safetensors`, ModelSamplingAuraFlow shift 3, KSampler 8 steps, CFG 1, `res_multistep`, `simple`, denoise 1. No negative prompt. Seeds 101 to 104 for every piece, so a good seed can be reused across pieces. Run under `mmk comfyui` (model mode, 12 GB cap, swap guard, offline sandbox).

Every prompt is built the same way: **shared line + view words + piece line + closing line**, never shortened.

**Shared line** (Art bible, Land prompts):

> Fantasy concept art painting of a stylised 3D world, loose visible brush strokes, layered mist and atmospheric depth fading to soft blue-grey, huge sky with towering clouds, epic scale, soft muted palette with a few saturated accents, warm light breaking through, an original world, clean readable shapes, open clearings for the fields, no text, no logos.

**View words:** "seen from a low drone at a slant" (flights) or "orthographic map view, camera pointing straight down at the ground from directly overhead, no horizon, no sky" (play views; the shared line drops "huge sky with towering clouds" there).

**Closing line** (Art prompts):

> A pure painting with every surface plain and unmarked, in an original style of its own. Pure cool blue and warm amber appear only in the two players' marks and the giants; the land keeps its own colours. The nine fields are open, flat and evenly lit, so the 3 by 3 grid reads at a glance. A gentle, friendly, peaceful mood.

## Prompts (piece lines)

**3D piece pictures (MJ, 13 Dec: "make sure that each model has details!"):** one object per picture, filling the frame, on plain white, with the surface detail spelled out (bark plates, moss, lichen, resin, needles, cones, growth rings, cracks). The tree is made both whole (`pw-piece-pine`) and as parts (`pw-part-trunk`, `pw-part-branch`) to compare in TRELLIS.2. Tall pieces are 1024 wide by 1344 high.

### 1. `pw-concept-slant` (1344×768)

Land line plus the sheet's concept sketch:

> A pine wood just after rain. Tall dark pines with orange trunks stand round nine sunlit clearings of moss and ferns, joined by soft dirt paths strewn with needles. Shafts of gold light fall through the branches onto a giant ancient Scots pine with clear tiers of drooping needle branches and a tall orange trunk, with a painters' camp in its shade, and soft bands of mist hang between the trunks. Low through the ferns at dawn, a gold shaft on the Scots pine's orange trunk, canvases drying on a line, an old painter in a huge straw hat at an easel with a red squirrel on top, a painter asleep in a hammock, two small painters flicking paint at each other by the fields, and deer in the mist.

### 2. `pw-play-top` (1024×1024, straight-above view words)

> A pine wood just after rain. Nine square sunlit clearings of moss and ferns in a neat 3 by 3 grid, divided by soft brown dirt paths strewn with pine needles and crossed by roots. Tall dark pines with orange trunks stand round the edge of the grid. One giant ancient Scots pine with clear tiers of drooping needle branches and a tall orange trunk, standing at the north edge of the centre clearing, with a small painters' camp of easels and a canvas line in its shade. Soft bands of mist at the edges only; the clearings themselves are crisp, open and evenly lit.

### 4a. `pw-tex-path` (1024×1024, no shared line: a texture, not a scene)

> Seamless flat texture seen from straight above, soft brown forest dirt path strewn with orange-brown pine needles, a few small cones and thin roots, painted with loose visible brush strokes in a soft muted palette, even flat light with no shadows, no horizon, fills the whole frame edge to edge.

### 4b. `pw-tex-clearing` (1024×1024, no shared line)

> Seamless flat texture seen from straight above, soft green moss with small ferns, clover and a few tiny pale mushrooms, painted with loose visible brush strokes in a soft muted palette, even flat light with no shadows, no horizon, fills the whole frame edge to edge.

### 5a. `pw-border-snow` (1344×768, slant)

> A close view of the border between a pine wood and a snowy ridge. The ground rises gently to the right, the tall dark pines with orange trunks thin out, frost whitens their needles, then the first snow lies between the roots and soft mist drifts across. The two lands' colours blend in a soft painted band with no straight line. One mossy field corner of the pine wood at the left edge and one packed-snow field corner of the ridge at the right edge.

### 5b. `pw-border-rust` (1344×768, slant)

> A close view of the border between a pine wood and a waste of red dust and rust. The pines grow sparse and dry, and the painters' world meets the tinkerers' at a felled-timber yard of stumps, neatly stacked logs and an old rusty saw cart, where needles give way to red dust. The two lands' colours blend in a soft painted band with no straight line. One mossy field corner at the left edge and one red packed-sand field corner at the right edge.

### 6a. `pw-marks-top` (1024×1024; marks frame from Art prompts, no shared line)

> Top-down view of two large game marks laid on a flat patch of soft green moss and ferns in a pine wood: a cross and a ring, each about as wide as a cottage, built from pine logs: the cross from two long barked pine logs crossed in an X, the ring from short round log sections standing in a closed circle. The cross is tinted cool blue, the ring warm amber, with a thin seam of that colour's light between the pieces. Clear, bold shapes that read instantly from above. Soft even light.

### 6b. `pw-piece-log` (1024×1024, for TRELLIS.2; no shared or closing line)

> A single straight pine log lying on its side, seen at a three-quarter view from slightly above. Deeply ridged orange-brown bark broken into thick scaly plates, a few patches of green moss and pale lichen on top, a bead of amber resin at one knot, two sawn-off branch stubs, and pale cut ends showing clear growth rings, radial cracks and a darker heart. isolated alone on a pure plain white background, the one object filling the frame edge to edge with a small margin, soft even studio light from the front, sharp focus on every surface detail, stylised like a hand-painted game prop.

### 6c. `pw-piece-round` (1024×1024, for TRELLIS.2; no shared or closing line)

> A single short round section of pine log standing upright, seen at a three-quarter view from slightly above. Deeply ridged orange-brown bark in thick scaly plates with a strip of green moss down one side, and a pale sawn top showing tight growth rings, radial drying cracks, a darker heartwood centre and a few saw marks. isolated alone on a pure plain white background, the one object filling the frame edge to edge with a small margin, soft even studio light from the front, sharp focus on every surface detail, stylised like a hand-painted game prop.

### 6x. `pw-piece-pine` (1024×1344, for TRELLIS.2; no shared or closing line)

> One whole tall Scots pine tree, seen from the side at eye level, the full tree from roots to tip. A slightly leaning trunk with deeply ridged bark, grey-brown at the base turning warm orange higher up, moss on one side, roots spreading at the foot; clear separate tiers of drooping branches with dense layered clusters of dark green needles, a few cones, sunlit needle tips. isolated alone on a pure plain white background, the one object filling the frame edge to edge with a small margin, soft even studio light from the front, sharp focus on every surface detail, stylised like a hand-painted game prop.

### 6x. `pw-part-trunk` (1024×1344, for TRELLIS.2; no shared or closing line)

> The bare trunk of one tall Scots pine with no branches or needles at all, only short sawn branch stubs, seen from the side at eye level, roots spreading at its foot. Deeply ridged bark in thick scaly plates, grey-brown at the base turning warm orange higher up, green moss and pale lichen on one side, a resin scar. isolated alone on a pure plain white background, the one object filling the frame edge to edge with a small margin, soft even studio light from the front, sharp focus on every surface detail, stylised like a hand-painted game prop.

### 6x. `pw-part-branch` (1024×1024, for TRELLIS.2; no shared or closing line)

> One single detached pine branch cluster, a drooping bough seen from the side, a short woody stem at one end fanning into dense layered sprays of dark green pine needles, a few small brown cones hanging under it, lighter green sunlit tips. isolated alone on a pure plain white background, the one object filling the frame edge to edge with a small margin, soft even studio light from the front, sharp focus on every surface detail, stylised like a hand-painted game prop.

### 7. `pw-win` (1344×768, slant)

> A pine wood just after rain. In the centre of nine mossy clearings, a giant game mark made of whole pine trunks has just risen from the ground, a great cross of two huge barked trunks; every shaft of gold light through the canopy swings onto it, sawdust and needles drift in the beams, and small round painters in straw hats cheer around it and set up easels to paint it, while deer look up from the mist.

### 8. `pw-tie` (1344×768, slant; run after MJ picks a concept seed)

> A pine wood just after rain, every one of the nine mossy clearings holding a game mark of pine logs, crosses and rings mixed with no line of three. The shafts of gold light soften and spread evenly over all the fields, and the small painters in straw hats shrug, laugh and hang a half-finished canvas on the line.

## Review before MJ

Each pick goes through the review list in `11-art-prompts.md` (fields read first, no text, no pure blue or amber in the land, same world as the key art, gentle). Key art (#26) is still unpainted, so "same world" is checked against the other picks only until it exists.
