class_name XoriaTerrainHeights
extends RefCounted
## How tall the world stands at each point of the board, so the drone flies
## over the painted lands instead of through them (issue #16 follow-up: the
## flights were tuned on flat grey placeholders). A grid of cells over the
## board and a margin round it; each cell keeps the highest point of any
## triangle over it. Built once when the lands load, read during flights.
##
## Everything is in board space (metres, the board's own axes), like the
## camera rig's poses, so it holds when a headset scales the board.

## The grid covers the board and this much round it (the snowy ridge's rim
## and the other scenery just past the edge).
const MARGIN := 6.0
## One cell's side, in metres.
const CELL := 0.5
## Meshes lower than this never get in the drone's way.
const MIN_TOP := 0.6
## From here out the outermost cells also hold whatever stands beyond the grid,
## so Explore reads the island's outer shape instead (XoriaRimShape).
const EDGE := 18.0 + MARGIN - CELL

var half := 18.0 + MARGIN
var size := int(ceil(2.0 * half / CELL))
var heights := PackedFloat32Array()
## Finds the ways between things (route), made when first asked for.
var _ways: AStarGrid2D
## The gaps between things, when flights may go under them (XoriaDroneRoom).
var room: XoriaDroneRoom:
	set(v):
		room = v
		_ways = null


func _init() -> void:
	heights.resize(size * size)
	heights.fill(0.0)


## Adds every triangle of a mesh, placed by xf (its transform in board space).
func add_mesh(mesh: Mesh, xf: Transform3D) -> void:
	if mesh == null:
		return
	add_faces(mesh.get_faces(), xf)


## Adds triangles, three points each, placed by xf.
func add_faces(faces: PackedVector3Array, xf: Transform3D) -> void:
	_ways = null
	for i in range(0, faces.size() - 2, 3):
		var a := xf * faces[i]
		var b := xf * faces[i + 1]
		var c := xf * faces[i + 2]
		var top := maxf(a.y, maxf(b.y, c.y))
		if top <= 0.0:
			continue
		var x0 := _index(minf(a.x, minf(b.x, c.x)))
		var x1 := _index(maxf(a.x, maxf(b.x, c.x)))
		var z0 := _index(minf(a.z, minf(b.z, c.z)))
		var z1 := _index(maxf(a.z, maxf(b.z, c.z)))
		for gz in range(z0, z1 + 1):
			var row := gz * size
			for gx in range(x0, x1 + 1):
				if top > heights[row + gx]:
					heights[row + gx] = top


## Adds every mesh under a node (a land scene), whatever its depth. Low
## meshes (grass, paths, flat ground) are left out: the drone flies above them.
func add_node(node: Node3D, board_inverse: Transform3D) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null:
			continue
		var xf := board_inverse * mi.global_transform
		if (xf * mi.get_aabb()).end.y < MIN_TOP:
			continue
		add_mesh(mi.mesh, xf)


func _index(v: float) -> int:
	return clampi(floori((v + half) / CELL), 0, size - 1)


## The highest point over a spot of the board, in metres (0 off the grid).
func height_at(x: float, z: float) -> float:
	if absf(x) >= half or absf(z) >= half:
		return 0.0
	return heights[_index(z) * size + _index(x)]


## The highest point within radius of a spot (a square of that half-side).
func highest_near(x: float, z: float, radius: float) -> float:
	var best := 0.0
	for gz in range(_index(z - radius), _index(z + radius) + 1):
		var row := gz * size
		for gx in range(_index(x - radius), _index(x + radius) + 1):
			best = maxf(best, heights[row + gx])
	return best


## Going over a metre of height is worth this many times the way round it.
const WAY_CLIMB := 0.35
## Things lower than this don't matter to the way (metres).
const WAY_FLAT := 0.3
## Past the lands' edge lies only the rim: every metre there counts this much more.
const WAY_RIM := 0.6
const WAY_EDGE := 18.5


## A way over the ground from one spot to another that keeps to the low places:
## between houses, along lanes and streams, round tall things, unless the way
## round is far longer than the hop over.
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	if _ways == null:
		find_ways()
	var out := _ways.get_point_path(
		Vector2i(_index(from.x), _index(from.y)), Vector2i(_index(to.x), _index(to.y)))
	if out.size() < 2:
		return PackedVector2Array([from, to])
	out[0] = from
	out[out.size() - 1] = to
	var costs := PackedFloat32Array([0.0])
	for i in range(1, out.size()):
		costs.append(costs[i - 1] + _straight_cost(out[i - 1], out[i]))
	var way := PackedVector2Array([from])
	_straighten(out, costs, 0, out.size() - 1, way)
	return way


## Adds the way from point i to point j to `way`: straight where that costs no
## more than the steps from cell to cell, else in two halves.
func _straighten(steps: PackedVector2Array, costs: PackedFloat32Array, i: int, j: int,
		way: PackedVector2Array) -> void:
	if j - i < 2 or _straight_cost(steps[i], steps[j]) <= costs[j] - costs[i] + 0.01:
		way.append(steps[j])
		return
	var mid := (i + j) / 2
	_straighten(steps, costs, i, mid, way)
	_straighten(steps, costs, mid, j, way)


## What it costs to fly straight from a to b, in metres of flat ground.
func _straight_cost(a: Vector2, b: Vector2) -> float:
	var n := maxi(1, ceili(a.distance_to(b) / CELL))
	var sum := 0.0
	for k in n:
		var at := a.lerp(b, (k + 0.5) / n)
		sum += _ways.get_point_weight_scale(Vector2i(_index(at.x), _index(at.y)))
	return sum * a.distance_to(b) / n


## Works out where the low places are. Done by the first route otherwise.
func find_ways() -> void:
	_ways = AStarGrid2D.new()
	_ways.region = Rect2i(0, 0, size, size)
	_ways.cell_size = Vector2.ONE * CELL
	_ways.offset = Vector2.ONE * (CELL * 0.5 - half)
	_ways.update()
	for z in size:
		for x in size:
			var spot := _ways.get_point_position(Vector2i(x, z))
			var weight := 1.0 + WAY_CLIMB * maxf(_way_height(x, z) - WAY_FLAT, 0.0)
			if maxf(absf(spot.x), absf(spot.y)) > WAY_EDGE:
				weight += WAY_RIM
			_ways.set_point_weight_scale(Vector2i(x, z), weight)


## How high a way has to go at a cell and those round it, under things where
## there is room.
func _way_height(x: int, z: int) -> float:
	var over := room.passes if room and room.passes.size() == heights.size() else heights
	var best := 0.0
	for gz in range(maxi(z - 1, 0), mini(z + 1, size - 1) + 1):
		for gx in range(maxi(x - 1, 0), mini(x + 1, size - 1) + 1):
			best = maxf(best, over[gz * size + gx])
	return best


## Takes the heights from a map baked ahead of time (tools/world/bake_terrain.gd),
## so the game needn't walk every triangle of every land at launch. False if
## there is no baked map or it was made for another grid.
func load_baked(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var baked := load(path) as XoriaBakedHeights
	if baked == null or baked.size != size or baked.heights.size() != size * size:
		return false
	heights = baked.heights.duplicate()
	_ways = null
	return true


## The heights as a resource to save (tools/world/bake_terrain.gd).
func to_baked() -> XoriaBakedHeights:
	var baked := XoriaBakedHeights.new()
	baked.size = size
	baked.heights = heights.duplicate()
	return baked
