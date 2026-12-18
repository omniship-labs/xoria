extends GutTest
## Achievements on Game over (issue #330): the game hands every finished game
## to the achievements module once, from Player 1's side.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_achievements_game_over.json"
const BOARD := "user://test_achievements_game_over_scores.json"
const SETTINGS := "user://test_achievements_game_over.cfg"

var main: Node


func before_each() -> void:
	_clean()
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.scoreboard_path = BOARD
	main.achievements_path = PATH
	add_child_autofree(main)
	main.rig.flights_enabled = false


func after_all() -> void:
	_clean()


func _clean() -> void:
	for p in [PATH, BOARD, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Plays seeded random moves for both seats until a game ends with the wanted
## result, then shows Game over.
func play_to(want: int) -> void:
	for s in 400:
		main.start_game(0)
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		while not main.session.board().is_over():
			var legal: PackedInt32Array = main.session.board().legal_moves()
			main.session.play(legal[rng.randi_range(0, legal.size() - 1)])
		if main.session.board().winner == want:
			main.play_view.finish_now()
			return
	fail_test("no game ended in %d" % want)


func test_a_win_against_beginner_earns_first_win_and_beat_beginner() -> void:
	main.session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	play_to(main.session.seat_marks[0])
	var a: XoriaAchievements = main.achievements
	assert_true(a.is_earned("first_win"))
	assert_true(a.is_earned("beat_beginner"))
	assert_eq(a.stat("beginner").wins, 1)
	assert_true(XoriaAchievements.load_from(PATH).is_earned("beat_beginner"), "saved")


func test_losing_to_beginner_is_humble_pie() -> void:
	main.session.set_computer(XoriaComputerLevels.Level.BEGINNER)
	play_to(R.other(main.session.seat_marks[0]))
	assert_true(main.achievements.is_earned("humble_pie"))
	assert_false(main.achievements.is_earned("first_win"))


func test_a_game_counts_once_and_local_games_count() -> void:
	main.session.set_local()
	play_to(R.CROSS)
	main.show_game_over(R.CROSS, 0)
	assert_eq(main.achievements.stat("local").wins, 1)
	assert_false(main.is_far_game(), "a game on one device is not far away")
