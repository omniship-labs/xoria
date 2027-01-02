class_name XoriaDroneRoom
extends Resource
## Where the drone has room to be: between the lands' solid things, not only
## over them. XoriaTerrainHeights keeps the highest point over each spot, so a
## bridge or the crown of a tree counts as solid down to the ground there; this
## also keeps every gap the drone fits through, so it can glide under a bridge,
## between the trunks below the branches, under a deck or through a gateway.
##
## Worked out ahead of time by tools/world/bake_terrain.gd from the lands' own
## triangles: what is solid, grown by the drone's own size, goes into small
## cells, and the air is filled from the sky down. What the sky's air can't reach
## (the inside of a house or a rock) counts as solid. So each spot has one or
## more free stretches of height for the middle of the drone, and the topmost
## goes up for ever. Everything is in board space, in metres.

const BAKED := "res://assets/art/drone_room.res"
## A cell's side, and the height of one level.
const CELL := 0.125
const LEVEL := 0.05
## The lowest level starts here; WORDS words of BITS levels each go up from it.
## Gaps are kept up to LID, and above it only the highest point counts.
const BOTTOM := -0.6
const BITS := 62
const WORDS := 4
const LEVELS := BITS * WORDS
const FULL := (1 << BITS) - 1
const LID := BOTTOM + LEVEL * LEVELS
const HALF := 24.0
const SIZE := 384
## How far the middle of the drone keeps from anything beside it, in metres:
## enough that the camera never looks into it. It fits through a gap twice as wide.
const BESIDE := 0.14
## And from anything under or over it.
const APART := 0.1
## Light, spray, loose grass and painted marks: the drone goes through them.
const SOFT: Array[String] = ["rainbow", "surf", "land_signals", "land_curtain", "ground_mist",
	"mist", "mist_spot", "mist_around", "light_shafts", "falling_water", "fall_spray", "meadow_sway", "koi"]
const SOFT_NAMES: Array[String] = ["glow", "aurora", "rainbow"]
## Plants and the like lower than this bend out of its way (metres).
const LOW_PLANT := 0.6
const PLANTS: Array[String] = ["land_sway", "jungle_sway", "bush_grow"]
const SKY := 1000.0
## A flight between lands goes under things that leave this much room, in metres:
## enough to rise over someone who stands there (XoriaPassers).
const ROOMY := 1.5
const SHUT := Vector2(1.0, -1.0)

## The lowest the middle of the drone can be with open sky above it, by cell.
@export var tops := PackedFloat32Array()
## The gaps further down: for each, its cell, and its lowest and highest height.
@export var gap_cells := PackedInt32Array()
@export var gap_lows := PackedFloat32Array()
@export var gap_highs := PackedFloat32Array()
## The lowest ground that a flight between lands can use, for each cell of the
## terrain heights (XoriaTerrainHeights): under whatever leaves it room enough.
@export var passes := PackedFloat32Array()

## Where each cell's gaps start in the lists, for the cells that have any.
var _gaps := {}
## While it is being worked out: solid levels (WORDS words a cell) and highest points.
var _words := PackedInt64Array()
var _peaks := PackedFloat32Array()


static func load_baked() -> XoriaDroneRoom:
	if not ResourceLoader.exists(BAKED):
		return null
	var room := load(BAKED) as XoriaDroneRoom
	if room and room.tops.size() == SIZE * SIZE:
		room._sort_gaps()
		return room
	return null


func _sort_gaps() -> void:
	_gaps.clear()
	for i in range(gap_cells.size() - 1, -1, -1):
		_gaps[gap_cells[i]] = i


static func cell_of(x: float, z: float) -> int:
	return clampi(floori((z + HALF) / CELL), 0, SIZE - 1) * SIZE + clampi(floori((x + HALF) / CELL), 0, SIZE - 1)


## The free stretch of height (lowest, highest) at a spot that holds y, or the
## one nearest to it.
func at(x: float, z: float, y: float) -> Vector2:
	var cell := cell_of(x, z)
	var best := Vector2(tops[cell], SKY)
	if y >= best.x or not _gaps.has(cell):
		return best
	var i: int = _gaps[cell]
	while i < gap_cells.size() and gap_cells[i] == cell:
		if y >= gap_lows[i] and y <= gap_highs[i]:
			return Vector2(gap_lows[i], gap_highs[i])
		if _off(y, gap_lows[i], gap_highs[i]) < _off(y, best.x, best.y):
			best = Vector2(gap_lows[i], gap_highs[i])
		i += 1
	return best


## The lowest free stretch at a spot that is at least so high.
func lowest(x: float, z: float, high: float) -> Vector2:
	var cell := cell_of(x, z)
	if _gaps.has(cell):
		var i: int = _gaps[cell]
		while i < gap_cells.size() and gap_cells[i] == cell:
			if gap_highs[i] - gap_lows[i] >= high:
				return Vector2(gap_lows[i], gap_highs[i])
			i += 1
	return Vector2(tops[cell], SKY)


