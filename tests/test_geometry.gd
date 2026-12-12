extends GutTest
## World geometry (issue #12): fields and lands in metres, matching the rules'
## numbering and the Art bible's scale.

const R = preload("res://core/rules.gd")
const G = preload("res://game/world/board_geometry.gd")


func test_scale() -> void:
	assert_eq(G.FIELD_SIZE * 3, G.LAND_SIZE)
	assert_eq(G.LAND_SIZE * 3, G.BOARD_SIZE)


func test_corners_and_centre() -> void:
	assert_eq(G.field_center(R.move_of(0, 0)), Vector3(-16, 0, -16), "top-left field of top-left land")
	assert_eq(G.field_center(R.move_of(8, 8)), Vector3(16, 0, 16))
	assert_eq(G.field_center(R.move_of(4, 4)), Vector3.ZERO)
	assert_eq(G.field_center(R.move_of(2, 2)), Vector3(16, 0, -16), "top right is east and north")
	assert_eq(G.land_center(0), Vector3(-12, 0, -12))
	assert_eq(G.land_center(5), Vector3(12, 0, 0))


func test_every_field_centre_maps_back_to_its_move() -> void:
	for mv in 81:
		assert_eq(G.move_at_point(G.field_center(mv)), mv)
		assert_eq(G.move_at_cell(G.grid_cell(mv)), mv)
		assert_eq(G.land_at_point(G.field_center(mv)), R.land_of(mv))


func test_points_near_a_field_edge_pick_that_field() -> void:
	for mv in 81:
		var c := G.field_center(mv)
		for off in [Vector3(1.9, 0, 1.9), Vector3(-1.9, 0, -1.9), Vector3(1.9, 0, -1.9)]:
			assert_eq(G.move_at_point(c + off), mv)


func test_off_the_board() -> void:
	assert_eq(G.move_at_point(Vector3(18.5, 0, 0)), -1)
	assert_eq(G.move_at_point(Vector3(0, 0, -30)), -1)
	assert_eq(G.land_at_point(Vector3(100, 0, 100)), -1)


func test_land_map_matches_geometry() -> void:
	var tex := XoriaWorld.make_land_map()
	var img := tex.get_image()
	assert_eq(img.get_width(), 36)
	for z in 36:
		for x in 36:
			var land := int(round(img.get_pixel(x, z).r * 8.0))
			var p := Vector3(x + 0.5 - 18, 0, z + 0.5 - 18)
			assert_eq(land, G.land_at_point(p))
