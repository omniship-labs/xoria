class_name XoriaWalkMap
extends RefCounted
## Where a villager can stand on the painted lands, and how high the ground
## is there (issue #54). The terrain height map (XoriaTerrainHeights) can't
## say: it keeps the top of everything, plants and roofs included, so it finds
## nowhere to stand on cliff falls, whose fields are all metres up.
##
## A grid of cells over the whole round island: the board and the outskirts of
## the lands round it. A cell can be stood on when its ground is solid and
## level, nothing hard sticks up in it and no water covers it; on the board it
## also lies about as high as the nearest field. Cells a villager can step
## between share a stretch number, across the borders of the lands too.
##
## Where the ground breaks off, a link leads on (Link): over a bridge, by a jump
## or up a rope ladder. XoriaWalkWays finds the way through both.
##
## It also says where there is open water and how high its surface lies, for the
## animals that swim (XoriaAnimals), in stretches of the same kind, each inside
## one land of the board.
##
## Everything is in board space (metres). Baked by tools/world/bake_walk.gd.

const G = preload("res://game/world/board_geometry.gd")

const BAKED := "res://assets/art/walk_map.res"
## One cell's side, in metres, and how many a land has. The grid reaches a land's
## width past the board on every side, further than the island's rim.
const CELL := 0.25
const LAND_CELLS := 48
const SIZE := LAND_CELLS * 5
const HALF := SIZE * CELL * 0.5
## Nobody goes nearer the island's rim than this, in metres.
const RIM_ROOM := 0.8
## Each cell is looked at in this many spots a side, so a thin trunk or post
## in it isn't missed.
const FINE := 3
const FINE_SIZE := SIZE * FINE
## Ground may differ this much inside a cell, and between two cells a
## villager steps between, in metres.
const ROUGH := 0.17
const STEP := 0.26
## How far above or below the nearest field a villager may stand, in metres:
## keeps them off roofs, ship decks and the foot of the cliffs.
const OFF_FIELD := 0.9
## Stretches smaller than this many cells are left out.
const SMALLEST := 24
const NONE := -100.0
## Open water is at least this deep, in metres (the painted beds of the canals
## lie just under it), over at least this many of a cell's spots, and its
## stretches are at least this many cells big.
const DEEP := 0.01
const MOSTLY := 6
const SMALLEST_WATER := 16

## Plants, light and spray: a villager walks through them.
const SOFT := ["land_sway", "jungle_sway", "meadow_sway", "bush_grow", "rainbow",
	"ripple", "surf", "land_signals", "land_curtain", "ground_mist", "light_shafts",
	"rope_swing", "falling_water", "koi"]
const WATER := ["still_water", "sea_water"]
const SOFT_NAMES := ["fern", "tufts", "needles", "glow", "aurora"]
## A soft plant's trunk is hard all the same, up to this height above its foot.
const TRUNK := 0.5

## How a link is crossed. A link is LINK numbers in links: its kind, where it
## starts and ends (x, height, z each) and, for a bridge, the height of its deck
## at DECK places from one end to the other. It can be crossed both ways.
enum Link { BRIDGE, JUMP, CLIMB }
const DECK := 9
const LINK := 7 + DECK
## The furthest and highest jump, in metres.
const JUMP_FAR := 1.9
const JUMP_HIGH := 0.85
## Nobody jumps to or from a stretch smaller than this many cells (crates and
## ledges), and two jumps between the same stretches are this far apart.
const JUMP_ROOM := 60
const JUMPS_APART := 3.0
## A jump clears what stands between by going no higher than this over its ends.
const JUMP_OVER := 0.45
## Bridges off the board's fields, [from, to] on the ground: the two red ones over
## the blossom hills' stream (blossom_hills_garden.py, LANES_Y).
const BRIDGES := [
	[Vector2(-15.2, 10.0), Vector2(-13.0, 10.0)],
	[Vector2(-15.2, 14.0), Vector2(-13.0, 14.0)],
]
## Rope ladders, [foot, top]: up the cliff falls' lowest stack from the snowy
## ridge's side, up the jungle falls' tallest slab, and onto the terraces behind the
## cliff falls, which lead on to their east side. (One more goes up from the
## pirate cove's north walkway, _link_rafts.)
const LADDERS := [
	[Vector2(5.4, -8.0), Vector2(6.45, -8.0)],
	[Vector2(-1.7, 9.3), Vector2(-2.8, 9.3)],
	[Vector2(5.4, -20.4), Vector2(6.45, -20.4)],
]
## Where the pirate cove's walkways lead from its outer rafts, [field, spot]: the
## beaches west and south, and the pier.
const WALKWAYS := [[3, Vector2(7.7, -0.62)], [7, Vector2(12.62, 4.9)], [5, Vector2(18.9, 0.0)]]
## The north one ends at the foot of a cliff falls stack: [field, its end, the
## ladder's top].
const NORTH_WALKWAY := [1, Vector2(12.62, -5.5), Vector2(12.62, -6.5)]
## Ground nobody stands on for what is painted there: the holes cut in the snowy
## ridge's lake.
const HOLES := [Rect2(1.65, -20.95, 1.6, 1.45)]
## How far in from a raft's rim a walkway is stepped onto, in metres.
const RAFT_STEP := 0.35

