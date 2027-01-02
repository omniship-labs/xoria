class_name XoriaFieldLayout
extends RefCounted
## Where each of the 81 fields really is, in board space: its centre, height,
## tilt and shape (issues #185 and #203). A land need not keep to the 4 m
## grid: its field_0 to field_8 empties say where its fields are, at any spot
## inside the land, at any height, tilted, square or round (see
## docs/import-format.md). Grey placeholder lands keep the grid.
##
## Marks, picking, the field cursor and the win line all ask this layout, so a
## land that moves a field moves everything that belongs to it.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")

## Half the side of a square field: a 4 m square, as on the grid.
const SQUARE_HALF := 2.0
## A tap that meets no field's top still picks a field when it falls on the
## ground this close to the field's edge (a share of its size), so gaps between
## loosely placed fields are forgiving without stealing taps from neighbours.
const GROUND_SLACK := 0.35
## The share of a field's size its solid top fills (cliff falls' pillars are
## 3.6 m across on their 4 m fields).
const TOP_SHARE := 0.9

var _poses: Array[Transform3D] = []
## 0 for a square field, otherwise the radius of a round one, in metres.
var _radii := PackedFloat32Array()
## How high each field rides the swell, in metres (0 for fields on land).
var _swell := PackedFloat32Array()
## The swell's clock, in seconds; the world advances it (issue #55).
var swell_time := 0.0
## How far something has tipped each raft on top of the swell, along x and z (the
## drone's wind, XoriaDroneTouch). Taps, marks and people follow it too.
var tips := PackedVector2Array()


func _init() -> void:
	tips.resize(81)
	_poses.resize(81)
	_radii.resize(81)
	_swell.resize(81)
	for land in 9:
		reset_land(land)


## Puts a land's fields back on the grid, flat and square.
func reset_land(land: int) -> void:
	for field in 9:
		var mv := R.move_of(land, field)
		_poses[mv] = Transform3D(Basis(), G.field_center(mv))
		_radii[mv] = 0.0
		_swell[mv] = 0.0


## Sets one field: its pose in board space (origin at the middle of its top,
## the basis's Y axis its up) and its radius (0 for a 4 m square).
func set_field(move: int, pose: Transform3D, radius: float = 0.0) -> void:
	_poses[move] = Transform3D(pose.basis.orthonormalized(), pose.origin)
	_radii[move] = maxf(radius, 0.0)


## Reads a land's fields from its scene: the field_N empties and their glTF
## extras. land_to_board is where the land's root sits in board space. A field
## with no empty stays on the grid.
func read_land(land: int, node: Node3D, land_to_board: Transform3D) -> void:
	reset_land(land)
	for field in 9:
		# A field's empty sits under the land's root, or under its raft.
		var marker := node.get_node_or_null("field_%d" % field) as Node3D
		if marker == null:
			marker = node.find_child("field_%d" % field, true, false) as Node3D
		if marker == null:
			continue
		var local := relative_transform(marker, node)
		var extras: Dictionary = marker.get_meta("extras", {})
		var origin := local.origin
		if extras.has("field_height"):
			origin.y = float(extras["field_height"])
		origin += offset_of(extras.get("field_offset", null))
		var pose := land_to_board * Transform3D(local.basis, origin)
		var mv := R.move_of(land, field)
		set_field(mv, pose, float(extras.get("field_radius", 0.0)))
		# A field on a raft rides the swell; field_swell sets how high (0 holds it still).
		var on_raft := marker.get_parent() != node and String(marker.get_parent().name).begins_with("raft_")
		var amp := XoriaSwell.RAFT_AMPLITUDE if on_raft else 0.0
		_swell[mv] = maxf(float(extras.get("field_swell", amp)), 0.0)


## A field_offset extra in Blender's axes, [east, north] or [east, north, up]
## in metres, as Godot axes.
static func offset_of(v: Variant) -> Vector3:
	if not (v is Array or v is PackedFloat32Array or v is PackedFloat64Array):
		return Vector3.ZERO
	var a: Array = Array(v)
	var east := float(a[0]) if a.size() > 0 else 0.0
	var north := float(a[1]) if a.size() > 1 else 0.0
	var up := float(a[2]) if a.size() > 2 else 0.0
	return Vector3(east, up, -north)


