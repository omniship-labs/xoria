extends GutTest
## The line of help each turn in a player's first few games: where to play and
## why, in Wisp's own words against Wisp.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_turn_help.cfg"
const Level = XoriaComputerLevels.Level


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_each() -> void:
	before_each()


func _session(level := Level.BEGINNER) -> XoriaGameSession:
	var s := XoriaGameSession.new()
	s.set_computer(level)
	s.start(0, {})
	return s


func _main() -> Node:
	var main := MAIN.instantiate()
	main.settings_path = PATH
	main.scoreboard_path = "user://test_turn_help_scores.cfg"
	main.achievements_path = "user://test_turn_help_ach.cfg"
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	return main


func test_wisp_says_where_and_why() -> void:
	var s := _session()
	assert_eq(XoriaTurnHelp.speaker(s), "Wisp")
	assert_eq(XoriaTurnHelp.line(s), "Start anywhere you like. Pick a land, then a field.")
	s.play(XoriaRules.move_of(4, 2))
	assert_eq(XoriaTurnHelp.line(s), "You played the top right field, so I have to play in the top right land.")
	s.play(XoriaRules.move_of(2, 6))
	assert_eq(XoriaTurnHelp.line(s), "I played the bottom left field, so you play in the bottom left land.")


func test_other_games_get_it_plainly() -> void:
	var s := _session(Level.STRONG)
	assert_eq(XoriaTurnHelp.speaker(s), "")
	s.play(XoriaRules.move_of(4, 2))
	assert_eq(XoriaTurnHelp.line(s), "You played the top right field, so Nimbus plays in the top right land.")
	s.set_local()
	assert_eq(XoriaTurnHelp.line(s), "Player 1 played the top right field, so Player 2 plays in the top right land.")


func test_winning_a_land_and_a_finished_land() -> void:
	var s := _session()
	# Cross wins the top left land with its top row, and the last field, top
	# left, sends Wisp to that finished land.
	for mv in [[0, 1], [1, 0], [0, 2], [2, 0], [0, 0]]:
		assert_true(s.play(XoriaRules.move_of(mv[0], mv[1])))
	assert_eq(XoriaTurnHelp.line(s),
		"You won that land! The top left land is finished, so I can play in any land.")


func test_shows_in_play_and_steps_aside_for_screens() -> void:
	var main := _main()
	main.session.set_local()
	main.start_game(0)
	assert_true(main.screens.speech.visible)
	assert_false(main.screens.speech.waits())
	assert_eq(main.screens.speech.mouse_filter, Control.MOUSE_FILTER_IGNORE, "taps reach the board")
	main.open_menu()
	main._process(0.0)
	assert_false(main.screens.speech.visible)
	main.close_menu()
	main._process(0.0)
	assert_true(main.screens.speech.visible)
	main.show_title()
	main._process(0.0)
	assert_false(main.screens.speech.visible)


func test_stops_after_the_first_few_games() -> void:
	var main := _main()
	main.settings.set_value("helped_games", XoriaSettings.HELPED_GAMES - 1)
	main.session.set_local()
	main.start_game(0)
	main.show_game_over(XoriaRules.CROSS, 0)
	assert_eq(main.settings.helped_games, XoriaSettings.HELPED_GAMES)
	main.start_game(0)
	assert_false(main.screens.speech.visible)


func test_players_from_before_the_help_are_not_taught_again() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(XoriaSettings.SECTION, "rules_seen", true)
	cfg.save(PATH)
	assert_eq(XoriaSettings.load_from(PATH).helped_games, XoriaSettings.HELPED_GAMES)
	cfg.set_value(XoriaSettings.SECTION, "helped_games", 1)
	cfg.save(PATH)
	assert_eq(XoriaSettings.load_from(PATH).helped_games, 1)


func test_a_waiting_line_takes_a_tap_anywhere() -> void:
	var sp := XoriaSpeech.new()
	add_child_autofree(sp)
	watch_signals(sp)
	sp.say("Wisp", "Hello!", "Next", true)
	assert_true(sp.waits())
	assert_eq(sp.mouse_filter, Control.MOUSE_FILTER_STOP)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	sp._gui_input(tap)
	assert_signal_emit_count(sp, "next_pressed", 1)
	sp.hush()
	assert_false(sp.visible)


func test_the_bubble_is_centred_and_fits_its_words() -> void:
	var main := _main()
	main.start_game(0)
	main._process(0.0)
	var sp: XoriaSpeech = main.screens.speech
	sp.say("Wisp", "A long line that wraps on to a second row, at least, because it goes on for quite a while.", "Next")
	await wait_process_frames(4)
	var tall := sp._panel.size.y
	sp.say("Wisp", "Short.")
	await wait_process_frames(4)
	assert_lt(sp._panel.size.y, tall)
	assert_lt(sp._panel.size.y, 90.0)
	assert_almost_eq(sp._panel.get_global_rect().get_center().x, sp.get_global_rect().get_center().x, 1.0)
	sp.hush()
	assert_false(sp.visible)
