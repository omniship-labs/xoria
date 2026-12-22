extends GutTest
## Rule toggles (issue #9; Game design, section 1): most boards wins, open won
## boards and the swap rule, all off by default.

const R = preload("res://core/rules.gd")


func m(land: int, field: int) -> int:
	return R.move_of(land, field)


## A board set up by hand with these toggles.
func setup(toggles: Dictionary, marks: Dictionary, sent_to: int, to_move: int) -> XoriaBoard:
	var b := XoriaBoard.new_game(toggles)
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


func test_all_off_by_default() -> void:
	var b := XoriaBoard.new_game()
	assert_false(b.most_boards_wins)
	assert_false(b.open_won_boards)
	assert_false(b.swap_rule)
	var rec := XoriaRecord.new_game()
	assert_eq(rec.toggles, {"most_boards_wins": false, "open_won_boards": false, "swap_rule": false,
		"early_draw": false})


func test_toggles_carry_through_every_move() -> void:
	var rec := XoriaRecord.new_game({"open_won_boards": true, "swap_rule": true})
	rec.play(m(4, 4))
	rec.play(m(4, 0))
	assert_true(rec.board().open_won_boards)
	assert_true(rec.board().swap_rule)
	assert_false(rec.board().most_boards_wins)


# --- Most boards wins ------------------------------------------------------------

## Every land closed, no line of lands: cross owns 0, 2, 3, 7 and ring owns
## 1, 4, 5, 6 before land 8 is filled.
func _closing_draw(toggles: Dictionary, land8: Array) -> XoriaBoard:
	var win_x := [[0, 1, 2], [3, 4]]
	var win_o := [[3, 4], [0, 1, 2]]
	return setup(toggles, {
		0: win_x, 1: win_o, 2: win_x,
		3: win_x, 4: win_o, 5: win_o,
		6: win_o, 7: win_x,
		8: land8,
	}, 8, R.CROSS)


func test_most_boards_wins_breaks_a_draw() -> void:
	# Land 8 fills tied: 4 lands each, still a draw.
	var tied := _closing_draw({"most_boards_wins": true}, [[0, 2, 3, 7], [1, 4, 5, 6]])
	assert_eq(tied.play(m(8, 8)).winner, R.TIED, "equal counts stay a draw")
	# Cross takes land 8 with its last field (diagonal 0-4-8): 5 to 4, and no
	# line of lands (0, 2, 3, 7, 8).
	var b := _closing_draw({"most_boards_wins": true}, [[0, 4, 5], [1, 2, 3, 6, 7]])
	var after := b.play(m(8, 8))
	assert_eq(after.land_owner[8], R.CROSS)
	assert_eq(after.winner, R.CROSS, "more lands won")
	assert_eq(after.winning_lands, 0, "no line of lands")


func test_without_most_boards_wins_it_stays_a_draw() -> void:
	var b := _closing_draw({}, [[0, 4, 5], [1, 2, 3, 6, 7]])
	assert_eq(b.play(m(8, 8)).winner, R.TIED)


# --- Open won boards -------------------------------------------------------------

func test_a_won_land_stays_open_until_full() -> void:
	var b := setup({"open_won_boards": true}, {0: [[0, 1, 2], [4, 5]]}, 0, R.RING)
	assert_eq(b.land_owner[0], R.CROSS)
	assert_true(b.is_land_open(0))
	assert_true(b.is_legal(m(0, 8)), "a won land still takes marks")
	assert_true(b.playable_lands().has(0))


func test_a_won_land_keeps_its_owner() -> void:
	# Ring completes the middle row in a land cross already won.
	var b := setup({"open_won_boards": true}, {0: [[0, 1, 2, 6], [3, 4]]}, 0, R.RING)
	var after := b.play(m(0, 5))
	assert_eq(after.land_owner[0], R.CROSS, "won once, owned for good")
	assert_eq(after.lands_won_by(R.RING), 0)


