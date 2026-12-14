extends GutTest
## Every computer level plays the rule toggles (issue #151): its moves stay
## legal with open won boards and most boards wins, and games end the way the
## board says.

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")

const ALL_ON := {"open_won_boards": true, "most_boards_wins": true}


## A player for the level that stops after a small, fixed amount of work, so
## the games are quick and replay exactly.
func quick(level: XoriaComputerLevels.Level, p_seed: int) -> XoriaComputerPlayer:
	var p := XoriaComputerLevels.make(level, p_seed)
	if level == XoriaComputerLevels.Level.STRONG:
		(p as XoriaMinimax).max_depth = 3
	if level != XoriaComputerLevels.Level.BEGINNER:
		p.work_limit = 300
	return p


func test_every_level_finishes_games_with_the_toggles_on() -> void:
	var levels := XoriaComputerLevels.Level.values()
	for i in levels.size():
		var level: XoriaComputerLevels.Level = levels[i]
		var other: XoriaComputerLevels.Level = levels[(i + 1) % levels.size()]
		for g in 2:
			var a := quick(level, i * 10 + g)
			var b := quick(other, i * 10 + g + 5)
			# play_game asserts that every move is legal on the board.
			var board := Match.play_game(a, b, 1000, ALL_ON) if g == 0 \
				else Match.play_game(b, a, 1000, ALL_ON)
			assert_true(board.is_over(), "%s finishes a game" % a.level_name)


func test_plays_on_in_a_won_land_when_sent_there() -> void:
	var board := XoriaBoard.new_game({"open_won_boards": true})
	# Ring takes the middle row of land 0; cross then sends ring back there.
	for mv in [0, 3, 27, 4, 36, 5, 45]:
		board = board.play(mv)
	assert_eq(board.sent_to, 0)
	for level in XoriaComputerLevels.Level.values():
		var p := quick(level, 7)
		var mv := p.think(board, 1000)
		assert_eq(mv / 9, 0, "%s plays in the won land it was sent to" % p.level_name)
		assert_true(board.is_legal(mv))


func test_sees_a_win_on_lands_at_the_end() -> void:
	# Most boards wins: the last empty field ends the game, and whoever has
	# more lands wins it. A side that is ahead takes the win.
	var board := ahead_on_lands_with_one_field_left()
	assert_not_null(board, "found a position to test")
	if board == null:
		return
	var me := board.to_move
	var state := XoriaAIState.from_board(board)
	var mv := state.legal_moves()[0]
	state.make(mv)
	assert_eq(state.winner, me, "the search state calls the full board a win")
	assert_eq(board.play(mv).winner, me, "and so does the board")


## Plays seeded random games with most boards wins (and no open won boards)
## until one reaches a single legal move that fills the last open land while
## the side to move is ahead on lands. null if none turns up.
func ahead_on_lands_with_one_field_left() -> XoriaBoard:
	var rng := RandomNumberGenerator.new()
	rng.seed = 151
	for game in 2000:
		var board := XoriaBoard.new_game({"most_boards_wins": true})
		while not board.is_over():
			var legal := board.legal_moves()
			if legal.size() == 1:
				var after := board.play(legal[0])
				if after.is_over() and after.winning_lands == 0 \
						and after.winner == board.to_move:
					return board
			board = board.play(legal[rng.randi_range(0, legal.size() - 1)])
	return null
