class_name XoriaRimShape
extends Resource
## The shape of the island where the height map (XoriaTerrainHeights) ends:
## how tall the outer ring stands, where the ground stops, and how far out the
## rock stands at every depth below. Explore's drone reads it to fly out past
## the rim and down beside the cliffs without ever entering them.
##
## Worked out ahead of time by tools/world/bake_terrain.gd, from the same art
## the game draws; a test checks it still matches.

const BAKED := "res://assets/art/rim_shape.res"
## The tops' grid reaches this far from the middle, in metres.
const HALF := 34.0
const CELL := 0.5
const SIZE := int(2.0 * HALF / CELL)
## The rock is measured in this many directions round the middle...
const WAYS := 360
## ...and in rows this tall, from the ground down to where the drone stops.
const ROW := 0.5
const LOWEST := -18.0
const ROWS := int(-LOWEST / ROW) + 1
## Everything above this counts as the island's edge, not as its cliffs.
const EDGE_FROM := -0.5
## Under the edge the way out to it widens at this many metres for every metre
## down, so a drone rising beside the cliffs is led round the overhang.
const LEAN := 1.5
## Water, falling sand, mist and boats are not in the drone's way.
const SOFT: Array[String] = ["spill_", "sea_fall", "ocean", "stream", "ship_", "fill__ocean"]

@export var tops := PackedFloat32Array()
## How far out the ground reaches, in each direction.
@export var edge := PackedFloat32Array()
## How far out the rock stands: WAYS values for each row, from the top down.
@export var rock := PackedFloat32Array()


func _init() -> void:
	# A resource read from disk gets its own values right after this.
	tops.resize(SIZE * SIZE)
	edge.resize(WAYS)
	rock.resize(WAYS * ROWS)


## The highest thing over a spot of the outer ring, in metres.
func top_at(x: float, z: float) -> float:
	return tops[_cell(z) * SIZE + _cell(x)]


## The highest thing within radius of a spot (a square of that half-side).
func highest_near(x: float, z: float, radius: float) -> float:
	var best := 0.0
	for gz in range(_cell(z - radius), _cell(z + radius) + 1):
		for gx in range(_cell(x - radius), _cell(x + radius) + 1):
			best = maxf(best, tops[gz * SIZE + gx])
	return best


## How far out the ground reaches in the direction of a spot, in metres.
func edge_at(x: float, z: float) -> float:
	return _between(edge, 0, _way(x, z))


## True where there is only air under a spot, all the way down.
func open_air(x: float, z: float) -> bool:
	return Vector2(x, z).length() > edge_at(x, z)


## How far from the middle a drone at this spot, at height y below the ground,
## has to stay to be outside the rock.
func rock_at(x: float, z: float, y: float) -> float:
	var row := clampf(-y / ROW, 0.0, ROWS - 1.0)
	var above := int(row)
	var way := _way(x, z)
	return lerpf(_between(rock, above * WAYS, way),
		_between(rock, mini(above + 1, ROWS - 1) * WAYS, way), row - above)


## Takes in every mesh under a node, placed in board space.
func add_node(node: Node3D, board_inverse: Transform3D) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or _is_soft(mi.name):
			continue
		var xf := board_inverse * mi.global_transform
		var box := xf * mi.get_aabb()
		if maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z)) < 15.0 \
				and box.position.y > EDGE_FROM:
			continue
		add_faces(mi.mesh.get_faces(), xf)


## Takes in triangles, three points each, placed by xf.
func add_faces(faces: PackedVector3Array, xf: Transform3D) -> void:
	for i in range(0, faces.size() - 2, 3):
		var a := xf * faces[i]
		var ab := xf * faces[i + 1] - a
		var ac := xf * faces[i + 2] - a
		var longest := maxf(maxf(ab.length(), ac.length()), (ab - ac).length())
		var n := maxi(1, ceili(longest / (ROW * 0.6)))
		for u in n + 1:
			for v in n + 1 - u:
				_add_point(a + ab * (float(u) / n) + ac * (float(v) / n))


func _add_point(p: Vector3) -> void:
	var out := Vector2(p.x, p.z).length()
	var way := posmod(roundi(_way(p.x, p.z)), WAYS)
	if p.y > EDGE_FROM:
		edge[way] = maxf(edge[way], out)
		var cell := _cell(p.z) * SIZE + _cell(p.x)
		tops[cell] = maxf(tops[cell], p.y)
	if p.y < ROW and p.y > LOWEST - ROW:
		var row := clampi(roundi(-p.y / ROW), 0, ROWS - 1)
		rock[row * WAYS + way] = maxf(rock[row * WAYS + way], out)


## Call once everything is in: closes the gaps between neighbouring directions
## and rows, and widens the way up to the edge.
func finish() -> void:
	edge = _widest(edge, 1)
	rock = _widest(rock, ROWS)
	for way in WAYS:
		for row in ROWS:
			rock[row * WAYS + way] = maxf(rock[row * WAYS + way], edge[way] - LEAN * ROW * row)


static func _widest(from: PackedFloat32Array, rows: int) -> PackedFloat32Array:
	var out := from.duplicate()
	for row in rows:
		for way in WAYS:
			var best := 0.0
			for r in range(maxi(row - 1, 0), mini(row + 1, rows - 1) + 1):
				for w in range(way - 1, way + 2):
					best = maxf(best, from[r * WAYS + posmod(w, WAYS)])
			out[row * WAYS + way] = best
	return out


static func _is_soft(name: String) -> bool:
	return SOFT.any(func(start: String) -> bool: return name.begins_with(start))


static func _cell(v: float) -> int:
	return clampi(floori((v + HALF) / CELL), 0, SIZE - 1)


static func _way(x: float, z: float) -> float:
	return fposmod(atan2(z, x) / TAU, 1.0) * WAYS


static func _between(values: PackedFloat32Array, from: int, way: float) -> float:
	var a := int(way)
	return lerpf(values[from + a % WAYS], values[from + (a + 1) % WAYS], way - a)
