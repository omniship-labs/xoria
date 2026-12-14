extends GutTest
## Swap rule for the computer (issue #151): playing ring, it swaps when the
## first cross went into the middle land, and never when it may not.

const R = preload("res://core/rules.gd")

const SWAP_ON := {"swap_rule": true}


func test_swaps_when_the_first_cross_is_in_the_middle_land() -> void:
	for level in XoriaComputerLevels.Level.values():
		var p := XoriaComputerLevels.make(level, 1)
		for field in 9:
			var board := XoriaBoard.new_game(SWAP_ON).play(R.move_of(4, field))
			assert_true(p.wants_swap(board), "%s swaps after field %d of the middle land"
				% [p.level_name, field])


func test_keeps_its_side_for_any_other_opening() -> void:
	var p := XoriaComputerLevels.make(XoriaComputerLevels.Level.EXPERT, 1)
	for land in 9:
		if land == 4:
			continue
		var board := XoriaBoard.new_game(SWAP_ON).play(R.move_of(land, 4))
		assert_false(p.wants_swap(board), "no swap after an opening in land %d" % land)


func test_never_swaps_when_it_may_not() -> void:
	var p := XoriaComputerLevels.make(XoriaComputerLevels.Level.STRONG, 1)
	assert_false(p.wants_swap(XoriaBoard.new_game().play(40)), "swap rule off")
	assert_false(p.wants_swap(XoriaBoard.new_game(SWAP_ON)), "before the first move")
	var swapped := XoriaBoard.new_game(SWAP_ON).play(40).swap()
	assert_false(p.wants_swap(swapped), "already swapped")
	var later := XoriaBoard.new_game(SWAP_ON).play(40).play(36).play(4)
	assert_false(p.wants_swap(later), "only right after the first move")


func test_thinks_as_either_side_after_a_swap() -> void:
	var board := XoriaBoard.new_game(SWAP_ON).play(40).swap()
	for level in XoriaComputerLevels.Level.values():
		var p := XoriaComputerLevels.make(level, 3)
		p.work_limit = 200
		var mv := p.think(board, 1000)
		assert_true(board.is_legal(mv), "%s plays on after a swap" % p.level_name)


func test_mirrow_learns_the_first_mark_from_whoever_played_it() -> void:
	# The person opened as cross, then the computer swapped: the person now
	# plays ring, and the opening is theirs.
	var rec := XoriaRecord.new_game(SWAP_ON)
	rec.play(40)
	rec.swap()
	_play_out(rec)
	var profile := XoriaMirrowProfile.new()
	assert_true(profile.learn(rec, R.RING))
	assert_eq(profile.first_moves.get(40, 0), 1, "the opening counts as theirs")
	# The computer opened and the person swapped: the person plays cross now,
	# but the opening isn't theirs.
	var other := XoriaMirrowProfile.new()
	assert_true(other.learn(rec, R.CROSS))
	assert_eq(other.first_moves.get(40, 0), 0, "the computer's opening isn't counted")
	assert_eq(other.first_moves.size(), 1, "their first own move is")


func _play_out(rec: XoriaRecord) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 151
	while not rec.board().is_over():
		var legal := rec.board().legal_moves()
		rec.play(legal[rng.randi_range(0, legal.size() - 1)])
