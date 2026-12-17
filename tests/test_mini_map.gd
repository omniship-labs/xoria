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


# --- Tapping the map (issue #294) ---------------------------------------------

func _main() -> Node:
	var main: Node = preload("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	main.rig.flights_enabled = false
	return main


func test_land_at_finds_the_tapped_land() -> void:
	var map := XoriaMiniMap.new(116)
	add_child_autofree(map)
	map.size = Vector2(116, 116)
	for land in 9:
		assert_eq(map.land_at(map.land_rect(land).get_center()), land)
	assert_eq(map.land_at(Vector2(-5, -5)), -1)


func test_only_the_play_map_takes_taps() -> void:
	var main := _main()
	assert_true(main.screens.hud.map.tappable)
	assert_eq(main.screens.hud.map.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_false(main.screens.menu.map.tappable)
	assert_eq(main.screens.menu.map.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_tapping_a_land_to_play_in_flies_there_ready_to_play() -> void:
	var main := _main()
	main.start_game(0)
	var view: XoriaPlayView = main.play_view
	main.session.play(R.move_of(4, 2)) # sends the next player to land 2
	view.show_turn_view(main.session.board())
	main.screens.hud.map.land_tapped.emit(2)
	assert_eq(main.rig.view, XoriaCameraRig.View.PLAY)
	assert_false(view.away)
	assert_eq(view.looking, -1)
	assert_eq(main.screens.hud.map.peek_land, -1)


func test_tapping_another_land_is_only_a_look() -> void:
	var main := _main()
	main.start_game(0)
	var view: XoriaPlayView = main.play_view
	main.session.play(R.move_of(4, 2))
	view.show_turn_view(main.session.board())
	main.screens.hud.map.land_tapped.emit(7)
	assert_true(view.away)
	assert_eq(view.looking, 7)
	assert_eq(main.screens.hud.map.peek_land, 7, "the map outlines the land being looked at")
	assert_eq(main.session.board().moves.size(), 1, "a tap on the map places nothing")
	main.screens.hud.recentre_pressed.emit()
	assert_false(view.away)
	assert_eq(main.screens.hud.map.peek_land, -1, "back to play clears the outline")


func test_whole_world_is_away_unless_any_land_will_do() -> void:
	var main := _main()
	main.start_game(0)
	var view: XoriaPlayView = main.play_view
	main.screens.hud.world_pressed.emit()
	assert_false(view.away, "first move: any land will do, so the world view is the play view")
	main.session.play(R.move_of(4, 2))
	view.show_turn_view(main.session.board())
	main.screens.hud.world_pressed.emit()
	assert_true(view.away)
	assert_eq(view.looking, -1)


# --- Play controls (issue #294) -----------------------------------------------

func test_camera_pill_reads_all_lands_then_back_to_play() -> void:
	var main := _main()
	main.start_game(0)
	var hud: XoriaHud = main.screens.hud
	main.session.play(R.move_of(4, 2))
	main.play_view.show_turn_view(main.session.board())
	var word: Label = hud.view_button.get_meta("word")
	assert_eq(word.text, "All lands")
	hud.view_button.pressed.emit()
	assert_true(main.play_view.away)
	assert_eq(word.text, "Back to play")
	assert_eq(hud.view_button.theme_type_variation, &"PrimaryButton")
	hud.view_button.pressed.emit()
	assert_false(main.play_view.away)
	assert_eq(word.text, "All lands")
	hud.map.land_tapped.emit(7)
	assert_eq(word.text, "Back to play", "looking at another land")


func test_undo_has_its_word_except_in_phone_portrait() -> void:
	var main := _main()
	var hud: XoriaHud = main.screens.hud
	var word: Label = hud.undo_button.get_meta("word")
	assert_eq(word.text, "Undo")
	hud.set_portrait(true)
	assert_false(word.visible)
	hud.set_portrait(false)
	assert_true(word.visible)


func test_moves_are_named_by_position() -> void:
	assert_eq(XoriaHud.describe(R.move_of(4, 2)), "middle land, top right")
	assert_eq(XoriaHud.describe(R.move_of(8, 0)), "bottom right land, top left")
