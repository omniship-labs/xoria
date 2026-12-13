class_name XoriaBeginner
extends XoriaComputerPlayer
## Beginner (Game design, section 6): a random legal move, but it takes a land
## when it sees a move that wins one. Easy, for learning the rules. It needs no
## thinking time, so it answers at once whatever the budget.

var _pick: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Beginner"



func _begin_search(legal: PackedInt32Array) -> void:
	var winning := PackedInt32Array()
	for mv in legal:
		if _state.wins_land(mv):
			winning.append(mv)
	var pool := winning if not winning.is_empty() else legal
	_pick = pool[rng.randi_range(0, pool.size() - 1)]
	work_done = 1


func _work() -> bool:
	return true


func _pick_move() -> int:
	return _pick
