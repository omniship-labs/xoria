extends XoriaComputerPlayer
## A scripted player with habits, for Mirrow's tests (issue #40). Otherwise it
## plays like Beginner, from its seed.
## - As cross it always opens in the centre of the centre land (move 40).
## - When free to play anywhere later on, it picks land 0 if it is open.

var _pick: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Habits"


func _begin_search(legal: PackedInt32Array) -> void:
	_pick = _choose(legal)


func _choose(legal: PackedInt32Array) -> int:
	if _state.is_legal(40) and legal.size() == 81:
		return 40
	if _state.sent_to == R.ANY_LAND and _state.land_owner[0] == R.NONE:
		var empty := _state.empty_fields(0)
		for f in 9:
			if empty & (1 << f):
				return f
	for mv in legal:
		if _state.wins_land(mv):
			return mv
	return legal[rng.randi_range(0, legal.size() - 1)]


func _work() -> bool:
	return true


func _pick_move() -> int:
	return _pick
