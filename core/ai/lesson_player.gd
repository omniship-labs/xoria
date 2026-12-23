class_name XoriaLessonPlayer
extends XoriaBeginner
## Wisp in the one-land lesson of a player's first game: it leaves the
## player's row open and never finishes its own while it has another field to
## play, so the player's first three in a row comes easily.

var _board: XoriaBoard


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Lesson"


func begin(board: XoriaBoard, budget_ms: int) -> void:
	_board = board
	super(board, budget_ms)


func _begin_search(legal: PackedInt32Array) -> void:
	var kind := PackedInt32Array()
	var harmless := PackedInt32Array()
	for mv in legal:
		var land := R.land_of(mv)
		var bit := 1 << R.field_of(mv)
		var ring := _board.to_move == R.RING
		var mine := _board.ring_bits[land] if ring else _board.cross_bits[land]
		var theirs := _board.cross_bits[land] if ring else _board.ring_bits[land]
		if R.has_line(mine | bit):
			continue
		harmless.append(mv)
		if not R.has_line(theirs | bit):
			kind.append(mv)
	var pool := kind if not kind.is_empty() else (harmless if not harmless.is_empty() else legal)
	_pick = pool[rng.randi_range(0, pool.size() - 1)]
	work_done = 1
