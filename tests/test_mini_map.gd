extends GutTest
## The overview map shows the last move and the land it sent the next player to.

const R = preload("res://core/rules.gd")


func _play(b: XoriaBoard, moves: Array) -> XoriaBoard:
	for mv in moves:
		b = b.play(R.move_of(mv[0], mv[1]))
		assert_not_null(b, "move %s is legal" % [mv])
	return b


func test_no_route_before_the_first_move() -> void:
	assert_true(XoriaMiniMap.route(XoriaBoard.new_game()).is_empty())
	assert_true(XoriaMiniMap.route(null).is_empty())


func test_route_follows_the_last_move() -> void:
	# Cross plays the middle land's top right field: ring is sent to the top right land.
	var b := _play(XoriaBoard.new_game(), [[4, 2]])
	var r := XoriaMiniMap.route(b)
	assert_eq(r.land, 4)
	assert_eq(r.field, 2)
	assert_eq(r.who, R.CROSS)
	assert_eq(r.to, 2)
	assert_false(r.anywhere)
	b = _play(b, [[2, 6]])
	r = XoriaMiniMap.route(b)
	assert_eq(r.who, R.RING)
	assert_eq(r.to, 6)


func test_route_to_a_closed_land_means_anywhere() -> void:
	# Cross wins the top left land with its top row, and that last move sends
	# ring back into it.
	var b := _play(XoriaBoard.new_game(), [[0, 1], [1, 0], [0, 2], [2, 0], [0, 0]])
	assert_false(b.is_land_open(0), "the top left land is closed")
	var r := XoriaMiniMap.route(b)
	assert_eq(r.to, 0)
	assert_true(r.anywhere)
	assert_true(b.may_play_anywhere())


func test_map_draws_with_a_route() -> void:
	var map := XoriaMiniMap.new(116)
	add_child_autofree(map)
	map.size = Vector2(116, 116)
	map.board = _play(XoriaBoard.new_game(), [[4, 2]])
	await get_tree().process_frame
	assert_almost_eq(map.field_centre(4, 2).x, map.land_rect(4).end.x - map.land_rect(4).size.x / 6.0, 0.01)
	map.reduced_motion = true
	map.show_win = true
	await get_tree().process_frame
	assert_true(true, "drew without errors")
