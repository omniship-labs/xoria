extends GutTest
## The guided first game: it starts by itself for a new player, before the
## name is asked. Wisp tells how the first land rose, teaches three in a row on
## one land, then the game opens up to all nine.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_first_game.cfg"
const SCORES := "user://test_first_game_scores.cfg"
const L := XoriaFirstGame.LESSON_LAND

var main: Node


func before_each() -> void:
	for p in [PATH, SCORES]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func after_each() -> void:
	before_each()


func _main(link := {}) -> Node:
	main = MAIN.instantiate()
	main.settings_path = PATH
	main.scoreboard_path = SCORES
	main.achievements_path = "user://test_first_game_ach.cfg"
	if not link.is_empty():
		main.opened_link = link
	add_child_autofree(main)
	main.computer.use_thread = false
	main.computer.min_think_ms = 0
	return main


func _next() -> void:
	main.screens.speech.next_pressed.emit()


func _words() -> String:
	return main.screens.speech.text_label.text


func _to_lesson() -> void:
	_main()
	_next()
	_next()


## Plays the lesson through: cross takes the top row.
func _win_lesson() -> void:
	for field in 3:
		assert_true(main.session.play(XoriaRules.move_of(L, field)))
		if field < 2:
			main.session.play(XoriaRules.move_of(L, [3, 7][field]))
	main.play_view.finish_now()


func test_a_new_player_meets_wisp_before_giving_a_name() -> void:
	_main()
	assert_not_null(main.first_game)
	assert_eq(main.screens.speech.name_label.text, "Wisp")
	assert_eq(_words(), XoriaFirstGame.LINES["hello"])
	assert_true(main.screens.speech.visible)
	assert_eq(main.screens.title.actions_alpha(), 0.0, "the logo, no buttons")
	main._process(0.0)
	assert_true(main.screens.speech.visible, "over the title view")
	_next()
	assert_eq(_words(), XoriaFirstGame.LINES["story"])


func test_the_lesson_stays_on_one_land() -> void:
	_to_lesson()
	assert_true(main.in_game)
	assert_null(main.screens.current)
	assert_eq(_words(), XoriaFirstGame.LINES["place"])
	assert_eq(main.session.board().playable_lands(), [L] as Array[int])
	assert_false(main.screens.hud.map_box.visible)
	assert_true(main.session.play(XoriaRules.move_of(L, 0)))
	assert_eq(main.session.board().playable_lands(), [L] as Array[int])
	assert_false(main.session.can_undo())


func test_wisp_leaves_the_row_open() -> void:
	for s in 20:
		var b := XoriaBoard.new_game()
		b.sent_to = L
		b = b.play(XoriaRules.move_of(L, 0))
		b.sent_to = L
		b = b.play(XoriaRules.move_of(L, 8))
		b.sent_to = L
		b = b.play(XoriaRules.move_of(L, 1))
		b.sent_to = L
		var mv := XoriaLessonPlayer.new(s).think(b, 10)
		assert_true(b.is_legal(mv))
		assert_ne(XoriaRules.field_of(mv), 2, "it never blocks the row")


func test_winning_the_land_opens_the_world_then_a_real_game() -> void:
	_to_lesson()
	_win_lesson()
	assert_eq(_words(), XoriaFirstGame.LINES["won"])
	assert_true(main.screens.speech.waits())
	assert_false(main.session.is_computer_turn(), "nobody moves on")
	assert_eq(main.screens.hud.chips[0].status_label.text, "Wins")
	assert_eq(main.screens.hud.chips[1].status_label.text, "")
	_next()
	assert_eq(_words(), XoriaFirstGame.LINES["world"])
	assert_eq(main.rig.view, XoriaCameraRig.View.WORLD)
	_next()
	assert_null(main.first_game)
	assert_true(main.in_game)
	assert_false(main.session.is_lesson())
	assert_eq(main.session.board().moves.size(), 0)
	assert_eq(main.session.board().playable_lands().size(), 9)
	assert_eq(main.session.computer_level, XoriaComputerLevels.Level.BEGINNER)
	assert_true(main.screens.hud.map_box.visible)
	assert_string_contains(_words(), "Start anywhere")
	assert_true(XoriaSettings.load_from(PATH).rules_seen, "saved")
	assert_true(main.settings.needs_name(), "no name asked yet")


