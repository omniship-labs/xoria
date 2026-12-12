extends GutTest
## Game record and undo (issue #10, feature 11): records survive save and load,
## and undo after a land win restores the land exactly.

const R = preload("res://core/rules.gd")
const SAVE := "user://test_record.json"


func after_each() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(SAVE)


func random_record(seed_value: int, max_moves: int = 81) -> XoriaRecord:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rec := XoriaRecord.new_game()
	while not rec.board().is_over() and rec.move_count() < max_moves:
		var legal := rec.board().legal_moves()
		rec.play(legal[rng.randi_range(0, legal.size() - 1)])
	return rec


func same_board(a: XoriaBoard, b: XoriaBoard) -> bool:
	return a.cross_bits == b.cross_bits and a.ring_bits == b.ring_bits \
		and a.land_owner == b.land_owner and a.sent_to == b.sent_to \
		and a.to_move == b.to_move and a.winner == b.winner \
		and a.winning_lands == b.winning_lands and a.moves == b.moves


func test_new_record_is_empty() -> void:
	var rec := XoriaRecord.new_game()
	assert_eq(rec.move_count(), 0)
	assert_false(rec.can_undo())
	assert_eq(rec.undo(), -1)
	for key in rec.toggles:
		assert_false(rec.toggles[key], "%s is off by default" % key)


func test_illegal_move_changes_nothing() -> void:
	var rec := XoriaRecord.new_game()
	assert_true(rec.play(R.move_of(0, 2)))
	assert_false(rec.play(R.move_of(5, 5)))
	assert_eq(rec.move_count(), 1)


func test_undo_takes_back_one_move() -> void:
	var rec := XoriaRecord.new_game()
	rec.play(R.move_of(4, 4))
	rec.play(R.move_of(4, 0))
	assert_eq(rec.undo(), R.move_of(4, 0))
	assert_eq(rec.move_count(), 1)
	assert_eq(rec.board().to_move, R.RING)
	assert_eq(rec.board().sent_to, 4)
	assert_eq(rec.board().field_owner(4, 0), R.NONE)


func test_undo_after_a_land_win_restores_the_land_exactly() -> void:
	# Play random games and undo each land-winning move: the board must match
	# the one before the move in every detail.
	for s in 50:
		var rec := random_record(1000 + s)
		var n := rec.move_count()
		for i in range(n, 0, -1):
			var before := rec.board_at(i - 1).duplicate_board()
			var after := rec.board()
			var closed_a_land := false
			for land in 9:
				if before.land_owner[land] != after.land_owner[land]:
					closed_a_land = true
			rec.undo()
			assert_true(same_board(rec.board(), before),
				"seed %d, undo of move %d (closed a land: %s)" % [s, i, closed_a_land])
		assert_eq(rec.move_count(), 0)


func test_undo_after_game_over_reopens_the_game() -> void:
	var rec := random_record(7)
	assert_true(rec.board().is_over())
	rec.undo()
	assert_false(rec.board().is_over())
	assert_gt(rec.board().legal_moves().size(), 0)


func test_json_round_trip() -> void:
	for s in 30:
		var rec := random_record(500 + s, 10 + s * 2)
		rec.toggles["swap_rule"] = s % 2 == 0
		var back := XoriaRecord.from_json(rec.to_json())
		assert_not_null(back)
		assert_eq(back.moves(), rec.moves())
		assert_eq(back.toggles, rec.toggles)
		assert_true(same_board(back.board(), rec.board()))


func test_record_survives_save_and_load() -> void:
	var rec := random_record(42)
	assert_eq(rec.save_to(SAVE), OK)
	var back := XoriaRecord.load_from(SAVE)
	assert_not_null(back)
	assert_true(same_board(back.board(), rec.board()))
	assert_eq(back.board().winner, rec.board().winner)


func test_loaded_record_can_undo() -> void:
	var rec := random_record(43, 20)
	var back := XoriaRecord.from_json(rec.to_json())
	assert_eq(back.undo(), rec.moves()[-1])
	assert_eq(back.move_count(), 19)


func test_bad_records_are_refused() -> void:
	assert_null(XoriaRecord.from_json("not json"))
	assert_null(XoriaRecord.from_json("[]"))
	assert_null(XoriaRecord.from_dict({"format": "other", "version": 1, "moves": []}))
	assert_null(XoriaRecord.from_dict({"format": "xoria-record", "version": 99, "moves": []}))
	# The second move breaks the send to land 2.
	assert_null(XoriaRecord.from_dict({"format": "xoria-record", "version": 1, "moves": [2, 50]}))
	assert_null(XoriaRecord.from_dict({"format": "xoria-record", "version": 1, "moves": ["x"]}))
	assert_null(XoriaRecord.load_from("user://does_not_exist.json"))


func test_board_at_steps_through_a_game() -> void:
	var rec := random_record(9)
	for i in rec.move_count() + 1:
		assert_eq(rec.board_at(i).moves.size(), i)
