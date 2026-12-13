extends GutTest
## Rules core (issue #8): every edge case in section 1 of the Game design tab
## and the edge cases in feature 1 of the Feature specs tab.

const R = preload("res://core/rules.gd")


func m(land: int, field: int) -> int:
	return R.move_of(land, field)


## Plays moves in order, failing the test if any is illegal.
func play_all(moves: Array, board: XoriaBoard = null) -> XoriaBoard:
	var b := board if board != null else XoriaBoard.new_game()
	for mv in moves:
		var next := b.play(mv)
		assert_not_null(next, "move %d should be legal" % mv)
		if next == null:
			return b
		b = next
	return b


## A board set up by hand, for positions too long to reach move by move.
func setup(marks: Dictionary, sent_to: int, to_move: int) -> XoriaBoard:
	var b := XoriaBoard.new_game()
	for land in marks:
		var pair: Array = marks[land]
		for f in pair[0]:
			b.cross_bits[land] |= 1 << f
		for f in pair[1]:
			b.ring_bits[land] |= 1 << f
		if R.has_line(b.cross_bits[land]):
			b.land_owner[land] = R.CROSS
		elif R.has_line(b.ring_bits[land]):
			b.land_owner[land] = R.RING
		elif b.empty_fields(land) == 0:
			b.land_owner[land] = R.TIED
	b.sent_to = sent_to
	b.to_move = to_move
	return b


# --- Win table -------------------------------------------------------------

func test_win_table_matches_a_slow_check() -> void:
	for pattern in 512:
		var slow := false
		for line in R.LINES:
			if pattern & line == line:
				slow = true
		assert_eq(R.has_line(pattern), slow, "pattern %d" % pattern)


func test_eight_lines() -> void:
	assert_eq(R.LINES.size(), 8)
	assert_true(R.has_line(0b111))
	assert_true(R.has_line(0b100010001))
	assert_false(R.has_line(0b110001011)) # a full-looking pattern with no line


func test_move_numbers() -> void:
	assert_eq(m(0, 0), 0)
	assert_eq(m(8, 8), 80)
	assert_eq(R.land_of(m(4, 7)), 4)
	assert_eq(R.field_of(m(4, 7)), 7)


# --- Turns and the first move ---------------------------------------------

func test_cross_moves_first() -> void:
	assert_eq(XoriaBoard.new_game().to_move, R.CROSS)


func test_first_move_may_go_anywhere() -> void:
	var b := XoriaBoard.new_game()
	assert_true(b.may_play_anywhere())
	assert_eq(b.legal_moves().size(), 81)
	assert_eq(b.playable_lands().size(), 9)


func test_turns_alternate() -> void:
	var b := play_all([m(4, 4)])
	assert_eq(b.to_move, R.RING)
	b = play_all([m(4, 0)], b)
	assert_eq(b.to_move, R.CROSS)


# --- Sending -----------------------------------------------------------------

func test_field_played_sends_to_that_land() -> void:
	var b := play_all([m(0, 2)]) # top-right field of the top-left land
	assert_eq(b.sent_to, 2, "sent to the top-right land")
	assert_false(b.may_play_anywhere())
	var lands := b.playable_lands()
	assert_eq(lands, [2] as Array[int])
	assert_eq(b.legal_moves().size(), 9)


func test_move_outside_the_sent_land_is_illegal() -> void:
	var b := play_all([m(0, 2)])
	assert_false(b.is_legal(m(3, 0)))
	assert_null(b.play(m(3, 0)))
	assert_true(b.is_legal(m(2, 0)))


func test_next_land_can_be_the_same_land() -> void:
	var b := play_all([m(4, 4)])
	assert_eq(b.sent_to, 4)
	assert_true(b.is_legal(m(4, 0)))


# --- Illegal moves -------------------------------------------------------------

func test_occupied_field_is_illegal() -> void:
	var b := play_all([m(4, 4), m(4, 0), m(0, 4)])
	assert_eq(b.sent_to, 4)
	assert_false(b.is_legal(m(4, 4)), "taken by cross")
	assert_false(b.is_legal(m(4, 0)), "taken by ring")


func test_out_of_range_moves_are_illegal() -> void:
	var b := XoriaBoard.new_game()
	assert_false(b.is_legal(-1))
	assert_false(b.is_legal(81))
	assert_null(b.play(200))


func test_play_does_not_change_the_board_it_was_called_on() -> void:
	var b := XoriaBoard.new_game()
	var next := b.play(m(4, 4))
	assert_ne(next, b)
	assert_eq(b.moves.size(), 0)
	assert_eq(b.field_owner(4, 4), R.NONE)
	assert_eq(next.field_owner(4, 4), R.CROSS)
	assert_eq(next.moves, PackedInt32Array([m(4, 4)]))