var heights := PackedFloat32Array()
var stretches := PackedInt32Array()
## The same for open water: its surface at rest, and its stretches.
var water_heights := PackedFloat32Array()
var waters := PackedInt32Array()
## The links between stretches, LINK numbers each.
var links := PackedFloat32Array()


func load_baked(path: String = BAKED) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var baked := load(path) as XoriaBakedWalk
	if baked == null or baked.heights.size() != SIZE * SIZE:
		return false
	heights = baked.heights
	stretches = baked.stretches
	water_heights = baked.water_heights
	waters = baked.waters
	links = baked.links
	return true


func to_baked() -> XoriaBakedWalk:
	var baked := XoriaBakedWalk.new()
	baked.heights = heights
	baked.stretches = stretches
	baked.water_heights = water_heights
	baked.waters = waters
	baked.links = links
	return baked


static func cell_of(p: Vector2) -> int:
	var x := floori((p.x + HALF) / CELL)
	var z := floori((p.y + HALF) / CELL)
	if x < 0 or z < 0 or x >= SIZE or z >= SIZE:
		return -1
	return z * SIZE + x


static func middle(cell: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2((cell % SIZE + 0.5) * CELL - HALF, (cell / SIZE + 0.5) * CELL - HALF)


## Which stretch of ground a spot belongs to; 0 where nobody can stand.
func stretch_at(p: Vector2) -> int:
	var c := cell_of(p)
	return stretches[c] if c >= 0 else 0


## Which stretch of open water a spot belongs to; 0 where nothing can swim.
func water_at(p: Vector2) -> int:
	var c := cell_of(p)
	return waters[c] if c >= 0 and not waters.is_empty() else 0


## The water's surface at rest at a spot where there is water.
func water_height_at(p: Vector2) -> float:
	var c := cell_of(p)
	return water_heights[c] if c >= 0 and not waters.is_empty() else 0.0


## The ground's height at a spot a villager can stand on, smoothed between
## neighbouring cells so they don't climb in steps.
func height_at(p: Vector2) -> float:
	var here := cell_of(p)
	if here < 0 or stretches[here] == 0:
		return 0.0
	var gx := (p.x + HALF) / CELL - 0.5
	var gz := (p.y + HALF) / CELL - 0.5
	var x0 := floori(gx)
	var z0 := floori(gz)
	var sum := 0.0
	var weight := 0.0
	for dz in 2:
		for dx in 2:
			var x := x0 + dx
			var z := z0 + dz
			if x < 0 or z < 0 or x >= SIZE or z >= SIZE:
				continue
			var c := z * SIZE + x
			if stretches[c] != stretches[here]:
				continue
			var w := (1.0 - absf(gx - x)) * (1.0 - absf(gz - z))
			sum += heights[c] * w
			weight += w
	return sum / weight if weight > 0.001 else heights[here]


# --- Working it out -------------------------------------------------------------

## Works the map out from a world's painted lands (made with batch_props off,
## so every prop is there). Takes some seconds, which is why it's baked.
func build(world: XoriaWorld) -> void:
	var solid := PackedFloat32Array()
	solid.resize(FINE_SIZE * FINE_SIZE)
	solid.fill(NONE)
	var water := solid.duplicate()
	# The same with what gives underfoot, such as a rope bridge.
	var decks := solid.duplicate()
	var trunks := PackedVector2Array()
	var to_board := world.board.global_transform.affine_inverse()
	for mi: MeshInstance3D in world.lands.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := to_board * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var material := mi.get_active_material(s)
			var kind := kind_of(material)
			if kind == 0:
				if material and material.resource_name.contains("rope"):
					_add_surface(decks, mi.mesh, s, xf)
				elif material and material.resource_name.contains("bark"):
					_add_trunk(trunks, mi.mesh, s, xf)
				continue
			_add_surface(solid if kind == 1 else water, mi.mesh, s, xf)
	for at in solid.size():
		decks[at] = maxf(decks[at], solid[at])
	_judge(solid, water, trunks, world.fields)
	_link_up(decks, world.fields)


## The cells a soft plant's trunk stands in: where its bark is near its foot.
static func _add_trunk(into: PackedVector2Array, mesh: Mesh, surface: int, xf: Transform3D) -> void:
	var points: PackedVector3Array = xf * (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var foot := INF
	for p in points:
		foot = minf(foot, p.y)
	for p in points:
		if p.y < foot + TRUNK:
			into.append(Vector2(p.x, p.z))


const SOFT_KIND := 0
const HARD_KIND := 1
const WATER_KIND := 2


## 1 for something hard, 2 for water, 0 for what villagers walk through.
static func kind_of(material: Material) -> int:
	if material == null:
		return 0
	if material.resource_name.begins_with("water"):
		return 2
	for n in SOFT_NAMES:
		if material.resource_name.begins_with(n):
			return 0
	if material is ShaderMaterial and material.shader:
		var file: String = material.shader.resource_path.get_file().get_basename()
		if file in WATER:
			return 2
		if file in SOFT:
			return 0
	return 1


static func _add_surface(into: PackedFloat32Array, mesh: Mesh, surface: int, xf: Transform3D) -> void:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var index := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	else:
		index.resize(points.size())
		for i in points.size():
			index[i] = i
	var fine := CELL / FINE
	for i in range(0, index.size() - 2, 3):
		var a := points[index[i]]
		var b := points[index[i + 1]]
		var c := points[index[i + 2]]
		var area := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(area) < 1e-9:
			continue
		var x0 := maxi(ceili((minf(a.x, minf(b.x, c.x)) + HALF) / fine - 0.5), 0)
		var x1 := mini(floori((maxf(a.x, maxf(b.x, c.x)) + HALF) / fine - 0.5), FINE_SIZE - 1)
		var z0 := maxi(ceili((minf(a.z, minf(b.z, c.z)) + HALF) / fine - 0.5), 0)
		var z1 := mini(floori((maxf(a.z, maxf(b.z, c.z)) + HALF) / fine - 0.5), FINE_SIZE - 1)
		for z in range(z0, z1 + 1):
			var pz := (z + 0.5) * fine - HALF
			for x in range(x0, x1 + 1):
				var px := (x + 0.5) * fine - HALF
				var v := ((px - a.x) * (c.z - a.z) - (c.x - a.x) * (pz - a.z)) / area
				var w := ((b.x - a.x) * (pz - a.z) - (px - a.x) * (b.z - a.z)) / area
				if v < -0.001 or w < -0.001 or v + w > 1.001:
					continue
				var h := a.y + v * (b.y - a.y) + w * (c.y - a.y)
				var at := z * FINE_SIZE + x
				if h > into[at]:
					into[at] = h


func _judge(solid: PackedFloat32Array, water: PackedFloat32Array, trunks: PackedVector2Array,
		fields: XoriaFieldLayout) -> void:
	heights.resize(SIZE * SIZE)
	stretches.resize(SIZE * SIZE)
	stretches.fill(0)
	water_heights.resize(SIZE * SIZE)
	waters.resize(SIZE * SIZE)
	waters.fill(0)
	var open := PackedByteArray()
	open.resize(SIZE * SIZE)
	var open_water := PackedByteArray()
	open_water.resize(SIZE * SIZE)
	for cell in SIZE * SIZE:
		@warning_ignore("integer_division")
		var z := cell / SIZE
		var x := cell % SIZE
		var low := INF
		var high := -INF
		var sum := 0.0
		var wet := false
		var deep := 0
		var surface := 0.0
		for dz in FINE:
			for dx in FINE:
				var at := (z * FINE + dz) * FINE_SIZE + x * FINE + dx
				low = minf(low, solid[at])
				high = maxf(high, solid[at])
				sum += solid[at]
				wet = wet or water[at] > solid[at] - 0.02
				if water[at] > solid[at] + DEEP:
					deep += 1
					surface += water[at]
		heights[cell] = sum / (FINE * FINE)
		var spot := middle(cell)
		var on_board := on_the_board(spot)
		open[cell] = 1 if not wet and high - low <= ROUGH \
			and (spot.length() <= XoriaRoundIsland.RADIUS - RIM_ROOM if not on_board
				else absf(heights[cell] - _field_height(spot, fields)) <= OFF_FIELD) \
			and not _on_raft(spot, fields) else 0
		water_heights[cell] = surface / deep if deep > 0 else 0.0
		open_water[cell] = 1 if deep >= MOSTLY and on_board and not _on_raft(spot, fields, 0.05) else 0
	for p in trunks:
		var cell := cell_of(p)
		if cell >= 0:
			open[cell] = 0
	for hole: Rect2 in HOLES:
		for cell in SIZE * SIZE:
			if hole.has_point(middle(cell)):
				open[cell] = 0
	_part_steps(open, heights)
	_number_stretches(open, heights, stretches, SMALLEST, false)
	_number_stretches(open_water, water_heights, waters, SMALLEST_WATER, true)


## Closes the lower cell of two side by side that are too far apart in height to
## step between, so that whatever touches can be walked, which is all the way
## finder looks at.
static func _part_steps(open: PackedByteArray, tops: PackedFloat32Array) -> void:
	for c in SIZE * SIZE:
		if open[c] == 0:
			continue
		for step: int in [1, SIZE]:
			var n := c + step
			if n >= SIZE * SIZE or (step == 1 and n % SIZE == 0) or open[n] == 0:
				continue
			if absf(tops[n] - tops[c]) > STEP:
				open[n if tops[n] < tops[c] else c] = 0


## True for a spot on the 36 m board, false out in the outskirts.
static func on_the_board(p: Vector2) -> bool:
	return absf(p.x) <= G.HALF_BOARD and absf(p.y) <= G.HALF_BOARD


## The height of the field nearest to a spot.
static func _field_height(p: Vector2, fields: XoriaFieldLayout) -> float:
	var l := land_at(p)
	var best := INF
	var y := 0.0
	for f in 9:
		var o := fields.rest_pose(l * 9 + f).origin
		var d := p.distance_squared_to(Vector2(o.x, o.z))
		if d < best:
			best = d
			y = o.y
	return y


## Rafts rise and fall, so nobody is given a spot on one.
static func _on_raft(p: Vector2, fields: XoriaFieldLayout, room := 0.2) -> bool:
	var l := land_at(p)
	for f in 9:
		var mv := l * 9 + f
		if fields.swell(mv) > 0.0 and fields.contains(mv, Vector3(p.x, 0.0, p.y), room):
			return true
	return false


## The land a spot belongs to; the outskirts are the nearest land's.
static func land_at(p: Vector2) -> int:
	return clampi(floori((p.y + G.HALF_BOARD) / G.LAND_SIZE), 0, 2) * 3 \
		+ clampi(floori((p.x + G.HALF_BOARD) / G.LAND_SIZE), 0, 2)


## Gives each stretch of connected open cells a number of its own, inside one
## land each (by_land) or across them all.
static func _number_stretches(open: PackedByteArray, tops: PackedFloat32Array, into: PackedInt32Array,
		smallest: int, by_land: bool) -> void:
	var next := 1
	for start in SIZE * SIZE:
		if open[start] == 0:
			continue
		var land := land_at(middle(start))
		var found := PackedInt32Array([start])
		open[start] = 0
		var i := 0
		while i < found.size():
			var c := found[i]
			i += 1
			for step in [-1, 1, -SIZE, SIZE]:
				var n: int = c + step
				if n < 0 or n >= SIZE * SIZE or open[n] == 0 \
						or (absi(step) == 1 and absi(n % SIZE - c % SIZE) != 1) \
						or absf(tops[n] - tops[c]) > STEP or (by_land and land_at(middle(n)) != land):
					continue
				open[n] = 0
				found.append(n)
		if found.size() < smallest:
			continue
		for c in found:
			into[c] = next
		next += 1


# --- Links ----------------------------------------------------------------------

func link_count() -> int:
	@warning_ignore("integer_division")
	return links.size() / LINK


func link_kind(i: int) -> Link:
	return int(links[i * LINK]) as Link


## Where a link starts (end 0) or ends (end 1).
func link_end(i: int, end: int) -> Vector3:
	var at := i * LINK + 1 + end * 3
	return Vector3(links[at], links[at + 1], links[at + 2])


## The height of whoever is this far along a link, 0 to 1 from its start.
func link_height(i: int, t: float) -> float:
	var from := link_end(i, 0).y
	var to := link_end(i, 1).y
	match link_kind(i):
		Link.JUMP:
			return lerpf(from, to, t) + (JUMP_OVER + absf(to - from) * 0.3) * 4.0 * t * (1.0 - t)
		Link.CLIMB:
			return lerpf(from, to, t)
	var along := clampf(t, 0.0, 1.0) * (DECK - 1)
	var k := mini(floori(along), DECK - 2)
	return lerpf(links[i * LINK + 7 + k], links[i * LINK + 8 + k], along - k)


func _add_link(kind: Link, a: Vector3, b: Vector3, decks := PackedFloat32Array()) -> void:
	links.append_array([kind, a.x, a.y, a.z, b.x, b.y, b.z])
	for k in DECK:
		var t := float(k) / (DECK - 1)
		var y := lerpf(a.y, b.y, t)
		if not decks.is_empty() and k > 0 and k < DECK - 1:
			var on := _top_near(decks, Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), t))
			if on > NONE:
				y = on
		links.append(y)


