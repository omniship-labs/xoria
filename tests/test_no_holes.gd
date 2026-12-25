extends GutTest
## Nothing on the island can be looked through (decision, 25 Dec). The game
## draws a triangle from its front only, so an open edge in the ground or a prop
## with no inside shows the sky. art/island/scripts/island_seams.py and
## art/tools/give_backs.py close them: run them after a land is rebuilt.

## Lines of sight that once met a hole: where from, then which way, in the
## board's space.
const RAYS := "res://tests/data/hole_rays.txt"
## Two triangles this close, facing opposite ways, are one with a back to it.
const SAME := 0.01
## Metres between the looks straight down, and how far out they go.
const STEP := 0.25
const EDGE := 28.0
const UPRIGHT := 0.3
## Blades, ropes and spray: thin things, which hide nothing to begin with.
const THIN := ["fern", "needles", "meadow", "fall", "tufts", "bush", "rainbow", "foam", "surf", "koi",
	"cliff_green", "rope", "cord", "figure"]

var _mesh := TriangleMesh.new()
var _faces := PackedVector3Array()
## Only what faces the sky, to look straight down on.
var _up := TriangleMesh.new()
var _up_faces := PackedVector3Array()
## Each triangle's middle, to a list of the ways the triangles there face.
var _ways := {}


func before_all() -> void:
	var world := (load("res://game/world/world.tscn") as PackedScene).instantiate() as XoriaWorld
	world.batch_props = false
	world.detail_range = false
	add_child(world)
	await wait_process_frames(2)
	var board := world.board.global_transform.affine_inverse()
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if node.mesh != null and node.is_visible_in_tree():
			_add(node, board * node.global_transform)
	_mesh.create_from_faces(_faces)
	_up.create_from_faces(_up_faces)
	world.free()


func test_no_line_of_sight_meets_a_hole() -> void:
	var through := PackedStringArray()
	var lines := FileAccess.get_file_as_string(RAYS).split("\n", false)
	for line in lines:
		var v := line.split_floats(" ")
		var from := Vector3(v[0], v[1], v[2])
		if not _closed(from, Vector3(v[3], v[4], v[5])):
			through.append(line)
	assert_gt(lines.size(), 500, "the lines of sight are there")
	assert_eq(through.size(), 0, "these see through: %s" % "; ".join(through.slice(0, 5)))


func test_the_ground_is_closed_all_over() -> void:
	var open := PackedStringArray()
	var half := int(EDGE / STEP)
	for i in range(-half, half + 1):
		for j in range(-half, half + 1):
			var at := Vector2(i, j) * STEP + Vector2(0.013, 0.007)  # off the lands' seams
			if at.length() < EDGE and not _covered(Vector3(at.x, 40.0, at.y)):
				open.append(str(at))
	assert_eq(open.size(), 0, "open from above at %s" % ", ".join(open.slice(0, 8)))


## Whether a look from there meets the front of something.
func _closed(from: Vector3, way: Vector3) -> bool:
	var hit := _mesh.intersect_ray(from, way.normalized())
	if hit.is_empty():
		return false
	var first: int = hit.face_index
	for facing: Vector3 in _ways[_middle(first)]:
		if facing.dot(way) < 0.0:
			return true
	return false


## Whether the highest thing under there faces up. Where the ground folds over
## itself, a triangle facing down lies in the same place as one facing up, and
## the game draws the one facing up.
func _covered(from: Vector3) -> bool:
	var hit := _mesh.intersect_ray(from, Vector3.DOWN)
	var front := _up.intersect_ray(from, Vector3.DOWN)
	if front.is_empty():
		return false
	# An upright sheet is met edge on, over no more than a hair.
	return front.position.y > hit.position.y - SAME or absf(hit.normal.y) < UPRIGHT


func _add(node: MeshInstance3D, place: Transform3D) -> void:
	var mirrored := place.basis.determinant() < 0.0
	for s in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh:
			var kind := (node.mesh as ArrayMesh).surface_get_primitive_type(s)
			if kind != Mesh.PRIMITIVE_TRIANGLES:
				continue
		var material := node.get_active_material(s)
		var name := material.resource_name if material else ""
		if name == "" or THIN.any(func(word: String) -> bool: return name.begins_with(word)):
			continue
		if "Villager" in str(node.get_path()):
			continue
		var arrays := node.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: Variant = arrays[Mesh.ARRAY_INDEX]
		if order == null or order.is_empty():
			order = range(points.size())
		var both := _two_sided(material)
		for i in range(0, order.size(), 3):
			var a := place * points[order[i]]
			var b := place * points[order[i + 1]]
			var c := place * points[order[i + 2]]
			# Godot's front is the side the corners run clockwise from.
			var facing := (c - a).cross(b - a).normalized() * (-1.0 if mirrored else 1.0)
			if facing == Vector3.ZERO:
				continue
			_faces.append_array([a, b, c])
			if both or facing.y > 0.0:
				_up_faces.append_array([a, b, c])
			var key := _middle(_faces.size() / 3 - 1)
			if not _ways.has(key):
				_ways[key] = []
			_ways[key].append(facing)
			if both:
				_ways[key].append(-facing)


func _middle(face: int) -> Vector3i:
	# Added up in one order, so a triangle and its back come out the same.
	var corners := [_faces[face * 3], _faces[face * 3 + 1], _faces[face * 3 + 2]]
	corners.sort()
	return Vector3i(((corners[0] + corners[1] + corners[2]) / (3.0 * SAME)).round())


func _two_sided(material: Material) -> bool:
	if material is ShaderMaterial:
		return "cull_disabled" in (material as ShaderMaterial).shader.code
	if material is BaseMaterial3D:
		return (material as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
	return false
