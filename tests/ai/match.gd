extends RefCounted
## Plays seeded matches between computer players, for the AI tests.

const R = preload("res://core/rules.gd")


## Plays one game with these rule toggles. Returns the final board.
static func play_game(cross: XoriaComputerPlayer, ring: XoriaComputerPlayer,
		budget_ms: int = 0, toggles: Dictionary = {}) -> XoriaBoard:
	var board := XoriaBoard.new_game(toggles)
	while not board.is_over():
		var p := cross if board.to_move == R.CROSS else ring
		var mv := p.think(board, budget_ms if budget_ms >= 0 else budget_for(p))
		board = board.play(mv)
		assert(board != null, "%s played an illegal move" % p.level_name)
	return board


## Plays a match of games, swapping sides each game. make_a and make_b take a
## seed and return a player. Returns {a, b, tied}.
static func play_match(make_a: Callable, make_b: Callable, games: int,
		seed_base: int = 0, budget_ms: int = 0) -> Dictionary:
	var result := {"a": 0, "b": 0, "tied": 0}
	for g in games:
		var a: XoriaComputerPlayer = make_a.call(seed_base + g * 2)
		var b: XoriaComputerPlayer = make_b.call(seed_base + g * 2 + 1)
		var a_side := R.CROSS if g % 2 == 0 else R.RING
		var board := play_game(a, b, budget_ms) if a_side == R.CROSS \
			else play_game(b, a, budget_ms)
		if board.winner == R.TIED:
			result.tied += 1
		elif board.winner == a_side:
			result.a += 1
		else:
			result.b += 1
	return result


## The level's own time budget (used when a match passes a budget of -1).
static func budget_for(p: XoriaComputerPlayer) -> int:
	if p is XoriaExpert:
		return 1500
	if p is XoriaStrong:
		return 300
	if p is XoriaCasual:
		return 50
	return 0