## The top of what is under a spot, looking a plank's gap round it.
static func _top_near(tops: PackedFloat32Array, p: Vector2) -> float:
	var fine := CELL / FINE
	var x := floori((p.x + HALF) / fine)
	var z := floori((p.y + HALF) / fine)
	var top := NONE
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			top = maxf(top, tops[(z + dz) * FINE_SIZE + x + dx])
	return top


## Finds every link: bridges first, then ladders, then the jumps that are left.
func _link_up(decks: PackedFloat32Array, fields: XoriaFieldLayout) -> void:
	links.clear()
	for pair: Array in BRIDGES:
		_add_bridge(pair[0], pair[1], decks)
	for l in 9:
		match XoriaLandArt.LANDS[l]:
			"cliff_falls":
				_link_stacks(l, decks, fields)
			"pirate_cove":
				_link_rafts(l, decks, fields)
	for ladder: Array in LADDERS:
		var foot := _stand_near(ladder[0], 0.5)
		var top := _stand_near(ladder[1], 0.4)
		if foot != Vector2.INF and top != Vector2.INF:
			_add_link(Link.CLIMB, on_ground(foot), on_ground(top))
	_link_jumps(decks)


## A spot with its height on the ground there.
func on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, height_at(p), p.y)


func _add_bridge(from: Vector2, to: Vector2, decks: PackedFloat32Array) -> void:
	var a := _stand_near(from, 0.6)
	var b := _stand_near(to, 0.6)
	if a != Vector2.INF and b != Vector2.INF:
		_add_link(Link.BRIDGE, on_ground(a), on_ground(b), decks)