# --- Winning and tying a land -------------------------------------------------

func test_three_in_a_row_wins_a_land() -> void:
	var b := setup({0: [[0, 1], [4, 5]]}, 0, R.CROSS)
	var won := b.play(m(0, 2))
	assert_eq(won.land_owner[0], R.CROSS)
	assert_eq(won.winning_line_in(0), 0b000000111)
	assert_false(won.is_land_open(0))
	assert_eq(won.lands_won_by(R.CROSS), 0b1)


func test_won_land_takes_no_more_marks() -> void:
	var b := setup({0: [[0, 1, 2], [4, 5]]}, R.ANY_LAND, R.RING)
	assert_eq(b.land_owner[0], R.CROSS)
	assert_false(b.is_legal(m(0, 8)), "won land is closed even with empty fields")
	assert_false(b.playable_lands().has(0))


func test_full_land_with_no_line_is_tied() -> void:
	# X O X / X O O / O X . : cross plays field 8 to fill it with no line.
	var b := setup({3: [[0, 2, 3, 7], [1, 4, 5, 6]]}, 3, R.CROSS)
	var after := b.play(m(3, 8))
	assert_eq(after.land_owner[3], R.TIED)
	assert_eq(after.winning_line_in(3), 0)


func test_last_field_with_a_line_wins_rather_than_ties() -> void:
	# X O X / O X O / O X . : cross fills field 8 and makes the diagonal.
	var b := setup({5: [[0, 2, 4, 7], [1, 3, 5, 6]]}, 5, R.CROSS)
	var after := b.play(m(5, 8))
	assert_eq(after.land_owner[5], R.CROSS)


func test_a_tied_land_counts_for_nobody() -> void:
	var b := setup({3: [[0, 2, 3, 7, 8], [1, 4, 5, 6]]}, R.ANY_LAND, R.CROSS)
	assert_eq(b.land_owner[3], R.TIED)
	assert_eq(b.lands_won_by(R.CROSS), 0)
	assert_eq(b.lands_won_by(R.RING), 0)


# --- Sent to a closed land ---------------------------------------------------

func test_sent_to_a_won_land_frees_the_player() -> void:
	# Land 2 is won by ring. Cross plays field 2 of land 4, which would send to 2.
	var b := setup({2: [[], [0, 4, 8]], 4: [[], []]}, 4, R.CROSS)
	var after := b.play(m(4, 2))
	assert_eq(after.sent_to, R.ANY_LAND)
	assert_true(after.may_play_anywhere())
	assert_false(after.playable_lands().has(2), "the closed land stays closed")
	assert_eq(after.playable_lands().size(), 8)


func test_sent_to_a_full_land_frees_the_player() -> void:
	var b := setup({6: [[0, 2, 3, 7, 8], [1, 4, 5, 6]]}, 1, R.RING)
	assert_eq(b.land_owner[6], R.TIED)
	var after := b.play(m(1, 6))
	assert_eq(after.sent_to, R.ANY_LAND)
	for mv in after.legal_moves():
		assert_ne(R.land_of(mv), 6)


func test_win_a_land_and_send_to_a_closed_land_in_one_turn() -> void:
	# Land 7 is already tied. Cross wins land 0 with its bottom-middle field 7,
	# which sends ring to the closed land 7: ring may play anywhere open.
	var b := setup({
		0: [[1, 4], [0, 2]],
		7: [[0, 2, 3, 7, 8], [1, 4, 5, 6]],
	}, 0, R.CROSS)
	var after := b.play(m(0, 7))
	assert_eq(after.land_owner[0], R.CROSS, "the land is won")
	assert_eq(after.sent_to, R.ANY_LAND, "and the send is free")
	assert_false(after.playable_lands().has(0))
	assert_false(after.playable_lands().has(7))
	assert_eq(after.playable_lands().size(), 7)


func test_winning_a_land_with_its_own_field_frees_the_player() -> void:
	# Cross wins land 4 by playing its centre, which would send ring back to 4.
	var b := setup({4: [[0, 8], [1, 2]]}, 4, R.CROSS)
	var after := b.play(m(4, 4))
	assert_eq(after.land_owner[4], R.CROSS)
	assert_eq(after.sent_to, R.ANY_LAND)


# --- Winning and drawing the game -------------------------------------------

func test_three_lands_in_a_row_win_the_game() -> void:
	# Cross owns lands 0 and 1 and wins land 2 with field 2 of land 2.
	var b := setup({
		0: [[0, 1, 2], [3, 4]],
		1: [[0, 4, 8], [1, 2]],
		2: [[0, 1], [3, 4]],
	}, 2, R.CROSS)
	var after := b.play(m(2, 2))
	assert_eq(after.winner, R.CROSS)
	assert_eq(after.winning_lands, 0b000000111)
	assert_true(after.is_over())


