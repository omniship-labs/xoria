extends GutTest
## How to play before the first game: it shows on its own once, when the
## player first starts a game from New game, and is not shown again.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_first_rules.cfg"

var main: Node


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _main() -> Node:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.settings_path = PATH
	add_child_autofree(main)
	return main


func _start() -> void:
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_pressed.emit(1)


func test_first_game_shows_how_to_play_first() -> void:
	_main()
	_start()
	var rules: XoriaRulesScreen = main.screens.rules
	assert_eq(main.screens.current, rules)
	assert_false(main.in_game, "the game waits")
	assert_true(rules.first_time)
	assert_eq(rules.step, 0)
	assert_eq(rules._prev.text, "Skip")


func test_play_at_the_end_starts_the_game_and_remembers() -> void:
	_main()
	_start()
	var rules: XoriaRulesScreen = main.screens.rules
	for i in XoriaRulesScreen.STEPS.size() - 1:
		rules._next.pressed.emit()
	assert_eq(rules._next.text, "Play")
	rules._next.pressed.emit()
	assert_true(main.in_game)
	assert_null(main.screens.current)
	assert_eq(main.session.seat_to_move(), 1, "the chosen player starts")
	assert_true(main.settings.rules_seen)
	assert_true(XoriaSettings.load_from(PATH).rules_seen, "saved")


func test_skip_starts_the_game_and_remembers() -> void:
	_main()
	_start()
	main.screens.rules._prev.pressed.emit()
	assert_true(main.in_game)
	assert_null(main.screens.current)
	assert_true(main.settings.rules_seen)


func test_not_shown_again() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("rules_seen", true)
	_main()
	_start()
	assert_true(main.in_game)
	assert_null(main.screens.current)


func test_against_the_computer_too() -> void:
	_main()
	main.computer.use_thread = false
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.title.play_button.pressed.emit()
	ng.set_vs_computer(true)
	ng.start_pressed.emit(0)
	assert_eq(main.screens.current, main.screens.rules)
	main.screens.rules._prev.pressed.emit()
	assert_true(main.in_game)
	assert_true(main.session.is_vs_computer())


func test_menu_rules_keeps_back_and_done() -> void:
	_main()
	main.settings.set_value("rules_seen", true)
	main.start_game(0)
	main.open_menu()
	main.screens.menu.rules_pressed.emit()
	var rules: XoriaRulesScreen = main.screens.rules
	assert_false(rules.first_time)
	assert_eq(rules._prev.text, "Back")
	rules.show_step(XoriaRulesScreen.STEPS.size() - 1)
	assert_eq(rules._next.text, "Done")
	rules.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.menu)


func test_settings_shows_how_to_play_again() -> void:
	_main()
	main.screens.title.settings_button.pressed.emit()
	var settings: XoriaSettingsScreen = main.screens.settings
	settings.how_to_play_button.pressed.emit()
	var rules: XoriaRulesScreen = main.screens.rules
	assert_eq(main.screens.current, rules)
	assert_false(rules.first_time, "Back and Done, not Skip and Play")
	assert_eq(rules.step, 0)
	rules.back_pressed.emit()
	assert_eq(main.screens.current, settings, "back to Settings")
	assert_false(main.in_game)
