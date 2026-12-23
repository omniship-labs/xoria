class_name XoriaPropFade
extends RefCounted
## Fades whatever stands between the play camera and the fields of the land in
## play (issue #188), on every painted land, so a tall tree such as Pine
## Wood's Old Pine never hides a field. The art stays where it is: a prop
## fades see-through while its view of the fields is in the way, and comes
## back when the view moves on.
##
## Everything here is in board space (metres, the board's own axes), the same
## space the camera rig's poses use, so it holds when a headset scales the board.

const M = preload("res://game/camera/camera_math.gd")

## Anything lower than this (grass, ferns, rocks, logs) never fades.
const MIN_HEIGHT := 0.8
## Ground-sized meshes (the land's ground, paths, a whole rim) never fade:
## a prop that may fade is narrower than this.
const MAX_WIDTH := 6.0
## How far from a field's centre a prop must stay clear, in metres: a mark is
## about 3 m across, so this keeps most of it in sight.
const CLEAR_RADIUS := 1.1
## How much of a faded prop is left: 0 is gone, 1 is solid.
const FADED := 0.25
## Most points kept per prop for the test.
const MAX_POINTS := 240

## One entry per prop: { node: GeometryInstance3D, points: PackedVector3Array
## (board space), centre: Vector3, corners: PackedVector3Array of its box }.
var props: Array[Dictionary] = []


## Collects the props of a land scene that could hide a field. board_inverse
## takes a node's global transform into board space.
func add_land(land_root: Node3D, board_inverse: Transform3D) -> void:
	for mi: MeshInstance3D in land_root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := board_inverse * mi.global_transform
		var box := xf * mi.get_aabb()
		if box.end.y - land_root.global_position.y < MIN_HEIGHT:
			continue
		if box.size.x > MAX_WIDTH or box.size.z > MAX_WIDTH:
			continue
		var points := _points(mi.mesh, xf)
		if points.is_empty():
			continue
		props.append({"node": mi, "points": points, "centre": box.get_center(),
			"corners": _corners(box)})


## The prop's points that stand clear of the ground, at most MAX_POINTS.
static func _points(mesh: Mesh, xf: Transform3D) -> PackedVector3Array:
	var all := PackedVector3Array()
	for s in mesh.get_surface_count():
		var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		all.append_array(verts)
	var step := maxi(1, all.size() / MAX_POINTS)
	var out := PackedVector3Array()
	for i in range(0, all.size(), step):
		out.append(xf * all[i])
	return out


## True when, seen from eye with this basis, the points hide any part of the
## clear circle round any of the field centres.
static func hides(points: PackedVector3Array, field_centres: Array[Vector3], eye: Vector3,
		basis: Basis) -> bool:
	return hides_spots(points, _spots(field_centres, eye, basis), eye, basis)


## The spots round the fields that must stay in sight, as the camera sees
## them: x and y on the picture, z how far in front of the camera.
static func _spots(field_centres: Array[Vector3], eye: Vector3, basis: Basis) -> PackedVector3Array:
	var to_cam := basis.inverse()
	var out := PackedVector3Array()
	for c in field_centres:
		for sample in _circle(c):
			var v := to_cam * (sample - eye)
			if v.z < 0.0:
				out.append(Vector3(v.x / -v.z, v.y / -v.z, -v.z))
	return out


static func _corners(box: AABB) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8:
		out.append(box.get_endpoint(i))
	return out


## True when the points hide any of the spots (see _spots). roughly: whether
## they might, from the box round them on the picture alone; it says yes when
## it can't tell, so it never rules out a prop that hides one.
static func hides_spots(points: PackedVector3Array, spots: PackedVector3Array, eye: Vector3,
		basis: Basis, roughly: bool = false) -> bool:
	# All points into camera space in one call.
	var seen := Transform3D(basis, eye).affine_inverse() * points
	var flat := PackedVector2Array()
	var nearest := INF
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for v in seen:
		if v.z > -0.05:
			if roughly:
				return true
			continue  # behind the camera
		var at := Vector2(v.x, v.y) / -v.z
		flat.append(at)
		low = low.min(at)
		high = high.max(at)
		nearest = minf(nearest, -v.z)
	if flat.size() < 3:
		return false
	# The outline is only worth drawing round a prop with a spot in its box.
	var hull := PackedVector2Array()
	for spot in spots:
		if spot.z <= nearest:
			continue  # the prop is behind this spot
		if spot.x < low.x or spot.x > high.x or spot.y < low.y or spot.y > high.y:
			continue
		if roughly:
			return true
		if hull.is_empty():
			hull = Geometry2D.convex_hull(flat)
		if Geometry2D.is_point_in_polygon(Vector2(spot.x, spot.y), hull):
			return true
	return false


## A field's centre and eight points round it at CLEAR_RADIUS.
static func _circle(c: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [c]
	for i in 8:
		var a := TAU * i / 8.0
		out.append(c + Vector3(cos(a), 0.0, sin(a)) * CLEAR_RADIUS)
	return out


## The props that hide a field from a camera pose (a rig pose dictionary:
## target, distance, pitch).
func in_the_way(field_centres: Array[Vector3], pose: Dictionary) -> Array[GeometryInstance3D]:
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
	var basis := M.pose_basis(pose["pitch"])
	var near_target: Vector3 = pose["target"]
	var out: Array[GeometryInstance3D] = []
	# The spots to keep clear are the same for every prop: work them out once.
	var spots := _spots(field_centres, eye, basis)
	for prop in props:
		var centre: Vector3 = prop["centre"]
		# Only props on or just beside the land can stand in the way.
		if Vector2(centre.x - near_target.x, centre.z - near_target.z).length() > 16.0:
			continue
		# Its box first, eight points in place of up to 240: most props are out.
		if not hides_spots(prop["corners"], spots, eye, basis, true):
			continue
		if hides_spots(prop["points"], spots, eye, basis):
			out.append(prop["node"])
	return out
