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


func test_a_signed_in_name_replaces_the_playful_one() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	main.game_center.signed_in.emit("  Alexandria the Great ")
	assert_eq(screen.name_edit.text, "Alexandria the G", "cleaned and cut to fit")
	assert_true(main.settings.needs_name(), "only a suggestion until Play")
	screen.play_button.pressed.emit()
	assert_eq(main.settings.player_name, "Alexandria the G")


func test_a_late_sign_in_keeps_what_the_player_typed_or_shuffled_to() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	screen.name_edit.text = "Starry Kite"
	screen.name_edit.text_changed.emit("Starry Kite")
	main.game_center.signed_in.emit("Alex")
	assert_eq(screen.name_edit.text, "Starry Kite")
	var other: XoriaNameScreen = autofree(XoriaNameScreen.new())
	other.shuffle()
	var shuffled := other.name_edit.text
	other.suggest("Alex")
	assert_eq(other.name_edit.text, shuffled)


func test_no_signed_in_name_keeps_the_playful_one() -> void:
	_main()
	var screen: XoriaNameScreen = main.screens.first_open
	var before := screen.name_edit.text
	main.game_center.signed_in.emit("")
	assert_eq(screen.name_edit.text, before)


func test_the_play_games_name_is_suggested() -> void:
	_main()
	main.play_games.name_loaded.emit("Alex")
	assert_eq(main.screens.first_open.name_edit.text, "Alex")


func test_google_is_asked_for_a_name_only_while_there_is_none() -> void:
	_main()
	var plugin := FakePlayGames.new()
	main.play_games = XoriaPlayGames.create(plugin)
	main.play_games.start()
	plugin.userAuthenticated.emit(true)
	main._ask_play_games_name()
	assert_eq(plugin.asked, 1)
	main.settings.set_value("player_name", "Rosy Fern")
	main._ask_play_games_name()
	assert_eq(plugin.asked, 1)


class FakePlayGames:
	extends RefCounted
	signal userAuthenticated(ok: bool)
	signal currentPlayerLoaded(json: String)
	signal achievementUnlocked(unlocked: bool, id: String)
	signal scoreSubmitted(ok: bool, id: String)
	var asked := 0

	func initialize() -> void:
		pass

	func isAuthenticated() -> void:
		pass

	func loadCurrentPlayer(_force_reload: bool) -> void:
		asked += 1
