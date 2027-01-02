# Import format for lands and marks

How a land or a set of marks made in Blender goes into the game. The Game track owns this file and the Graphics track builds to it (issue #13). The look and the budgets are in `design/02-art-bible.md`, "Making the art in Blender"; this file is the contract the code relies on. Anything marked **Default, to confirm** can still change: ask on a Game track issue before building around a different choice.

## Where things go

| What | Source (Godot skips it) | Export the game loads |
| --- | --- | --- |
| A land | `art/lands/<land>/models/<land>.blend` | `assets/art/<land>/<land>.glb` |
| A land's marks | `art/lands/<land>/models/<land>_marks.blend` (or inside the land's .blend) | `assets/art/<land>/<land>_marks.glb` |

`<land>` is one of these keys, numbered as the rules core numbers lands (top left to bottom right). **Default, to confirm.**

| Land | Key | Place on the board |
| --- | --- | --- |
| 0 | `pine_wood` | Top left |
| 1 | `snowy_ridge` | Top centre |
| 2 | `cliff_falls` | Top right |
| 3 | `rust_wastes` | Middle left |
| 4 | `village_green` | Centre |
| 5 | `pirate_cove` | Middle right |
| 6 | `blossom_hills` | Bottom left |
| 7 | `jungle_falls` | Bottom centre |
| 8 | `standing_stones` | Bottom right |

The keys are for files and the team only; the game never shows place names.

## Units and axes

- 1 Blender unit is 1 metre, as in Godot. A field is 4 m across, a land 12 m, the board 36 m, a mark about 3 m wide.
- North is the top of the play view. In Blender that is **+Y**; the glTF exporter (with **+Y Up** on) turns it into Godot's **-Z**. East is +X in both.
- Apply rotation and scale before every export (Object > Apply > All Transforms), so every object comes in at scale 1.

## A land

The game builds the world under one node, `World/Board`, in metres. Each land sits under `Board/Lands` as a node named `Land0` to `Land8`, placed at the land's centre. Without a model, a `LandN` is a grey placeholder built in code (`game/world/world.gd`) with nine empties named `field_0` to `field_8`. A land's .glb replaces that placeholder: the game puts the .glb's root where `LandN` was, under the same name. A land is loaded once it is listed in `game/world/land_art.gd`; the loader relies on everything below. A land's marks may also come in further looks, `<land>_marks_b.glb` and `_c.glb`, with the same node names.

**Origin.** The land's origin is its centre, on the ground at height 0. Keep everything that belongs to the land inside the 12 m by 12 m square around it (x and y from -6 to 6 in Blender). The exceptions are scenery past the board's outer edge, such as the snowy ridge's north rim (its hall, lake and peaks), and a border blend that reaches up to 1.2 m over a neighbour's edge, short of its fields.

**Field empties.** Add an empty for each field, named exactly `field_0` to `field_8`, top left to bottom right. Decision (15 Dec): a land does not have to keep to a rigid grid. Its fields may sit anywhere inside the land, with gaps between them, at their own heights, tilted, and square or round; the game reads each field from its empty (`game/world/field_layout.gd`). The one rule that keeps the board readable: each field stays inside the land's square and nearer its own spot below than any other field's, so field 0 stays top left and the rows and columns keep their order. Lands that keep the grid put the empties on these spots:

| Empty | Blender (X, Y, Z) | Godot, relative to the land (x, y, z) |
| --- | --- | --- |
| `field_0` | (-4, 4, 0) | (-4, 0, -4) |
| `field_1` | (0, 4, 0) | (0, 0, -4) |
| `field_2` | (4, 4, 0) | (4, 0, -4) |
| `field_3` | (-4, 0, 0) | (-4, 0, 0) |
| `field_4` | (0, 0, 0) | (0, 0, 0) |
| `field_5` | (4, 0, 0) | (4, 0, 0) |
| `field_6` | (-4, -4, 0) | (-4, 0, 4) |
| `field_7` | (0, -4, 0) | (0, 0, 4) |
| `field_8` | (4, -4, 0) | (4, 0, 4) |

The empties are children of the land's root (or of a raft, below) and carry no scale. Each empty marks the middle of its field's top:

