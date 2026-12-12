extends GutTest
## GameSession: what the scenes hear about a game.

const R = preload("res://core/rules.gd")

var s: XoriaGameSession


func before_each() -> void:
	s = XoriaGameSession.new()
	watch_signals(s)


func test_start_announces_the_first_turn() -> void:
	s.start()
	assert_signal_emitted(s, "started")
	assert_signal_emitted(s, "turn_changed")
	assert_eq(s.board().to_move, R.CROSS)
	assert_eq(s.seat_to_move(), 0, "Player 1 plays cross and starts")


func test_a_move_is_announced_then_the_next_turn() -> void:
	s.start()
	assert_true(s.play(R.move_of(4, 2)))
	assert_signal_emitted_with_parameters(s, "move_played", [R.move_of(4, 2), R.CROSS, s.board()])
	assert_signal_emit_count(s, "turn_changed", 2)
	assert_eq(s.board().sent_to, 2)


func test_illegal_move_is_refused_quietly() -> void:
	s.start()
	s.play(R.move_of(4, 2))
	assert_false(s.play(R.move_of(0, 0)))
	assert_signal_emit_count(s, "move_played", 1)


func test_land_closed_and_game_ended() -> void:
	s.start()
	# Play a seeded random game to the end and count what was announced.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	while not s.board().is_over():
		var legal := s.board().legal_moves()
		s.play(legal[rng.randi_range(0, legal.size() - 1)])
	var closed := 0
	for land in 9:
		if not s.board().is_land_open(land):
			closed += 1
	assert_signal_emit_count(s, "land_closed", closed)
	assert_signal_emit_count(s, "game_ended", 1)


func test_rematch_starts_clean_with_the_other_player_first() -> void:
	s.start()
	s.play(R.move_of(4, 4))
	s.rematch()
	assert_eq(s.record.move_count(), 0)
	assert_eq(s.seat_to_move(), 1, "Player 2 now plays cross and starts")
	assert_eq(s.seat_marks, [R.RING, R.CROSS] as Array[int])
	s.rematch()
	assert_eq(s.seat_to_move(), 0, "and back again")


func test_undo_takes_back_one_move() -> void:
	s.start()
	assert_false(s.undo())
	s.play(R.move_of(4, 4))
	s.play(R.move_of(4, 1))
	assert_true(s.undo())
	assert_signal_emitted_with_parameters(s, "undone", [R.move_of(4, 1), s.board()])
	assert_eq(s.board().to_move, R.RING)
	assert_eq(s.board().sent_to, 4)