## The middle of the nearest cell to a spot that can be stood on, or INF.
func _stand_near(p: Vector2, reach: float) -> Vector2:
	var best := Vector2.INF
	var r := ceili(reach / CELL)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := middle(cell_of(p + Vector2(dx, dz) * CELL))
			if stretch_at(q) != 0 and q.distance_to(p) <= reach \
					and (best == Vector2.INF or q.distance_squared_to(p) < best.distance_squared_to(p)):
				best = q
	return best


## The cliff falls' rope bridges join the stacks of neighbouring fields.
func _link_stacks(l: int, decks: PackedFloat32Array, fields: XoriaFieldLayout) -> void:
	for f in 9:
		for by: int in [1, 3]:
			if (by == 1 and f % 3 == 2) or f + by > 8:
				continue
			var a := _flat(fields.rest_pose(l * 9 + f).origin)
			var b := _flat(fields.rest_pose(l * 9 + f + by).origin)
			var d := (b - a).normalized()
			_add_bridge(a + d * 1.6, b - d * 1.6, decks)


## The pirate cove's walkways: between neighbouring rafts, and from them to the
## beaches, the pier and, up a ladder, the cliff falls' lowest stacks.
func _link_rafts(l: int, decks: PackedFloat32Array, fields: XoriaFieldLayout) -> void:
	for f in 9:
		var a := fields.rest_pose(l * 9 + f).origin
		var reach := fields.reach(l * 9 + f) - RAFT_STEP
		for by: int in [1, 3]:
			if (by == 1 and f % 3 == 2) or f + by > 8:
				continue
			var b := fields.rest_pose(l * 9 + f + by).origin
			var other := fields.reach(l * 9 + f + by) - RAFT_STEP
			var d := (b - a).normalized()
			_add_link(Link.BRIDGE, a + d * reach, b - d * other, decks)
	for out: Array in WALKWAYS:
		var end := _stand_near(out[1], 0.8)
		if end != Vector2.INF:
			_add_link(Link.BRIDGE, _raft_rim(l * 9 + out[0], end, fields), on_ground(end), decks)
	var foot: Vector2 = NORTH_WALKWAY[1]
	var top := _stand_near(NORTH_WALKWAY[2], 0.5)
	if top != Vector2.INF:
		var from := _raft_rim(l * 9 + NORTH_WALKWAY[0], foot, fields)
		var end := Vector3(foot.x, _top_near(decks, foot), foot.y)
		_add_link(Link.BRIDGE, from, end, decks)
		_add_link(Link.CLIMB, end, on_ground(top))


