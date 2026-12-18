class_name XoriaCasual
extends XoriaMinimax
## Casual (Game design, section 6): a friendly opponent a new player can beat.
## It always takes a land it can win at once, but it looks ahead only one or
## two moves, and now and then it plays a hasty move without thinking. The
## score doesn't look at where a move sends the opponent, so it makes plain
## mistakes about that, as the design asks.

## Chance of looking two moves ahead (its move and the reply) instead of one.
## Only the two-move look sees that a move sends the opponent to a land they
## can take at once.
var deep_chance: float = 0.5
## Chance of a hasty move: it wins the game or takes a land at once if it can,
## and otherwise plays any legal move, like Beginner.
var slip_chance: float = 0.3

var _slip: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Casual"
	max_depth = 2


## 1 or 2 moves deep, picked at random for each move.
func _choose_depth() -> int:
	return 2 if rng.randf() < deep_chance else 1


func _begin_search(legal: PackedInt32Array) -> void:
	_slip = -1
	if rng.randf() < slip_chance:
		var me := _state.to_move
		var winning := PackedInt32Array()
		var game_wins := PackedInt32Array()
		for mv in legal:
			if _state.wins_land(mv):
				winning.append(mv)
				_state.make(mv)
				if _state.winner == me:
					game_wins.append(mv)
				_state.unmake()
		var pool := game_wins if not game_wins.is_empty() \
			else winning if not winning.is_empty() else legal
		_slip = pool[rng.randi_range(0, pool.size() - 1)]
		depth_reached = 0
		work_done = 1
		return
	super(legal)


func _work() -> bool:
	if _slip != -1:
		return true
	return super()


func _pick_move() -> int:
	if _slip != -1:
		return _slip
	return super()
