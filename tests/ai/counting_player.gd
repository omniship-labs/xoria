extends XoriaComputerPlayer
## A test level for the think interface: each unit of work is one random legal
## move drawn from the seeded generator, and the last draw is the move it plays.
## Lets the interface tests check slicing, budgets, seeds and cancelling
## without depending on any real level.

var _legal: PackedInt32Array
var _pick: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Counting"


func _begin_search(legal: PackedInt32Array) -> void:
	_legal = legal
	_pick = legal[0]


func _work() -> bool:
	while not _out_of_time():
		_pick = _legal[rng.randi_range(0, _legal.size() - 1)]
		work_done += 1
		# A little real work, so a slice takes measurable time.
		for i in 50:
			_state.make(_pick)
			_state.unmake()
	return false


func _pick_move() -> int:
	return _pick
