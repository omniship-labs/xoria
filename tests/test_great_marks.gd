extends GutTest
## A won land's great mark rests on the land's fields, and the winning line
## runs through the great marks, however high their lands stand (issue #18).

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const WORLD := preload("res://game/world/world.tscn")
const CLIFFS := 2

var world: XoriaWorld
var results: XoriaLandResults


func before_all() -> void:
	world = WORLD.instantiate()
	add_child(world)
	var marks := XoriaMarks.new()
	marks.layout = world.fields
	world.marks.add_child(marks)
	results = XoriaLandResults.new()
	results.world = world
	results.marks = marks
	world.marks.add_child(results)


func after_all() -> void:
	world.free()


func test_a_flat_land_keeps_its_mark_level_on_the_ground() -> void:
	var layout := XoriaFieldLayout.new()
	for land in 9:
		var pose := layout.great_pose(land, XoriaLandResults.GREAT_REACH)
		assert_almost_eq(pose.origin, G.land_center(land), Vector3.ONE * 0.001)
		assert_almost_eq(pose.basis.y, Vector3.UP, Vector3.ONE * 0.001)


func test_a_mark_leans_with_an_even_slope() -> void:
	var layout := XoriaFieldLayout.new()
	var slope := Basis(Vector3.RIGHT, deg_to_rad(20.0))
	for f in 9:
		var at := G.field_center(R.move_of(4, f))
		at.y = 3.0 - tan(deg_to_rad(20.0)) * at.z
		layout.set_field(R.move_of(4, f), Transform3D(slope, at))
	var pose := layout.great_pose(4, XoriaLandResults.GREAT_REACH)
	assert_almost_eq(pose.origin, Vector3(0, 3, 0), Vector3.ONE * 0.01)
	assert_almost_eq(pose.basis.y, slope.y, Vector3.ONE * 0.001)


func test_great_marks_stay_over_their_land_and_near_its_fields() -> void:
	for land in 9:
		for owner in [R.CROSS, R.RING]:
			var at := results.great_pose(land, owner).origin
			var centre := G.land_center(land)
			assert_almost_eq(Vector2(at.x, at.z), Vector2(centre.x, centre.z), Vector2.ONE * 0.001)
			var middle := world.fields.rest_pose(R.move_of(land, 4)).origin.y
			assert_almost_eq(at.y, middle, 1.0, "land %d's mark by its middle field" % land)


func test_the_cliffs_great_mark_leans_with_the_steps() -> void:
	var up := results.great_pose(CLIFFS, R.RING).basis.y
	assert_between(rad_to_deg(up.angle_to(Vector3.UP)), 15.0, 30.0)
	assert_gt(up.z, 0.0, "down toward the south")


func test_the_winning_line_runs_through_every_great_mark() -> void:
	for lands: Array in [[2, 4, 6], [0, 1, 2], [2, 5, 8]]:
		results.play_game_line((1 << lands[0]) | (1 << lands[1]) | (1 << lands[2]), R.RING)
		var bar := results.get_child(results.get_child_count() - 1) as MeshInstance3D
		assert_true((bar.material_override as StandardMaterial3D).no_depth_test, "nothing hides it")
		var frame := bar.transform
		frame.basis = frame.basis.orthonormalized() # it starts squashed, about to grow
		var verts: PackedVector3Array = bar.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var mid := frame * ((verts[2] + verts[3]) * 0.5)
		var at := results.great_pose(lands[1], R.RING).origin
		assert_almost_eq(mid, at + Vector3(0, XoriaLandResults.STREAK_HEIGHT, 0), Vector3.ONE * 0.01)
		# Each end runs on from its own land's mark.
		for end in [[0, 0], [4, 2]]:
			var tip := frame * ((verts[end[0]] + verts[end[0] + 1]) * 0.5)
			var mark := results.great_pose(lands[end[1]], R.RING).origin
			mark.y += XoriaLandResults.STREAK_HEIGHT
			assert_almost_eq(tip.distance_to(mark), XoriaLandResults.STREAK_OVERRUN, 0.01)
		bar.free()
