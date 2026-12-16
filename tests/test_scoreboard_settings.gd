extends GutTest
## The Scoreboard card in Settings (issue #150): a row per opponent with the
## score, and Reset, which asks once more and then clears the device's tally.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_scoreboard_settings.json"
const SETTINGS := "user://test_scoreboard_settings.cfg"
const O := XoriaScoreboard.Outcome

var main: Node


func before_each() -> void:
	for p in [PATH, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var sb := XoriaScoreboard.load_from(PATH)
	sb.record("computer:casual", "Casual", O.WIN)
	sb.record("computer:casual", "Casual", O.WIN)
	sb.record("computer:casual", "Casual", O.LOSS)
	sb.record("local", "Player 2", O.TIE)
	sb.record("friend:abcd0000abcd0000", "Misty Fern", O.LOSS)
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.scoreboard_path = PATH
	add_child_autofree(main)


func after_all() -> void:
	for p in [PATH, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## The words shown in the card's rows, top to bottom.
func _rows() -> Array:
	var out := []
	for l in main.screens.settings.score_rows.find_children("*", "Label", true, false):
		out.append(l.text)
	return out


func test_one_row_per_opponent_with_the_score() -> void:
	main.open_settings(main.screens.title)
	assert_eq(_rows(), [
		"Casual", "Computer · 0 draws · best run 2", "2 – 1",
		"Player 1 – Player 2", "On this device · 1 draw", "0 – 0",
		"Misty Fern", "Friend nearby · 0 draws", "0 – 1",
	])
	assert_false(main.screens.settings.reset_button.disabled)


func test_reset_asks_once_more_then_clears_it() -> void:
	main.open_settings(main.screens.title)
	var scr: XoriaSettingsScreen = main.screens.settings
	scr.reset_button.pressed.emit()
	assert_eq(scr.reset_button.text, XoriaSettingsScreen.RESET_SURE)
	assert_true(main.scoreboard.has_games(), "the first tap only asks")
	scr.reset_button.pressed.emit()
	assert_false(main.scoreboard.has_games())
	assert_false(FileAccess.file_exists(PATH), "nothing left on the device")
	assert_eq(_rows()[0], "No games yet")
	assert_true(scr.reset_button.disabled, "nothing to reset")


func test_leaving_settings_cancels_the_question() -> void:
	main.open_settings(main.screens.title)
	var scr: XoriaSettingsScreen = main.screens.settings
	scr.reset_button.pressed.emit()
	scr.back_pressed.emit()
	main.open_settings(main.screens.title)
	assert_eq(scr.reset_button.text, XoriaSettingsScreen.RESET)
	scr.reset_button.pressed.emit()
	assert_true(main.scoreboard.has_games(), "asks again")


func test_empty_scoreboard() -> void:
	main.scoreboard.reset()
	main.open_settings(main.screens.title)
	assert_eq(_rows(), ["No games yet", "Wins, losses and draws show here after each game"])
