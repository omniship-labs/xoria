extends GutTest
## Beginner (issue #35): a random legal move, but it takes a land when it sees
## a move that wins one.

const R = preload("res://core/rules.gd")


## Ring to move, sent to land 4, where ring holds fields 0 and 1 and field 2 is empty.
func board_with_a_land_to_take() -> XoriaBoard:
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13]:
		board = board.play(mv)
	return board


func test_takes_a_land_when_it_can() -> void:
	var board := board_with_a_land_to_take()
	assert_eq(board.to_move, R.RING)
	assert_eq(board.sent_to, 4)
	for s in 30:
		var mv := XoriaBeginner.new(s).think(board, 0)
		assert_eq(mv, 38, "seed %d takes land 4 with field 2" % s)


func test_otherwise_plays_a_random_legal_move() -> void:
	var board := XoriaBoard.new_game()
	var seen := {}
	for s in 60:
		var mv := XoriaBeginner.new(s).think(board, 0)
		assert_true(board.is_legal(mv))
		seen[mv] = true
	assert_gt(seen.size(), 25, "60 seeds spread over many of the 81 first moves")


func test_same_seed_same_game() -> void:
	var a := play_out(XoriaBeginner.new(9), XoriaBeginner.new(10))
	var b := play_out(XoriaBeginner.new(9), XoriaBeginner.new(10))
	assert_eq(a, b)


func test_answers_at_once() -> void:
	var p := XoriaBeginner.new(1)
	p.begin(XoriaBoard.new_game(), 1000)
	assert_true(p.step(1))
	assert_lt(p.time_spent_usec, 5000)


func test_beats_random_play_most_of_the_time() -> void:
	var wins := 0
	var losses := 0
	for game in 100:
		var me := XoriaBeginner.new(game)
		var random_player := RandomNumberGenerator.new()
		random_player.seed = 1000 + game
		var board := XoriaBoard.new_game()
		var me_side := R.CROSS if game % 2 == 0 else R.RING
		while not board.is_over():
			var mv: int
			if board.to_move == me_side:
				mv = me.think(board, 0)
			else:
				var legal := board.legal_moves()
				mv = legal[random_player.randi_range(0, legal.size() - 1)]
			board = board.play(mv)
		if board.winner == me_side:
			wins += 1
		elif board.winner != R.TIED:
			losses += 1
	assert_gt(wins, losses * 2, "Beginner %d, random %d" % [wins, losses])


func test_made_by_the_levels_list() -> void:
	var p := XoriaComputerLevels.make(XoriaComputerLevels.Level.BEGINNER, 4)
	assert_true(p is XoriaBeginner)
	assert_eq(p.seed_value, 4)


func play_out(cross: XoriaComputerPlayer, ring: XoriaComputerPlayer) -> PackedInt32Array:
	var board := XoriaBoard.new_game()
	while not board.is_over():
		var p := cross if board.to_move == R.CROSS else ring
		board = board.play(p.think(board, 0))
	return board.moves