- **Place and height.** The empty's position is the field's middle, at the height of the top a mark stands on (up to about 8 m, as on cliff falls' stacks). A custom property `field_height` (metres above the land's origin) overrides the empty's own height, for an empty kept at 0.
- **Offset.** A custom property `field_offset`, `[east, north]` or `[east, north, up]` in metres in Blender's axes, moves the field from its empty. Use it when an empty must stay on its grid spot for now but the field's real middle is elsewhere (a raft's centre, say).
- **Tilt.** The empty's rotation is the field's: a tilt of up to about 35 degrees, any turn. Taps and the field cursor follow the tilted plane, and the mark leans with it (issue #203).
- **Shape and size.** A field is a 4 m square unless it has the custom property `field_radius`, in metres: then it is round with that radius (about 1.2 to 2 m). Taps and the field cursor follow the shape and size; a tap in a gap close to a field's edge still picks it.

Custom properties reach the game as glTF extras (enable **Include > Custom Properties** in the exporter).

**Ground.** Shape the ground freely. Each field's middle needs room for a mark at its own height and tilt: clear in a circle about 3.4 m across, or the whole round field. Terrain such as dunes may run through a field (decision, 14 Dec). Keep every outer edge of the land at height 0 so neighbours meet without a step (**Default, to confirm**). Paths and walls may follow the fields wherever they are.

**When a mark lands (issue #203).** A mark takes its field's whole pose, so it leans with a tilted field, against a wall or along a dune. When a mark lands, the game tells the land: its root, and any node inside it in the group `xoria_mark_reactor`, gets `mark_landed(field, mark, pose)` if it has that method, with the field's pose in the land's own space, so a land's script can part plants, scatter animals or ripple water there. The game also sets the global shader uniform `xoria_mark_push` (a `vec4`: the mark's world position and a strength that wobbles out and settles over about 1.6 s, 0 at rest) for land shaders that want to push grass, ferns, petals or water away from a landing mark.

**Picking needs no collision.** Fields are picked by maths on their place, height, tilt and shape, so lands have no collision meshes. A flat mesh over the lanes whose name ends in `-navmesh` becomes the villagers' navigation mesh.

**Materials.** One shared palette texture or vertex colours, not a large texture per object. A material whose name ends in `-vcol` makes Godot use the vertex colours. Switch backface culling on in each material. Only the rune stones glow (emission); nothing else emits.

**Tall props.** Make each tree, rock spire or other prop taller than 0.8 m its own object, narrower than 6 m. In the play view the game fades a prop see-through while it stands between the camera and a field of the land in play (`game/world/prop_fade.gd`), so a tall prop may stand anywhere that suits the land; ground, paths and wide rims never fade. A prop that sways uses `assets/art/land_sway.gdshader`, which reads the game's `fade` instance uniform; a plain material fades through the engine's own transparency.

**Leave out** lights, cameras and a world or sky: the game owns the light, the sky and the camera. Leave out animation for lands; things that move (water, grass, swaying) are done in the engine.

**Drone route (optional).** Between turns the drone dips down and flies level at about 2.4 m, a villager's eye height, from one land to the next. Today it flies a straight line between land centres. A land may add its own route in and out, so the drone follows a lane, a river or crosses a bridge: empties named `route_0`, `route_1` and so on, in flying order from the land's edge toward its centre, at the height to fly (about 2 to 3 m), all inside the land's square and clear of anything taller. The game reads them in `flight_route` in `game/camera/camera_rig.gd` and flies the curve through them (**Default, to confirm**: empties or a single curve named `route`, and whether one route serves both entering and leaving).

**Pirate cove rafts.** Each raft is its own object named `raft_0` to `raft_8`, on the water line, with that field's `field_N` empty as its child at the middle of the raft's deck (round rafts give `field_radius`). The game moves each raft, the field on it, its mark and taps on it together with the swell in `game/world/swell.gd` (issue #55): a rise of 0.12 m by default, or the field empty's `field_swell` in metres (0 holds a raft still). Water that should rise with the rafts uses the same waves: `#include "res://game/world/swell.gdshaderinc"` and `xoria_swell_height(board_xz)`, which runs on the game's swell clock (the global uniform `xoria_swell_time`), not `TIME`.

## A land's marks

One .glb per land holds one cross and one ring in that land's material. The game places a copy on each field that is played.

- Two root empties named `cross` and `ring`. Each one's origin is the mark's centre on the ground, with nothing else at the root.
- Under each, the pieces, each a separate object named `piece_0`, `piece_1` and so on, with its **pivot at the centre of its base**. The game raises the pieces out of the ground one by one in that order, so number them in the order they should rise (the centre first reads well for the cross).
- Under each, one thin strip running between the pieces, a little lower than them so it shows in the gaps, named `seam` with a material named `seam`. It keeps a plain natural colour: the game does not tint it or make it glow. The soft halo on the ground round a mark is added by the game (`game/marks/mark_glow.gdshaderinc`), so don't model one.
- The same footprint in every land: the whole mark inside a circle about 3 m across, centred on its origin, so it fits a field with room around it. The cross reads as an X from straight above (two diagonal bars, not dots), the ring as a closed ring.
- 50 to 150 triangles per piece. No animation: the rise, the dust and the ring of light are made in the engine and shared by every land.
- Leave out the glow on the ground; the game adds it.

The grey marks in play mode 1 (`game/marks/marks.gd`) follow these same names, so a land's marks drop in where they are.

## Exporting

- File > Export > glTF 2.0, format **glTF Binary (.glb)**, **+Y Up** on, **Apply Modifiers** on, Animation off (on only for rigged files such as villagers).
- One .glb per land and one per land's marks. Commit the .blend in `art/` and the .glb in `assets/art/`, so teammates and CI don't need Blender.
- Godot builds the lower-detail versions on import; don't model them for lands.
- Godot pulls each .glb's pictures out as `<land>_<name>.png` beside it. Set each one to **Lossy** compression at quality 0.8 in its import settings (the web build downloads every land before the title shows, and lossless pictures were most of its size). `tests/test_land_art.gd` checks this.
- **The apps pack the pictures again** (decision, 27 Dec). A Lossy picture is small to download but takes four bytes a pixel once loaded, so the app builds import the lands' pictures as Basis Universal, which stays packed in the graphics chip's memory at a quarter of that. The files are larger, so the website keeps the Lossy ones. `tools/ci/pack_pictures.py` changes the settings during the build only (`.github/workflows/build-xoria.yml`): leave them Lossy here. It takes pictures with mipmaps whose sides divide by 4, so keep to such sizes.
- After exporting, run `python3 art/tools/share_textures.py <land>` and import again. A picture the land and its marks both use then sits in one `.png` instead of one per file, so it is unpacked and kept in memory once. `tests/test_land_art.gd` checks this too.
- Then close the holes, after any change to a land or to the ground between: `python art/island/scripts/island_seams.py` (banks and a floor where the ground has open edges), then `python art/tools/give_backs.py` (a back for what can be seen from behind; about a minute and a half). `tests/test_no_holes.gd` looks for them.
- Never fix things in the imported scene in Godot. Fix them in Blender and export again.
- After exporting a land again, rebake the terrain heights with the rim's shape and the gaps the drone fits through, over and under the cove's water (after a change to the island's edges too), where villagers can stand, the soft shade and the phones' shadow shapes: `godot --headless --path . -s tools/world/bake_terrain.gd`, then the same with `tools/world/bake_walk.gd`, `tools/world/bake_shade.gd` and `tools/world/bake_shadows.gd` (about half a minute). `tests/test_terrain_bake.gd`, `tests/test_land_shade.gd` and `tests/test_shadow_shapes.gd` fail until you do.

## Checking a land before its pull request

1. Open it in Godot next to a 1 m test cube and a grey placeholder land: it is 12 m across, and each of its `field_0` to `field_8` is nearer its own spot on the placeholder than any other (`tests/test_land_art.gd` checks this).
2. Each field's middle is clear of props at its own height and tilt; the edges meet the neighbouring lands' height.
3. From straight above at the play zoom, the fields and a placed mark stay readable.
4. Triangles stay inside the budget in the Art bible; nothing but rune stones glows.
5. The source and licence of everything in it are recorded in `LICENSING.md`.
