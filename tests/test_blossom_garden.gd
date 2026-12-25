extends GutTest
## The blossom hills' garden (decision, 24 Dec): the beds lie calmly on one
## gentle slope, the stream's water is almost level, and koi swim in the stream
## and the pond, never up on a bank.

const LAND := preload("res://assets/art/blossom_hills/blossom_hills.glb")
const KOI := preload("res://assets/art/blossom_hills_koi.gd")

var land: Node3D


func before_each() -> void:
	land = LAND.instantiate()
	add_child_autofree(land)


func test_the_beds_lie_on_one_gentle_slope() -> void:
	var first := land.find_child("field_0", true, false) as Node3D
	var low := INF
	var high := -INF
	for i in 9:
		var field := land.find_child("field_%d" % i, true, false) as Node3D
		low = minf(low, field.position.y)
		high = maxf(high, field.position.y)
		assert_lt(rad_to_deg(field.basis.y.angle_to(Vector3.UP)), 3.0, "field %d hardly leans" % i)
		assert_lt(rad_to_deg(field.basis.y.angle_to(first.basis.y)), 0.5, "field %d leans with the rest" % i)
	assert_lt(high - low, 0.35, "from the highest bed to the lowest")


func _water() -> PackedVector3Array:
	var mi := land.find_child("water", true, false) as MeshInstance3D
	return mi.transform * mi.mesh.get_faces()


func test_the_water_is_almost_level() -> void:
	var faces := _water()
	for i in range(0, faces.size(), 3):
		var up := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		if absf(up.y) < 0.999:
			assert_gt(absf(up.y), 0.999, "no steps or slopes in the water near %s" % faces[i])
			return
	pass_test("level")


func test_koi_are_one_draw() -> void:
	var koi := land.find_child("koi", true, false) as MeshInstance3D
	assert_not_null(koi)
	assert_eq(koi.mesh.get_surface_count(), 1)
	var fish := {}
	for uv: Vector2 in koi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
		fish[roundi(uv.x)] = true
	assert_eq(fish.size(), KOI.STREAM.size() + KOI.POND.size())
	assert_lte(fish.size(), 16, "room for each in koi.gdshader's swims")


## The same sums as koi.gdshader's place(), over a whole round of every koi.
func test_koi_stay_in_the_water() -> void:
	var faces := _water()
	for s: Vector4 in KOI.STREAM + KOI.POND:
		for k in 16:
			var a := TAU * k / 16.0
			var z := s.x + s.y * sin(a)
			var at := Vector2(-2.05 + 0.2 * sin(0.6 - 1.05 * z) + 0.15 * cos(a), z)
			if s in KOI.POND:
				at = Vector2(-2.6 + s.x * cos(a), 8.4 + s.y * sin(a))
			assert_true(_over(faces, at), "water at %s" % at)


## A hair to one side, since a spot right on two triangles' shared edge counts as in neither.
func _over(faces: PackedVector3Array, p: Vector2) -> bool:
	for i in range(0, faces.size(), 3):
		if Geometry2D.point_is_inside_triangle(p + Vector2(0.003, 0.002), Vector2(faces[i].x, faces[i].z),
				Vector2(faces[i + 1].x, faces[i + 1].z), Vector2(faces[i + 2].x, faces[i + 2].z)):
			return true
	return false