func test_a_full_won_land_closes_but_stays_won() -> void:
	# X X X / O O X / X O . : ring fills the last field.
	var b := setup({"open_won_boards": true}, {0: [[0, 1, 2, 5, 6], [3, 4, 7]]}, 0, R.RING)
	var after := b.play(m(0, 8))
	assert_eq(after.land_owner[0], R.CROSS)
	assert_false(after.is_land_open(0), "full now")
	var full := setup({"open_won_boards": true},
		{0: [[0, 1, 2, 5, 6, 8], [3, 4, 7]], 3: [[], []]}, 3, R.RING)
	assert_eq(full.play(m(3, 0)).sent_to, R.ANY_LAND, "sent to a full land: play anywhere")


func test_sent_to_a_won_land_plays_there() -> void:
	var b := setup({"open_won_boards": true}, {0: [[0, 1, 2], [4, 5]], 3: [[], []]}, 3, R.RING)
	var after := b.play(m(3, 0))
	assert_eq(after.sent_to, 0, "a won land with room is where you're sent")
	var closed := setup({}, {0: [[0, 1, 2], [4, 5]], 3: [[], []]}, 3, R.RING).play(m(3, 0))
	assert_eq(closed.sent_to, R.ANY_LAND, "without the toggle, play anywhere")


func test_open_won_boards_random_games_end_properly() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for game in 60:
		var b := XoriaBoard.new_game({"open_won_boards": true, "most_boards_wins": game % 2 == 0})
		var guard := 0
		while not b.is_over() and guard < 81:
			var legal := b.legal_moves()
			assert_gt(legal.size(), 0, "a running game always has a legal move")
			if legal.is_empty():
				break
			var owners := b.land_owner.duplicate()
			b = b.play(legal[rng.randi_range(0, legal.size() - 1)])
			for land in 9:
				if owners[land] != R.NONE:
					assert_eq(b.land_owner[land], owners[land], "an owner never changes")
			guard += 1
		assert_true(b.is_over(), "every game ends within 81 moves")


# --- Swap rule ---------------------------------------------------------------------

func test_ring_may_swap_after_the_first_move_only() -> void:
	var b := XoriaBoard.new_game({"swap_rule": true})
	assert_false(b.can_swap(), "not before the first move")
	b = b.play(m(4, 4))
	assert_true(b.can_swap())
	var s := b.swap()
	assert_not_null(s)
	assert_true(s.swapped)
	assert_eq(s.to_move, R.RING, "the same mark moves next, played by the other person")
	assert_eq(s.moves, b.moves, "no mark changes")
	assert_false(s.can_swap(), "once only")
	var later := b.play(m(4, 0))
	assert_false(later.can_swap(), "not after the second move")


func test_no_swap_without_the_toggle() -> void:
	var b := XoriaBoard.new_game().play(m(4, 4))
	assert_false(b.can_swap())
	assert_null(b.swap())


func test_record_swap_undo_and_round_trip() -> void:
	var rec := XoriaRecord.new_game({"swap_rule": true})
	assert_false(rec.swap(), "nothing to swap yet")
	rec.play(m(4, 4))
	assert_true(rec.swap())
	rec.play(m(4, 0))
	var back := XoriaRecord.from_json(rec.to_json())
	assert_not_null(back)
	assert_true(back.board().swapped)
	assert_eq(back.moves(), rec.moves())
	assert_eq(rec.undo(), m(4, 0))
	assert_eq(rec.undo(), XoriaRecord.SWAP, "undo takes back the swap on its own")
	assert_false(rec.board().swapped)
	assert_true(rec.board().can_swap(), "and it can be chosen again")


func test_a_record_claiming_a_swap_it_could_not_make_is_refused() -> void:
	var rec := XoriaRecord.new_game()
	rec.play(m(4, 4))
	var data := rec.to_dict()
	data["swapped"] = true
	assert_null(XoriaRecord.from_dict(data), "swap rule was off")
