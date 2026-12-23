extends GutTest
## First open (issue #157): after the first game, the game asks what friends should call you, with a
## playful default, a shuffle and Play; the name is kept and not asked again.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_first_open.cfg"

var main: Node


func before_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_each() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _main() -> Node:
	main = MAIN.instantiate()
	main.settings_path = PATH
	main.ask_rules = false # the guided first game has its own tests
	add_child_autofree(main)
	return main


func test_first_open_asks_for_a_name_with_a_default() -> void:
	_main()
	assert_eq(main.screens.current, main.screens.first_open)
	var edit: LineEdit = main.screens.first_open.name_edit
	assert_false(edit.text.is_empty(), "a playful name is filled in")
	assert_eq(XoriaPlayerNames.clean(edit.text), edit.text)


func test_play_keeps_the_name_and_goes_to_the_title() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	screen.name_edit.text = "Starry Kite"
	screen.play_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_eq(main.settings.player_name, "Starry Kite")
	assert_eq(XoriaSettings.load_from(PATH).player_name, "Starry Kite", "saved")


func test_shuffle_gives_another_name() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	var before := screen.name_edit.text
	screen.shuffle_button.pressed.emit()
	assert_ne(screen.name_edit.text, before)


func test_an_empty_name_cant_be_played() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	screen.name_edit.text = "   "
	screen.name_edit.text_changed.emit(screen.name_edit.text)
	assert_true(screen.play_button.disabled)
	screen.play_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.first_open)


func test_not_asked_again_once_named() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("player_name", "Rosy Fern")
	_main()
	assert_eq(main.screens.current, main.screens.title)


func test_names_are_cleaned_and_short() -> void:
	assert_eq(XoriaPlayerNames.clean("  a\tb  c  "), "ab c")
	assert_eq(XoriaPlayerNames.clean("abcdefghijklmnopqrstuvwxyz").length(), XoriaPlayerNames.MAX_LENGTH)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 20:
		var n := XoriaPlayerNames.random(rng)
		assert_lte(n.length(), XoriaPlayerNames.MAX_LENGTH, n)
