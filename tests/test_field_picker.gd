extends GutTest
## Input as a ray and the field picker (issue #11).

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")
const P = preload("res://game/world/field_picker.gd")


func test_straight_down_onto_every_field() -> void:
	for mv in 81:
		var above := G.field_center(mv) + Vector3(0, 40, 0)
		assert_eq(P.pick(above, Vector3.DOWN, Transform3D.IDENTITY), mv)


func test_slanted_ray() -> void:
	var target := G.field_center(R.move_of(6, 2))
	var origin := target + Vector3(-10, 20, 15)
	assert_eq(P.pick(origin, (target - origin).normalized(), Transform3D.IDENTITY), R.move_of(6, 2))


func test_misses() -> void:
	assert_eq(P.pick(Vector3(0, 10, 0), Vector3.UP, Transform3D.IDENTITY), -1, "pointing away")
	assert_eq(P.pick(Vector3(0, 10, 0), Vector3.RIGHT, Transform3D.IDENTITY), -1, "parallel")
	assert_eq(P.pick(Vector3(40, 10, 0), Vector3.DOWN, Transform3D.IDENTITY), -1, "off the board")


func test_board_scaled_and_moved_like_a_headset_table() -> void:
	# A headset build scales the board down to table size and moves it.
	var s := 0.02
	var board := Transform3D(Basis().rotated(Vector3.UP, 0.7).scaled(Vector3(s, s, s)), Vector3(1.2, 0.75, -0.4))
	for mv in 81:
		var on_table := board * G.field_center(mv)
		var origin := on_table + Vector3(0.1, 0.5, 0.2)
		var dir := (on_table - origin).normalized()
		assert_eq(P.pick(origin, dir, board), mv)
