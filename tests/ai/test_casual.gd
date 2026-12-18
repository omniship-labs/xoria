extends GutTest
## Casual (issue #36): minimax 1 or 2 moves deep with a simple score, and
## now and then a hasty move.

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")


## Ring to move, sent to land 4, where ring holds fields 0 and 1.
func board_with_a_land_to_take() -> XoriaBoard:
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13]:
		board = board.play(mv)
	return board


func test_takes_a_free_land() -> void:
	var board := board_with_a_land_to_take()
	for s in 10:
		assert_eq(XoriaCasual.new(s).think(board, 1000), 38)


func test_wins_the_game_when_it_can() -> void:
	# A seeded random game stopped where cross can win the game in one move.
	var board := winning_position()
	if board == null:
		fail_test("could not build the position")
		return
	for s in 5:
		var mv := XoriaCasual.new(s).think(board, 1000)
		assert_eq(board.play(mv).winner, R.CROSS, "seed %d wins at once" % s)
		var hasty := XoriaCasual.new(s)
		hasty.slip_chance = 1.0
		mv = hasty.think(board, 1000)
		assert_eq(board.play(mv).winner, R.CROSS, "seed %d wins at once when hasty" % s)


func test_searches_1_or_2_deep() -> void:
	var depths := {}
	for s in 20:
		var p := XoriaCasual.new(s)
		p.slip_chance = 0.0
		p.think(XoriaBoard.new_game().play(40), 5000)
		depths[p.depth_reached] = true
	assert_eq(depths.keys().size(), 2)
	assert_true(depths.has(1) and depths.has(2))


func test_some_moves_are_hasty() -> void:
	var hasty := 0
	for s in 100:
		var p := XoriaCasual.new(s)
		p.think(XoriaBoard.new_game().play(40), 5000)
		if p.depth_reached == 0:
			hasty += 1
	assert_between(hasty, 15, 45, "about 3 in 10 moves are hasty")


func test_a_hasty_move_still_takes_a_free_land() -> void:
	var board := board_with_a_land_to_take()
	for s in 10:
		var p := XoriaCasual.new(s)
		p.slip_chance = 1.0
		assert_eq(p.think(board, 1000), 38)


func test_fits_its_budget() -> void:
	var p := XoriaCasual.new(1)
	var board := XoriaBoard.new_game()
	for i in 4:
		var start := Time.get_ticks_msec()
		var mv := p.think(board, XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.CASUAL))
		assert_lt(Time.get_ticks_msec() - start, 120)
		board = board.play(mv)


func test_slices_give_the_same_move_as_one_go() -> void:
	var board := board_with_a_land_to_take().play(38)
	var a := XoriaCasual.new(3)
	a.work_limit = 4000
	var whole := a.think(board, 1)
	var b := XoriaCasual.new(3)
	b.work_limit = 4000
	b.begin(board, 1)
	while not b.step(1):
		pass
	assert_eq(b.best_move(), whole)
	assert_eq(b.work_done, a.work_done)


func test_beats_beginner() -> void:
	var r := Match.play_match(
		func(s): return XoriaCasual.new(s),
		func(s): return XoriaBeginner.new(s), 20, 100, 50)
	gut.p("Casual vs Beginner over 20 games: %s" % r)
	assert_gt(r.a, r.b * 2)


func test_made_by_the_levels_list() -> void:
	assert_true(XoriaComputerLevels.make(XoriaComputerLevels.Level.CASUAL, 1) is XoriaCasual)
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.CASUAL), 50)


## A position where cross can win the game in one move, among several moves.
func winning_position() -> XoriaBoard:
	var rng := RandomNumberGenerator.new()
	for attempt in 20000:
		rng.seed = attempt
		var board := XoriaBoard.new_game()
		while not board.is_over():
			if board.to_move == R.CROSS:
				for mv in board.legal_moves():
					var next := board.play(mv)
					if next.winner == R.CROSS and board.legal_moves().size() > 3:
						return board
			var legal := board.legal_moves()
			board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	return null
