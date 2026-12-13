extends GutTest
## Strong (issue #37): alpha-beta 5 to 6 moves deep with the full score.

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")


func test_reaches_5_to_6_moves_deep_in_its_budget() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var board := XoriaBoard.new_game()
	var shallow := 0
	var checked := 0
	var budget := XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.STRONG)
	# The opening, where the most moves are open, is the hardest part.
	for i in 12:
		var p := XoriaStrong.new(i)
		var start := Time.get_ticks_msec()
		var mv := p.think(board, budget)
		assert_lt(Time.get_ticks_msec() - start, budget + 100)
		checked += 1
		if p.depth_reached < 5:
			shallow += 1
		board = board.play(mv)
		var legal := board.legal_moves()
		board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	gut.p("moves under 5 deep: %d of %d" % [shallow, checked])
	assert_lte(shallow, 2, "at most the odd move falls short of 5 deep")


func test_never_searches_past_6() -> void:
	var p := XoriaStrong.new(1)
	p.think(XoriaBoard.new_game().play(40).play(36), 60000)
	assert_eq(p.depth_reached, 6)


func test_does_not_send_the_opponent_to_a_land_they_can_take() -> void:
	# Ring holds fields 0 and 1 of land 4. Cross, sent to land 0, must not play
	# field 4 there (that sends ring to land 4 to take it).
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13, 39]:
		board = board.play(mv)
	# Cross is now sent to land 3; field 4 of land 3 is move 31.
	assert_eq(board.to_move, R.CROSS)
	assert_eq(board.sent_to, 3)
	for s in 5:
		var mv := XoriaStrong.new(s).think(board, 2000)
		assert_ne(mv, 31, "seed %d keeps ring out of land 4" % s)


func test_slices_give_the_same_move_as_one_go() -> void:
	var board := XoriaBoard.new_game().play(40).play(36)
	var a := XoriaStrong.new(3)
	a.work_limit = 20000
	var whole := a.think(board, 1)
	var b := XoriaStrong.new(3)
	b.work_limit = 20000
	b.begin(board, 1)
	while not b.step(2):
		pass
	assert_eq(b.best_move(), whole)


func test_beats_casual() -> void:
	var r := Match.play_match(
		func(s): return XoriaStrong.new(s),
		func(s): return XoriaCasual.new(s), 10, 200, 100)
	gut.p("Strong vs Casual over 10 games: %s" % r)
	assert_gt(r.a, r.b * 2)


func test_made_by_the_levels_list() -> void:
	assert_true(XoriaComputerLevels.make(XoriaComputerLevels.Level.STRONG, 1) is XoriaStrong)
	assert_eq(XoriaComputerLevels.budget_ms(XoriaComputerLevels.Level.STRONG), 300)