## A node's transform relative to one of its ancestors (works outside the tree).
static func relative_transform(node: Node3D, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != ancestor:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Where a field is now: its resting pose, moved by the swell if it rides it.
func pose(move: int) -> Transform3D:
	if _swell[move] > 0.0:
		var at := _poses[move].origin
		var rides := XoriaSwell.motion(at, swell_time, _swell[move])
		if tips[move] != Vector2.ZERO:
			var tip := Basis(Quaternion(Vector3.UP, Vector3(tips[move].x, 1.0, tips[move].y).normalized()))
			rides = rides * Transform3D(tip, at - tip * at)
		return rides * _poses[move]
	return _poses[move]


## Where a field rests, without the swell.
func rest_pose(move: int) -> Transform3D:
	return _poses[move]


## How high a field rides the swell, in metres (0 when it stays still).
func swell(move: int) -> float:
	return _swell[move]


func set_swell(move: int, amplitude: float) -> void:
	_swell[move] = maxf(amplitude, 0.0)


## True when any field rides the swell.
func has_swell() -> bool:
	for a in _swell:
		if a > 0.0:
			return true
	return false


## The middle of a field's top now, in board space.
func center(move: int) -> Vector3:
	return pose(move).origin


## 0 for a square field, else its radius in metres.
func radius(move: int) -> float:
	return _radii[move]


func is_round(move: int) -> bool:
	return _radii[move] > 0.0


## How far a field reaches from its middle in its own plane: the radius of a
## round field, half the side of a square one.
func reach(move: int) -> float:
	return _radii[move] if _radii[move] > 0.0 else SQUARE_HALF


## The centres of a land's nine fields.
func centres(land: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for field in 9:
		out.append(center(R.move_of(land, field)))
	return out


## The height of a land's highest field top.
func land_top(land: int) -> float:
	var top := -INF
	for field in 9:
		top = maxf(top, center(R.move_of(land, field)).y)
	return top


## The slope of a land's field tops as a whole: the plane that best fits the
## nine tops, its origin over the middle of the land and its Y axis the plane's
## up. Level for a flat land; cliff falls' stacks step down toward the south.
func land_plane(land: int) -> Transform3D:
	var mid := Vector3.ZERO
	for field in 9:
		mid += rest_pose(R.move_of(land, field)).origin / 9.0
	# Least squares for y = mid.y + a (x - mid.x) + b (z - mid.z).
	var xx := 0.0
	var xz := 0.0
	var zz := 0.0
	var xy := 0.0
	var zy := 0.0
	for field in 9:
		var d := rest_pose(R.move_of(land, field)).origin - mid
		xx += d.x * d.x
		xz += d.x * d.z
		zz += d.z * d.z
		xy += d.x * d.y
		zy += d.z * d.y
	var det := xx * zz - xz * xz
	var a := (xy * zz - zy * xz) / det
	var b := (zy * xx - xy * xz) / det
	var at := G.land_center(land)
	at.y = mid.y + a * (at.x - mid.x) + b * (at.z - mid.z)
	return Transform3D(Basis(Quaternion(Vector3.UP, Vector3(-a, 1.0, -b).normalized())), at)


## Where a mark as wide as the land rests: leaning with the land's slope, and
## just high enough that no field top under it (from hole to reach_out metres
## from the middle) comes up through it. A thick mark may bed into the tallest
## tops by a share of that height, so it sits on the land, not over it.
func great_pose(land: int, reach_out: float, hole: float = 0.0, bed: float = 0.0) -> Transform3D:
	var plane := land_plane(land)
	var up := plane.basis.y
	var lift := 0.0
	for field in 9:
		var mv := R.move_of(land, field)
		var top := rest_pose(mv)
		var r := reach(mv) * TOP_SHARE
		for i in range(-4, 5):
			for j in range(-4, 5):
				var off := top * Vector3(i * r * 0.25, 0.0, j * r * 0.25) - plane.origin
				var out := Vector2(off.x, off.z).length()
				if out >= hole and out <= reach_out:
					# How far above the plane the spot is, straight up.
					lift = maxf(lift, up.dot(off) / up.y)
	plane.origin.y += lift * (1.0 - bed)
	return plane


## Whether a point lies on a field's footprint, measured in the field's own
## plane (its height off that plane does not count), with extra room scaled
## by grow (0 is the exact edge).
func contains(move: int, p: Vector3, grow: float = 0.0) -> bool:
	var local := pose(move).affine_inverse() * p
	var r := reach(move) * (1.0 + grow)
	if is_round(move):
		return Vector2(local.x, local.z).length() <= r
	return absf(local.x) <= r and absf(local.z) <= r


## The field a board-space ray meets first, on its own top, or -1. When the
## ray meets no field's top, the point where it meets the ground (y = 0) picks
## the field whose footprint, seen from above, holds it, or lies within a
## little slack of it.
func pick_ray(origin: Vector3, direction: Vector3) -> int:
	var best := -1
	var best_t := INF
	for mv in 81:
		var p := pose(mv)
		var n := p.basis.y
		var denom := n.dot(direction)
		if absf(denom) < 0.000001:
			continue
		var t := n.dot(p.origin - origin) / denom
		if t < 0.0 or t >= best_t:
			continue
		if contains(mv, origin + direction * t):
			best = mv
			best_t = t
	if best >= 0:
		return best
	if absf(direction.y) < 0.000001:
		return -1
	var tg := -origin.y / direction.y
	if tg < 0.0:
		return -1
	return pick_ground(origin + direction * tg)


## The field under a ground point, seen from above (heights and tilts set
## aside), or -1. The nearest field wins where slack makes two overlap.
func pick_ground(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	for mv in 81:
		var c := center(mv)
		var d := Vector2(p.x - c.x, p.z - c.z)
		var r := reach(mv) * (1.0 + GROUND_SLACK)
		var inside := d.length() <= r if is_round(mv) else (absf(d.x) <= r and absf(d.y) <= r)
		if inside and d.length() < best_d:
			best = mv
			best_d = d.length()
	return best