func test_the_name_comes_after_the_game() -> void:
	_to_lesson()
	_win_lesson()
	_next()
	_next()
	main.show_title()
	assert_eq(main.screens.current, main.screens.first_open)
	main.screens.first_open.name_edit.text = "Starry Kite"
	main.screens.first_open.play_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_eq(main.screens.title.actions_alpha(), 1.0)


func test_losing_or_filling_the_land_tries_again() -> void:
	_to_lesson()
	for f in [0, 3, 1, 4, 8, 5]:
		assert_true(main.session.play(XoriaRules.move_of(L, f)))
	assert_true(main.session.is_lesson_over())
	main.play_view.finish_now()
	assert_eq(_words(), XoriaFirstGame.LINES["lost"])
	_next()
	assert_eq(main.session.board().moves.size(), 0)
	assert_eq(_words(), XoriaFirstGame.LINES["place"])


func test_the_lesson_counts_for_nothing() -> void:
	_to_lesson()
	var learned: int = main.computer.mirrow_games()
	_win_lesson()
	assert_eq(main.computer.mirrow_games(), learned)
	assert_eq(main.settings.helped_games, 0)
	assert_false(FileAccess.file_exists(SCORES))


func test_skip_goes_to_the_name_and_never_comes_back() -> void:
	_main()
	main.screens.speech.skip_pressed.emit()
	assert_null(main.first_game)
	assert_false(main.screens.speech.visible)
	assert_eq(main.screens.current, main.screens.first_open)
	assert_true(XoriaSettings.load_from(PATH).rules_seen)


func test_the_title_has_its_buttons_after_skipping() -> void:
	# From each line of the story, and from the lesson through the menu.
	for steps in 3:
		before_each()
		_main()
		for i in steps:
			_next()
		if steps < 2:
			main.screens.speech.skip_pressed.emit()
		else:
			main.show_title()
		main.screens.first_open.name_edit.text = "Starry Kite"
		main.screens.first_open.play_button.pressed.emit()
		assert_eq(main.screens.current, main.screens.title)
		assert_eq(main.screens.title.logo_alpha(), 1.0, "after %d lines" % steps)
		assert_eq(main.screens.title.actions_alpha(), 1.0, "Play is there after %d lines" % steps)


func test_escape_skips_the_story() -> void:
	_main()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.screens.speech._unhandled_key_input(esc)
	assert_eq(main.screens.current, main.screens.first_open)


func test_restart_in_the_menu_restarts_the_lesson() -> void:
	_to_lesson()
	main.session.play(XoriaRules.move_of(L, 0))
	main.open_menu()
	main.screens.menu.restart_pressed.emit()
	assert_null(main.screens.current)
	assert_true(main.session.is_lesson())
	assert_eq(main.session.board().moves.size(), 0)


func test_an_invite_comes_first() -> void:
	_main({"code": "ABCDEF", "from": "Sam"})
	assert_null(main.first_game)
	assert_eq(main.screens.current, main.screens.first_open)


func test_new_game_starts_with_no_slides() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("player_name", "Rosy Fern")
	_main()
	assert_null(main.first_game, "named players are not new")
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_pressed.emit(1)
	assert_true(main.in_game)
	assert_null(main.screens.current)
	assert_eq(main.session.seat_to_move(), 1)


func test_how_to_play_opens_from_the_menu_and_settings() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("player_name", "Rosy Fern")
	_main()
	main.screens.title.settings_button.pressed.emit()
	main.screens.settings.how_to_play_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.rules)
	main.screens.rules.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.settings)
	main.start_game(0)
	main.open_menu()
	main.screens.menu.rules_pressed.emit()
	var rules: XoriaRulesScreen = main.screens.rules
	assert_eq(rules._prev.text, "Back")
	rules.show_step(XoriaRulesScreen.STEPS.size() - 1)
	assert_eq(rules._next.text, "Done")
	rules.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.menu)