func test_game_won_while_lands_are_still_open() -> void:
	var b := setup({
		0: [[0, 1, 2], [3, 4]],
		1: [[0, 4, 8], [1, 2]],
		2: [[0, 1], [3, 4]],
	}, 2, R.CROSS)
	var after := b.play(m(2, 2))
	assert_eq(after.winner, R.CROSS)
	var open := 0
	for land in 9:
		if after.is_land_open(land):
			open += 1
	assert_eq(open, 6, "six lands are still open")
	assert_eq(after.legal_moves().size(), 0, "but no move is legal")
	assert_eq(after.playable_lands().size(), 0)
	assert_false(after.is_legal(m(5, 0)))
	assert_false(after.may_play_anywhere())


func test_ring_can_win_the_game_on_a_diagonal() -> void:
	var b := setup({
		2: [[], [0, 1, 2]],
		4: [[], [3, 4, 5]],
		6: [[0, 1], [6, 7]],
	}, 6, R.RING)
	var after := b.play(m(6, 8))
	assert_eq(after.winner, R.RING)
	assert_eq(after.winning_lands, 0b001010100)


func test_every_land_closed_with_no_line_is_a_draw() -> void:
	# Owners laid out with no line of three for either player:
	#   X O X
	#   X O O
	#   O X ?   and the last land (8) ends tied.
	var win_x := [[0, 1, 2], [3, 4]]
	var win_o := [[3, 4], [0, 1, 2]]
	var b := setup({
		0: win_x, 1: win_o, 2: win_x,
		3: win_x, 4: win_o, 5: win_o,
		6: win_o, 7: win_x,
		8: [[0, 2, 3, 7], [1, 4, 5, 6]],
	}, 8, R.CROSS)
	# The last open field on the whole board.
	assert_eq(b.legal_moves(), PackedInt32Array([m(8, 8)]))
	var after := b.play(m(8, 8))
	assert_eq(after.land_owner[8], R.TIED)
	assert_eq(after.winner, R.TIED, "a draw")
	assert_eq(after.winning_lands, 0)
	assert_eq(after.legal_moves().size(), 0)


func test_last_open_field_that_wins_the_game() -> void:
	# Cross owns lands 2 and 5; land 8 has one field left, and cross filling it
	# completes land 8's diagonal and the right column of lands at once.
	var win_x := [[0, 1, 2], [3, 4]]
	var win_o := [[3, 4], [0, 1, 2]]
	var b := setup({
		0: win_o, 1: win_x, 2: win_x,
		3: win_x, 4: win_o, 5: win_x,
		6: win_o, 7: win_o,
		8: [[0, 4, 5, 6], [1, 2, 3, 7]],
	}, 8, R.CROSS)
	assert_eq(b.legal_moves(), PackedInt32Array([m(8, 8)]))
	var after := b.play(m(8, 8))
	assert_eq(after.land_owner[8], R.CROSS)
	assert_eq(after.winner, R.CROSS, "a win, not a draw, on the last field")
	assert_eq(after.winning_lands, 0b100100100)


# --- Whole games -------------------------------------------------------------

func test_random_games_keep_the_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	for game in 200:
		var b := XoriaBoard.new_game()
		var guard := 0
		while not b.is_over():
			var legal := b.legal_moves()
			assert_gt(legal.size(), 0, "a running game always has a legal move")
			if legal.is_empty():
				break
			for mv in legal:
				assert_true(b.is_legal(mv))
				if b.sent_to != R.ANY_LAND:
					assert_eq(R.land_of(mv), b.sent_to)
			var mover := b.to_move
			var mv := legal[rng.randi_range(0, legal.size() - 1)]
			var next := b.play(mv)
			assert_eq(next.field_owner(R.land_of(mv), R.field_of(mv)), mover)
			if not next.is_over():
				var target := R.field_of(mv)
				if next.is_land_open(target):
					assert_eq(next.sent_to, target)
				else:
					assert_eq(next.sent_to, R.ANY_LAND)
			b = next
			guard += 1
			if guard > 81:
				fail_test("a game ran past 81 moves")
				break
		assert_true(b.moves.size() <= 81)
		if b.winner == R.CROSS or b.winner == R.RING:
			assert_true(R.has_line(b.lands_won_by(b.winner)))
			assert_false(R.has_line(b.lands_won_by(R.other(b.winner))))
		elif b.winner == R.TIED:
			for land in 9:
				assert_false(b.is_land_open(land))