## Where to step off a raft towards a spot.
static func _raft_rim(mv: int, toward: Vector2, fields: XoriaFieldLayout) -> Vector3:
	var o := fields.rest_pose(mv).origin
	var d := (toward - _flat(o)).normalized() * (fields.reach(mv) - RAFT_STEP)
	return o + Vector3(d.x, 0.0, d.y)


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Jumps between stretches that come close to each other, the easiest first.
func _link_jumps(decks: PackedFloat32Array) -> void:
	var sizes := {}
	for s in stretches:
		sizes[s] = sizes.get(s, 0) + 1
	var found := []
	var r := ceili(JUMP_FAR / CELL)
	for c in SIZE * SIZE:
		var here := stretches[c]
		if here == 0 or sizes[here] < JUMP_ROOM or not _at_an_edge(c) or _on_the_stacks(middle(c)):
			continue
		for dz in range(0, r + 1):
			for dx in range(-r, r + 1):
				var n := c + dz * SIZE + dx
				if (dz == 0 and dx <= 0) or n >= SIZE * SIZE or absi(n % SIZE - c % SIZE) > r:
					continue
				var there := stretches[n]
				if there == 0 or there == here or sizes[there] < JUMP_ROOM:
					continue
				var far := Vector2(dx, dz).length() * CELL
				var high := absf(heights[n] - heights[c])
				if far <= JUMP_FAR and high <= JUMP_HIGH:
					found.append([far + 1.5 * high, c, n])
	found.sort()
	var kept := {}
	# Those joined by a bridge or a ladder already have no need to jump.
	var joined := {}
	for i in link_count():
		joined[_pair(stretch_at(_flat(link_end(i, 0))), stretch_at(_flat(link_end(i, 1))))] = true
	for jump: Array in found:
		var a := middle(jump[1])
		var b := middle(jump[2])
		var pair := _pair(stretches[jump[1]], stretches[jump[2]])
		if joined.has(pair):
			continue
		var spots: Array = kept.get_or_add(pair, [])
		if spots.any(func(p: Vector2) -> bool: return p.distance_to(a) < JUMPS_APART) \
				or not _clear_jump(a, b, maxf(heights[jump[1]], heights[jump[2]]), decks):
			continue
		spots.append(a)
		_add_link(Link.JUMP, on_ground(a), on_ground(b))


## The cliff falls' stacks: their people keep to the bridges up there.
static func _on_the_stacks(p: Vector2) -> bool:
	return on_the_board(p) and XoriaLandArt.LANDS[land_at(p)] == "cliff_falls"


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func _at_an_edge(c: int) -> bool:
	for step: int in [-1, 1, -SIZE, SIZE]:
		var n := c + step
		if n < 0 or n >= SIZE * SIZE or stretches[n] != stretches[c]:
			return true
	return false


func _clear_jump(a: Vector2, b: Vector2, from_height: float, decks: PackedFloat32Array) -> bool:
	for k in range(1, 8):
		if _top_near(decks, a.lerp(b, k / 8.0)) > from_height + JUMP_OVER * 0.7:
			return false
	return true
