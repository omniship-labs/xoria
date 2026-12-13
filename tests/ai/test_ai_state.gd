extends GutTest
## The search state (issue #34) follows exactly the same rules as XoriaBoard,
## and make() then unmake() always gives back the position it started from.

const R = preload("res://core/rules.gd")


func same(s: XoriaAIState, b: XoriaBoard) -> bool:
	return s.cross == b.cross_bits and s.ring == b.ring_bits \
		and s.land_owner == b.land_owner and s.sent_to == b.sent_to \
		and s.to_move == b.to_move and s.winner == b.winner \
		and s.cross_lands == b.lands_won_by(R.CROSS) \
		and s.ring_lands == b.lands_won_by(R.RING)


func test_matches_board_over_random_games() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 34
	var mismatches := 0
	for game in 200:
		var board := XoriaBoard.new_game()
		var state := XoriaAIState.from_board(board)
		while not board.is_over():
			if state.legal_moves() != board.legal_moves():
				mismatches += 1
				break
			var legal := board.legal_moves()
			var mv := legal[rng.randi_range(0, legal.size() - 1)]
			assert_eq(state.wins_land(mv), board.play(mv).land_owner[mv / 9] == board.to_move)
			board = board.play(mv)
			state.make(mv)
			if not same(state, board):
				mismatches += 1
				break
		assert_true(state.legal_moves().is_empty() or not board.is_over())
	assert_eq(mismatches, 0, "state and board agree on every move of 200 games")


func test_unmake_restores_every_position() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 35
	for game in 50:
		var board := XoriaBoard.new_game()
		var state := XoriaAIState.from_board(board)
		var keys: Array[String] = []
		while not state.is_over():
			keys.append(state.key())
			var legal := state.legal_moves()
			state.make(legal[rng.randi_range(0, legal.size() - 1)])
		var final_key := state.key()
		while state.ply > 0:
			state.unmake()
			assert_eq(state.key(), keys.pop_back())
		assert_eq(state.winner, R.NONE)
		assert_eq(state.closed_lands, 0)
		assert_ne(final_key, state.key())


func test_from_board_mid_game_and_copy() -> void:
	var board := XoriaBoard.new_game()
	for mv in [40, 36, 4, 37, 13, 38]:
		board = board.play(mv)
	var state := XoriaAIState.from_board(board)
	assert_true(same(state, board))
	var c := state.copy()
	c.make(c.legal_moves()[0])
	assert_true(same(state, board), "a copy plays without changing the original")


func test_completions_table() -> void:
	# Cells 0 and 1 set: cell 2 completes the top row.
	assert_eq(XoriaAIState.completions[0b000000011], 0b000000100)
	# Centre and corner: the opposite corner completes the diagonal.
	assert_eq(XoriaAIState.completions[0b000010001], 0b100000000)
	assert_eq(XoriaAIState.completions[0], 0)
	assert_eq(XoriaAIState.popcount[0b101010101], 5)
