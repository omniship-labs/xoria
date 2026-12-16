extends GutTest
## Mirrow in Settings (issue #43, feature 9): how many games it has learned
## from, and Forget, which deletes its profile on this device.

const MAIN := preload("res://game/main.tscn")
const PROFILE := "user://test_forget_mirrow_profile.json"
const SETTINGS := "user://test_forget_settings.cfg"

var main: Node


func before_each() -> void:
	for p in [PROFILE, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.computer.profile_path = PROFILE
	add_child_autofree(main)


func after_all() -> void:
	for p in [PROFILE, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _learned(games: int) -> void:
	var p := XoriaMirrowProfile.new()
	p.games_learned = games
	p.first_moves[40] = games
	p.save(PROFILE)


func test_shows_how_many_games_it_learned_from() -> void:
	_learned(23)
	main.open_settings(main.screens.title)
	var scr: XoriaSettingsScreen = main.screens.settings
	assert_eq(main.screens.current, scr)
	assert_eq(scr.mirrow_label.text, "Learned from 23 of your games")
	assert_false(scr.forget_button.disabled)


func test_one_game_and_none() -> void:
	var scr: XoriaSettingsScreen = main.screens.settings
	scr.show_mirrow(1)
	assert_eq(scr.mirrow_label.text, "Learned from 1 of your games")
	scr.show_mirrow(0)
	assert_eq(scr.mirrow_label.text, "Nothing learned yet")
	assert_true(scr.forget_button.disabled, "nothing to forget")


func test_forget_asks_once_more_then_deletes_the_profile() -> void:
	_learned(5)
	main.open_settings(main.screens.title)
	var scr: XoriaSettingsScreen = main.screens.settings
	scr.forget_button.pressed.emit()
	assert_true(FileAccess.file_exists(PROFILE), "the first tap only asks")
	assert_eq(scr.forget_button.text, XoriaSettingsScreen.FORGET_SURE)
	scr.forget_button.pressed.emit()
	assert_false(FileAccess.file_exists(PROFILE), "deleted from the device")
	assert_eq(scr.mirrow_label.text, "Nothing learned yet")
	assert_eq(main.computer.mirrow_games(), 0)
	assert_eq(main.computer.mirrow_profile().first_moves.size(), 0, "starts fresh")


func test_leaving_settings_cancels_the_question() -> void:
	_learned(5)
	main.open_settings(main.screens.title)
	var scr: XoriaSettingsScreen = main.screens.settings
	scr.forget_button.pressed.emit()
	scr.back_pressed.emit()
	main.open_settings(main.screens.title)
	assert_eq(scr.forget_button.text, XoriaSettingsScreen.FORGET)
	scr.forget_button.pressed.emit()
	assert_true(FileAccess.file_exists(PROFILE), "asks again")


func test_forget_mid_game_takes_effect_from_the_next_game() -> void:
	_learned(4)
	main.screens.title.play_button.pressed.emit()
	main.session.set_computer(XoriaComputerLevels.Level.MIRROW)
	main.start_game(0)
	main.open_menu()
	main.screens.menu.settings_pressed.emit()
	assert_eq(main.screens.settings.mirrow_label.text, "Learned from 4 of your games")
	main.computer.forget_mirrow()
	assert_true(main.computer._learned_this_game, "the game in progress teaches the fresh profile nothing")
	assert_false(FileAccess.file_exists(PROFILE))
	main.session.start(0)
	assert_eq(main.computer.mirrow_games(), 0)
