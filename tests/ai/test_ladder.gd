extends GutTest
## The ladder (issue #39; Technical design, Tests that must exist): each
## computer level beats the one below in a seeded match of 100 games, swapping
## sides every game.
##
## On every PR this is a quick guard that the order holds, not the real
## strength check: it runs with work limits instead of the clock, so each match
## replays exactly on any machine and the three fit in about 3 minutes on four
## threads. Casual plays as it does in the game; Strong is cut to 4 moves deep
## against Casual and 2 against Expert; Expert is cut to 1000 playouts (about
## 15,000 in its 1.5 s). The full ladder at each level's real budget is
## tests/ai/ladder.gd, run by hand; its last results are in the PR for #39.

const Runner = preload("res://tests/ai/ladder_runner.gd")
const GAMES := 100
const THREADS := 4


func casual(s: int) -> XoriaComputerPlayer:
	return XoriaCasual.new(s)


func strong_4_deep(s: int) -> XoriaComputerPlayer:
	var p := XoriaStrong.new(s)
	p.max_depth = 4
	return p


func strong_2_deep(s: int) -> XoriaComputerPlayer:
	var p := XoriaStrong.new(s)
	p.max_depth = 2
	return p


func expert(s: int) -> XoriaComputerPlayer:
	var p := XoriaExpert.new(s)
	p.work_limit = 1000
	return p


func check(name: String, r: Dictionary) -> void:
	gut.p("%s, %d games: %d won, %d lost, %d drawn" % [name, GAMES, r.a, r.b, r.tied])
	assert_gt(r.a * 2, GAMES, "%s wins most of its games" % name)


func test_casual_beats_beginner() -> void:
	check("Casual vs Beginner", Runner.run(casual,
		func(s): return XoriaBeginner.new(s), GAMES, 3900, 100000, THREADS))


func test_strong_beats_casual() -> void:
	check("Strong vs Casual", Runner.run(strong_4_deep, casual, GAMES, 3910, 100000, THREADS))


func test_expert_beats_strong() -> void:
	check("Expert vs Strong", Runner.run(expert, strong_2_deep, GAMES, 3920, 100000, THREADS))
