extends GutTest
## Expert (issue #38): Monte Carlo tree search with a time budget per move.

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")


## Ring to move, sent to land 4, where ring holds fields 0 and 1.
func board_with_a_land_to_take() -> XoriaBoard:
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13]:
		board = board.play(mv)
	return board


func test_returns_a_legal_move_in_its_budget() -> void:
	var board := XoriaBoard.new_game().play(40)
	var p := XoriaExpert.new(1)
	var start := Time.get_ticks_msec()
	var mv := p.think(board, 200)
	assert_lt(Time.get_ticks_msec() - start, 300)
	assert_true(board.is_legal(mv))
	assert_gt(p.work_done, 100, "hundreds of playouts in 200 ms")


func test_wins_the_game_when_it_can() -> void:
	var board := winning_position()
	assert_not_null(board)
	for s in 3:
		var mv := XoriaExpert.new(s).think(board, 300)
		assert_eq(board.play(mv).winner, R.CROSS, "seed %d wins at once" % s)


func test_blocks_a_game_win() -> void:
	# The same position with ring to move instead would let cross win next:
	# find one where ring must block, by asking whether any ring move leaves
	# cross no winning reply.
	var board := blocking_position()
	assert_not_null(board)
	var mv := XoriaExpert.new(1).think(board, 1500)
	var after := board.play(mv)
	var cross_can_win := false
	for reply in after.legal_moves():
		if after.play(reply).winner == R.CROSS:
			cross_can_win = true
	assert_false(cross_can_win, "Expert leaves cross no winning reply")


func test_same_seed_and_playout_limit_give_the_same_move() -> void:
	var board := board_with_a_land_to_take().play(38)
	var moves := []
	for i in 2:
		var p := XoriaExpert.new(9)
		p.work_limit = 2000
		moves.append(p.think(board, 1))
	var b := XoriaExpert.new(9)
	b.work_limit = 2000
	b.begin(board, 1)
	while not b.step(1):
		pass
	moves.append(b.best_move())
	assert_eq(moves[0], moves[1])
	assert_eq(moves[0], moves[2], "slices give the same move as one go")


func test_root_stats_count_every_playout() -> void:
	var p := XoriaExpert.new(2)
	p.work_limit = 500
	p.think(XoriaBoard.new_game().play(40), 1)
	var total := 0
	for mv in p.root_stats():
		total += p.root_stats()[mv][0]
	assert_eq(total, 500)


func test_beats_casual_even_on_a_short_budget() -> void:
	# Expert against Strong at full budgets is in the ladder test (#39); here a
	# quick check with 2000 playouts a move.
	var r := Match.play_match(
		func(s): var p := XoriaExpert.new(s); p.work_limit = 2000; return p,
		func(s): return XoriaCasual.new(s), 6, 300, 100000)
	gut.p("Expert (2000 playouts) vs Casual, 6 games: %s" % r)
	assert_gt(r.a, r.b * 2)


func test_made_by_the_levels_list() -> void:
	assert_true(XoriaComputerLevels.make(XoriaComputerLevels.Level.EXPERT, 1) is XoriaExpert)
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.EXPERT), 1500)


## A position where cross can win the game in one move, among several moves.
func winning_position() -> XoriaBoard:
	var rng := RandomNumberGenerator.new()
	for attempt in 20000:
		rng.seed = attempt
		var board := XoriaBoard.new_game()
		while not board.is_over():
			if board.to_move == R.CROSS and board.legal_moves().size() > 3:
				for mv in board.legal_moves():
					if board.play(mv).winner == R.CROSS:
						return board
			var legal := board.legal_moves()
			board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	return null


## A position where ring is to move, cross threatens to win the game next
## move, and at least one ring move stops every winning reply.
func blocking_position() -> XoriaBoard:
	var rng := RandomNumberGenerator.new()
	for attempt in 20000:
		rng.seed = 500 + attempt
		var board := XoriaBoard.new_game()
		while not board.is_over():
			var legal := board.legal_moves()
			if board.to_move == R.RING and legal.size() > 3:
				var safe := 0
				var unsafe := 0
				for mv in legal:
					var after := board.play(mv)
					if after.is_over():
						continue
					var threat := false
					for reply in after.legal_moves():
						if after.play(reply).winner == R.CROSS:
							threat = true
							break
					if threat:
						unsafe += 1
					else:
						safe += 1
				if safe > 0 and unsafe > safe:
					return board
			board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	return null
