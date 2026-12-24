class_name XoriaWalkMap
extends RefCounted
## Where a villager can stand on the painted lands, and how high the ground
## is there (issue #54). The terrain height map (XoriaTerrainHeights) can't
## say: it keeps the top of everything, plants and roofs included, so it finds
## nowhere to stand on cliff falls, whose fields are all metres up.
##
## A grid of cells over the board. A cell can be stood on when its ground is
## solid and level, nothing hard sticks up in it, no water covers it and it
## lies about as high as the nearest field. Cells a villager can step between
## share a stretch number, so nobody sets off for a spot they can't reach.
##
## It also says where there is open water and how high its surface lies, for the
## animals that swim (XoriaAnimals), in stretches of the same kind.
##
## Everything is in board space (metres). Baked by tools/world/bake_walk.gd.

const G = preload("res://game/world/board_geometry.gd")

const BAKED := "res://assets/art/walk_map.res"
## One cell's side, in metres, and how many a land and the board have.
const CELL := 0.25
const LAND_CELLS := 48
const SIZE := LAND_CELLS * 3
const HALF := SIZE * CELL * 0.5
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

var heights := PackedFloat32Array()
var stretches := PackedInt32Array()
## The same for open water: its surface at rest, and its stretches.
var water_heights := PackedFloat32Array()
var waters := PackedInt32Array()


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
	return true


func to_baked() -> XoriaBakedWalk:
	var baked := XoriaBakedWalk.new()
	baked.heights = heights
	baked.stretches = stretches
	baked.water_heights = water_heights
	baked.waters = waters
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
	var to_board := world.board.global_transform.affine_inverse()
	for mi: MeshInstance3D in world.lands.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var xf := to_board * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var kind := _kind(mi.get_active_material(s))
			if kind == 0:
				continue
			_add_surface(solid if kind == 1 else water, mi.mesh, s, xf)
	_judge(solid, water, world.fields)


## 1 for something hard, 2 for water, 0 for what villagers walk through.
static func _kind(material: Material) -> int:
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


func _judge(solid: PackedFloat32Array, water: PackedFloat32Array, fields: XoriaFieldLayout) -> void:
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
		open[cell] = 1 if not wet and high - low <= ROUGH \
			and absf(heights[cell] - _field_height(spot, fields)) <= OFF_FIELD \
			and not _on_raft(spot, fields) else 0
		water_heights[cell] = surface / deep if deep > 0 else 0.0
		open_water[cell] = 1 if deep >= MOSTLY and not _on_raft(spot, fields, 0.05) else 0
	_number_stretches(open, heights, stretches, SMALLEST)
	_number_stretches(open_water, water_heights, waters, SMALLEST_WATER)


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


static func land_at(p: Vector2) -> int:
	return clampi(floori((p.y + HALF) / G.LAND_SIZE), 0, 2) * 3 \
		+ clampi(floori((p.x + HALF) / G.LAND_SIZE), 0, 2)


## Gives each stretch of connected open cells a number of its own. A stretch
## never crosses into another land, since villagers don't either.
static func _number_stretches(open: PackedByteArray, tops: PackedFloat32Array, into: PackedInt32Array,
		smallest: int) -> void:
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
						or absf(tops[n] - tops[c]) > STEP or land_at(middle(n)) != land:
					continue
				open[n] = 0
				found.append(n)
		if found.size() < smallest:
			continue
		for c in found:
			into[c] = next
		next += 1