## The stretch at a spot that the drone can go on into from the stretch `from`
## beside it: the one nearest to y of those that share some height with it.
## Nothing (x over y) if it has to go round.
func on_from(from: Vector2, x: float, z: float, y: float) -> Vector2:
	var cell := cell_of(x, z)
	var best := SHUT
	if tops[cell] <= from.y:
		best = Vector2(tops[cell], SKY)
		if y >= best.x:
			return best
	if not _gaps.has(cell):
		return best
	var i: int = _gaps[cell]
	while i < gap_cells.size() and gap_cells[i] == cell:
		if gap_lows[i] <= from.y and gap_highs[i] >= from.x:
			if best == SHUT or _off(y, gap_lows[i], gap_highs[i]) < _off(y, best.x, best.y):
				best = Vector2(gap_lows[i], gap_highs[i])
		i += 1
	return best


## How far a drone at p is from what is solid under it, over it or right beside it
## (within so many metres). Under 0 is inside something.
func gap_round(p: Vector3, aside: float) -> float:
	var here := at(p.x, p.z, p.y)
	var low := here.x
	var high := here.y
	for i in 8:
		var to := Vector2.RIGHT.rotated(TAU * i / 8.0) * aside
		var near := on_from(here, p.x + to.x, p.z + to.y, p.y)
		if near == SHUT:
			return -1.0
		low = maxf(low, near.x)
		high = minf(high, near.y)
	# So much all round is kept free already.
	return minf(p.y - low, high - p.y) + APART


static func _off(y: float, low: float, high: float) -> float:
	return maxf(maxf(low - y, y - high), 0.0)


# --- Working it out -------------------------------------------------------------

func begin() -> void:
	_words.resize(SIZE * SIZE * WORDS)
	_words.fill(0)
	_peaks.resize(SIZE * SIZE)
	_peaks.fill(0.0)


## Adds every solid mesh under a land. Before its props are batched.
func add_node(node: Node3D, board_inverse: Transform3D) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null:
			continue
		var xf := board_inverse * mi.global_transform
		var low := (xf * mi.get_aabb()).end.y < LOW_PLANT
		for s in mi.mesh.get_surface_count():
			if _is_soft(mi, s, low):
				continue
			add_surface(mi, s, board_inverse)


func add_surface(mi: MeshInstance3D, surface: int, board_inverse: Transform3D) -> void:
	var arrays := mi.mesh.surface_get_arrays(surface)
	var corners: PackedVector3Array = board_inverse * mi.global_transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var index := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array if arrays[Mesh.ARRAY_INDEX] != null \
		else PackedInt32Array(range(corners.size()))
	for i in range(0, index.size() - 2, 3):
		add_triangle(corners[index[i]], corners[index[i + 1]], corners[index[i + 2]])


static func _is_soft(mi: MeshInstance3D, surface: int, low: bool) -> bool:
	var look := mi.get_active_material(surface)
	if look == null:
		return false
	for soft in SOFT_NAMES:
		if look.resource_name.begins_with(soft) or String(mi.name).begins_with(soft):
			return true
	if look is ShaderMaterial and (look as ShaderMaterial).shader:
		var shader := (look as ShaderMaterial).shader.resource_path.get_file().get_basename()
		return shader in SOFT or (low and shader in PLANTS)
	return false


## Marks every cell a triangle passes through, at the heights it has there.
func add_triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	var low_y := minf(a.y, minf(b.y, c.y))
	var high_y := maxf(a.y, maxf(b.y, c.y))
	if high_y < BOTTOM:
		return
	# The cells whose middle is near enough to it.
	var x0 := maxi(ceili((minf(a.x, minf(b.x, c.x)) - BESIDE + HALF) / CELL - 0.5), 0)
	var x1 := mini(floori((maxf(a.x, maxf(b.x, c.x)) + BESIDE + HALF) / CELL - 0.5), SIZE - 1)
	var z0 := maxi(ceili((minf(a.z, minf(b.z, c.z)) - BESIDE + HALF) / CELL - 0.5), 0)
	var z1 := mini(floori((maxf(a.z, maxf(b.z, c.z)) + BESIDE + HALF) / CELL - 0.5), SIZE - 1)
	if x1 < x0 or z1 < z0:
		return
	if high_y - low_y < LEVEL and maxf(x1 - x0, z1 - z0) * CELL < BESIDE * 2.0 + CELL:
		# Most are smaller than a cell.
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				_fill(z * SIZE + x, low_y, high_y)
		return
	# How the triangle's plane rises along x and z, where it isn't upright.
	var n := (b - a).cross(c - a)
	var lies := absf(n.y) > 1e-7
	var rise := Vector2(-n.x / n.y, -n.z / n.y) if lies else Vector2.ZERO
	var give := (absf(rise.x) + absf(rise.y)) * BESIDE
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	var pc := Vector2(c.x, c.z)
	var turn := 1.0 if n.y < 0.0 else -1.0
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2((x + 0.5) * CELL - HALF, (z + 0.5) * CELL - HALF)
			if _outside(p, pa, pb, turn) or _outside(p, pb, pc, turn) or _outside(p, pc, pa, turn):
				continue
			if lies:
				var y := a.y + rise.x * (p.x - a.x) + rise.y * (p.y - a.z)
				_fill(z * SIZE + x, maxf(y - give, low_y), minf(y + give, high_y))
			else:
				_fill(z * SIZE + x, low_y, high_y)


