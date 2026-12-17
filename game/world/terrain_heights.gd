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

var half := 18.0 + MARGIN
var size := int(ceil(2.0 * half / CELL))
var heights := PackedFloat32Array()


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
	return true


## The heights as a resource to save (tools/world/bake_terrain.gd).
func to_baked() -> XoriaBakedHeights:
	var baked := XoriaBakedHeights.new()
	baked.size = size
	baked.heights = heights.duplicate()
	return baked
