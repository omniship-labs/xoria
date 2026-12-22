extends GutTest
## The search state (issue #34) follows exactly the same rules as XoriaBoard,
## with every rule toggle (issue #151), and make() then unmake() always gives
## back the position it started from.

const R = preload("res://core/rules.gd")


## The rule toggle sets the state must follow (issue #151).
const TOGGLE_SETS := [
	{},
	{"open_won_boards": true},
	{"most_boards_wins": true},
	{"open_won_boards": true, "most_boards_wins": true},
	{"early_draw": true},
	{"early_draw": true, "open_won_boards": true},
	{"early_draw": true, "most_boards_wins": true},
	{"early_draw": true, "open_won_boards": true, "most_boards_wins": true},
]


func same(s: XoriaAIState, b: XoriaBoard) -> bool:
	var shut := 0
	for land in 9:
		if not b.is_land_open(land):
			shut |= 1 << land
	return s.cross == b.cross_bits and s.ring == b.ring_bits \
		and s.land_owner == b.land_owner and s.sent_to == b.sent_to \
		and s.to_move == b.to_move and s.winner == b.winner \
		and s.cross_lands == b.lands_won_by(R.CROSS) \
		and s.ring_lands == b.lands_won_by(R.RING) \
		and s.cross_live == b.live_lands(R.CROSS) \
		and s.ring_live == b.live_lands(R.RING) \
		and s.shut_lands == shut


## Plays random games on a board and a state side by side. Returns how many
## games they disagreed in, and counts what the games went through in seen.
func play_side_by_side(toggles: Dictionary, games: int, rng: RandomNumberGenerator,
		seen: Dictionary) -> int:
	var mismatches := 0
	for game in games:
		var board := XoriaBoard.new_game(toggles)
		var state := XoriaAIState.from_board(board)
		while not board.is_over():
			if state.legal_moves() != board.legal_moves():
				mismatches += 1
				break
			var legal := board.legal_moves()
			var mv := legal[rng.randi_range(0, legal.size() - 1)]
			var land := mv / 9
			if board.land_owner[land] != R.NONE:
				seen.won_land_played += 1
			var after := board.play(mv)
			var takes := board.land_owner[land] == R.NONE \
				and after.land_owner[land] == board.to_move
			assert_eq(state.wins_land(mv), takes)
			board = after
			state.make(mv)
			if not same(state, board):
				mismatches += 1
				break
		if board.is_over() and board.winning_lands == 0 and board.winner != R.TIED:
			seen.won_on_lands += 1
		assert_true(state.legal_moves().is_empty() or not board.is_over())
	return mismatches


func test_matches_board_over_random_games() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 34
	var seen := {"won_land_played": 0, "won_on_lands": 0}
	assert_eq(play_side_by_side({}, 200, rng, seen), 0,
		"state and board agree on every move of 200 games")


func test_matches_board_with_every_rule_toggle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 151
	for toggles in TOGGLE_SETS:
		var seen := {"won_land_played": 0, "won_on_lands": 0}
		assert_eq(play_side_by_side(toggles, 150, rng, seen), 0,
			"state and board agree on every move of 150 games with %s" % [toggles])
		if toggles.get("open_won_boards", false):
			assert_gt(seen.won_land_played, 0, "games played on in won lands")
		else:
			assert_eq(seen.won_land_played, 0, "won lands stay shut")
		if toggles.get("most_boards_wins", false):
			assert_gt(seen.won_on_lands, 0, "some full boards went to the side with more lands")
		else:
			assert_eq(seen.won_on_lands, 0, "a full board is a draw")


func test_unmake_restores_every_position() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 35
	for toggles in TOGGLE_SETS:
		for game in 30:
			var state := XoriaAIState.from_board(XoriaBoard.new_game(toggles))
			var keys: Array[String] = []
			var shut: Array[int] = []
			var owners: Array[PackedInt32Array] = []
			while not state.is_over():
				keys.append(state.key())
				shut.append(state.shut_lands)
				owners.append(state.land_owner.duplicate())
				var legal := state.legal_moves()
				state.make(legal[rng.randi_range(0, legal.size() - 1)])
			var final_key := state.key()
			while state.ply > 0:
				state.unmake()
				assert_eq(state.key(), keys.pop_back())
				assert_eq(state.shut_lands, shut.pop_back())
				assert_eq(state.land_owner, owners.pop_back())
			assert_eq(state.winner, R.NONE)
			assert_eq(state.closed_lands, 0)
			assert_eq(state.shut_lands, 0)
			assert_ne(final_key, state.key())


func test_a_won_land_stays_open_with_open_won_boards() -> void:
	var board := XoriaBoard.new_game({"open_won_boards": true})
	# Ring takes the middle row of land 0; cross then sends ring back there.
	for mv in [0, 3, 27, 4, 36, 5]:
		board = board.play(mv)
	var state := XoriaAIState.from_board(board)
	assert_eq(state.land_owner[0], R.RING)
	assert_eq(state.shut_lands & 1, 0, "the won land stays open")
	state.make(45)
	assert_eq(state.sent_to, 0, "sent into the won land")
	assert_eq(state.legal_moves().size(), 5)
	for mv in state.legal_moves():
		assert_eq(mv / 9, 0)
		assert_false(state.wins_land(mv), "a won land can't be won again")
	state.make(state.legal_moves()[0])
	assert_eq(state.land_owner[0], R.RING, "its owner never changes")
	state.unmake()
	assert_eq(state.land_owner[0], R.RING, "taking a move back keeps the owner")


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