## True when p lies further than BESIDE past a triangle's edge.
static func _outside(p: Vector2, from: Vector2, to: Vector2, turn: float) -> bool:
	var along := to - from
	return along.cross(p - from) * turn < -along.length() * BESIDE


func _fill(cell: int, low: float, high: float) -> void:
	_peaks[cell] = maxf(_peaks[cell], high)
	low -= APART
	high += APART
	if high < BOTTOM or low >= LID:
		return
	var i := clampi(floori((low - BOTTOM) / LEVEL), 0, LEVELS - 1)
	var j := clampi(ceili((high - BOTTOM) / LEVEL) - 1, i, LEVELS - 1)
	for word in range(i / BITS, j / BITS + 1):
		_words[cell * WORDS + word] |= _run(maxi(i - word * BITS, 0), mini(j - word * BITS, BITS - 1))


## Bits i to j set.
static func _run(i: int, j: int) -> int:
	return ((1 << (j - i + 1)) - 1) << i


## Fills the air in from the sky, and keeps the gaps it reaches.
func finish() -> void:
	tops.resize(SIZE * SIZE)
	# Every free stretch: its cell and its first and last level; those of one
	# cell follow each other, from the lowest up.
	var cells := PackedInt32Array()
	var froms := PackedInt32Array()
	var tos := PackedInt32Array()
	var starts := PackedInt32Array()
	starts.resize(SIZE * SIZE + 1)
	var open := PackedInt32Array()
	for z in SIZE:
		for x in SIZE:
			var cell := z * SIZE + x
			starts[cell] = cells.size()
			_words[cell * WORDS] |= _run(0, roundi((APART - BOTTOM) / LEVEL) - 1)  # not under the ground
			var peak := _peaks[cell]
			var k := 0
			while k < LEVELS:
				k = _next(cell, k, false)
				if k >= LEVELS:
					break
				var end := _next(cell, k, true)
				cells.append(cell)
				froms.append(k)
				tos.append(end - 1)
				k = end
			if cells.size() > starts[cell] and tos[-1] == LEVELS - 1 and peak < LID:
				tops[cell] = BOTTOM + froms[-1] * LEVEL
				open.append(cells.size() - 1)
			else:
				tops[cell] = maxf(peak, LID) + APART
	starts[SIZE * SIZE] = cells.size()
	# The air from the sky runs sideways into every stretch it shares a level with.
	var reached := PackedByteArray()
	reached.resize(cells.size())
	for s in open:
		reached[s] = 1
	while not open.is_empty():
		var s := open[-1]
		open.resize(open.size() - 1)
		var cell := cells[s]
		for step: int in [-1, 1, -SIZE, SIZE]:
			var next := cell + step
			if next < 0 or next >= SIZE * SIZE or (absi(step) == 1 and next / SIZE != cell / SIZE):
				continue
			for t in range(starts[next], starts[next + 1]):
				if reached[t] == 0 and froms[t] <= tos[s] and tos[t] >= froms[s]:
					reached[t] = 1
					open.append(t)
	gap_cells.clear()
	gap_lows.clear()
	gap_highs.clear()
	for s in cells.size():
		var low := BOTTOM + froms[s] * LEVEL
		if reached[s] == 1 and low < tops[cells[s]] - 0.001:
			gap_cells.append(cells[s])
			gap_lows.append(low)
			gap_highs.append(BOTTOM + (tos[s] + 1) * LEVEL)
	_words.clear()
	_peaks.clear()
	_sort_gaps()
	_find_passes()


func _find_passes() -> void:
	var size := int(HALF * 2.0 / XoriaTerrainHeights.CELL)
	var each := roundi(XoriaTerrainHeights.CELL / CELL)
	passes.resize(size * size)
	passes.fill(0.0)
	for z in SIZE:
		for x in SIZE:
			var low := lowest((x + 0.5) * CELL - HALF, (z + 0.5) * CELL - HALF, ROOMY).x - APART
			var at := (z / each) * size + x / each
			passes[at] = maxf(passes[at], low)


## The next level from k up that is solid (or free), or the lid.
func _next(cell: int, k: int, solid: bool) -> int:
	while k < LEVELS:
		var word := _words[cell * WORDS + k / BITS]
		if not solid:
			word = ~word & FULL
		var left := (word >> (k % BITS)) << (k % BITS)
		if left != 0:
			return (k / BITS) * BITS + _lowest_bit(left)
		k = (k / BITS + 1) * BITS
	return LEVELS


static func _lowest_bit(word: int) -> int:
	var k := 0
	for step: int in [32, 16, 8, 4, 2, 1]:
		if word & ((1 << step) - 1) == 0:
			word >>= step
			k += step
	return k
