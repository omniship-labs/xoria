extends GutTest
## The scoreboard on Game over (issue #150): every finished game counts once,
## towards the right opponent, and the tally shows on the Game over panel.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_scoreboard_game_over.json"
const SETTINGS := "user://test_scoreboard_game_over.cfg"

var main: Node


func before_each() -> void:
	for p in [PATH, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.scoreboard_path = PATH
	add_child_autofree(main)
	main.rig.flights_enabled = false


func after_all() -> void:
	for p in [PATH, SETTINGS]:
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


func test_two_people_count_from_player_1s_side() -> void:
	main.session.set_local()
	play_to(R.CROSS)
	play_to(R.RING)
	play_to(R.CROSS)
	play_to(R.TIED)
	var t: Dictionary = main.scoreboard.tally(XoriaScoreboard.LOCAL)
	assert_eq([t.wins, t.losses, t.ties], [2, 1, 1])
	var go: XoriaGameOverScreen = main.screens.game_over
	assert_eq(main.screens.current, go)
	assert_eq(go.tally_label.get_parsed_text(), "Player 1\u20032 – 1\u2003Player 2")
	assert_eq(go.tally_note.text, "1 draw")


func test_against_the_computer_counts_per_level_with_a_run() -> void:
	main.session.set_computer(XoriaComputerLevels.Level.CASUAL)
	play_to(R.CROSS)
	play_to(R.CROSS)
	var go: XoriaGameOverScreen = main.screens.game_over
	assert_eq(go.tally_label.get_parsed_text(), "You\u20032 – 0\u2003Mist")
	assert_eq(go.tally_note.text, "0 draws · 2 wins in a row")
	main.session.set_computer(XoriaComputerLevels.Level.EXPERT)
	play_to(R.RING)
	assert_eq(go.tally_label.get_parsed_text(), "You\u20030 – 1\u2003Thunderhead", "Thunderhead keeps its own tally")
	assert_eq(main.scoreboard.tally("computer:casual").wins, 2)


func test_a_game_counts_once() -> void:
	main.session.set_local()
	play_to(R.CROSS)
	main.show_game_over(R.CROSS, 0)
	assert_eq(main.scoreboard.tally(XoriaScoreboard.LOCAL).wins, 1)


func test_leaving_a_game_partway_does_not_count() -> void:
	main.session.set_local()
	main.start_game(0)
	main.session.play(main.session.board().legal_moves()[0])
	main.show_title()
	assert_false(main.scoreboard.has_games())


func test_rematch_counts_the_next_game_too() -> void:
	main.session.set_local()
	play_to(R.CROSS)
	main.rematch()
	var rng := RandomNumberGenerator.new()
	while not main.session.board().is_over():
		var legal: PackedInt32Array = main.session.board().legal_moves()
		main.session.play(legal[rng.randi_range(0, legal.size() - 1)])
	main.play_view.finish_now()
	assert_eq(main.scoreboard.games, 2)


func test_kept_after_a_restart() -> void:
	main.session.set_computer(XoriaComputerLevels.Level.MIRROW)
	play_to(R.TIED)
	var again := XoriaScoreboard.load_from(PATH)
	assert_eq(again.tally("computer:mirrow").ties, 1)
	assert_eq(again.tally("computer:mirrow").name, "Mirrow")
