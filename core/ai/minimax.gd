class_name XoriaMinimax
extends XoriaComputerPlayer
## Minimax with alpha-beta pruning and a hand-written score (Game design,
## section 6). Casual and Strong are this search with different depths and
## scores.
##
## The search deepens one move at a time (1, 2, 3 ... up to max_depth) and keeps
## the best move of the last depth it finished, so running out of time still
## gives a sound move. It keeps its own stack instead of calling itself, so it
## can stop after any position and carry on in the next slice.

const WIN := 1000000
const INF := 1 << 30
const PENDING := 1 << 40

## Score weights (Game design, section 6, "The score").
const LAND := 100
const CENTRE_LAND := 25
const CORNER_LAND := 10
const BIG_THREAT := 70
const SMALL_THREAT := 6
const CENTRE_BIT := 1 << 4
const CORNERS := 0b101000101

## The deepest the search goes, in single moves (plies).
var max_depth: int = 3
## The depth reached by the last finished pass, for tests and tuning.
var depth_reached: int = 0

var _root_moves: PackedInt32Array
var _target_depth: int = 0
var _depth: int = 0
var _ply: int = 0
var _mv: Array[PackedInt32Array] = []
var _i := PackedInt32Array()
var _alpha := PackedInt32Array()
var _beta := PackedInt32Array()
var _best := PackedInt32Array()
var _iter_best: int = -1
var _done_best: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Minimax"


## How deep to search this move. Levels override this (Casual varies it).
func _choose_depth() -> int:
	return max_depth


func _begin_search(legal: PackedInt32Array) -> void:
	# Shuffle first, so equal moves are broken at random (from the seed).
	var moves := legal.duplicate()
	for k in range(moves.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t := moves[k]
		moves[k] = moves[j]
		moves[j] = t
	_root_moves = _ordered(moves)
	_target_depth = _choose_depth()
	_done_best = -1
	depth_reached = 0
	_start_depth(1)


func _start_depth(d: int) -> void:
	_depth = d
	_ply = 0
	_mv.resize(d + 1)
	_i.resize(d + 1)
	_alpha.resize(d + 1)
	_beta.resize(d + 1)
	_best.resize(d + 1)
	if _done_best != -1:
		# The best move of the last pass goes first: it prunes the most.
		var moves := PackedInt32Array([_done_best])
		for mv in _root_moves:
			if mv != _done_best:
				moves.append(mv)
		_root_moves = moves
	_mv[0] = _root_moves
	_i[0] = 0
	_alpha[0] = -INF
	_beta[0] = INF
	_best[0] = -INF
	_iter_best = -1


func _work() -> bool:
	while true:
		var p := _ply
		if _i[p] < _mv[p].size():
			_state.make(_mv[p][_i[p]])
			work_done += 1
			_ply = p + 1
			var leaf := _enter(_ply, -_beta[p], -_alpha[p])
			if leaf != PENDING:
				_state.unmake()
				_ply = p
				_returned(p, -leaf)
			if work_done & 63 == 0 and _out_of_time():
				return false
		elif p == 0:
			_done_best = _iter_best
			depth_reached = _depth
			# Stop at the target depth, or once a forced win or loss is seen.
			if _depth >= _target_depth or absi(_best[0]) >= WIN - 100:
				return true
			_start_depth(_depth + 1)
		else:
			var v := _best[p]
			_state.unmake()
			_ply = p - 1
			_returned(p - 1, -v)
	return true


## Sets up the position at this ply, or returns its score when it is a leaf.
func _enter(ply: int, alpha: int, beta: int) -> int:
	if _state.winner != R.NONE:
		if _state.winner == R.TIED:
			return 0
		# The player who just moved won: a loss for the side to move, and a
		# quicker win scores higher.
		return -(WIN - ply)
	if ply >= _depth:
		return _evaluate()
	_mv[ply] = _ordered(_state.legal_moves())
	_i[ply] = 0
	_alpha[ply] = alpha
	_beta[ply] = beta
	_best[ply] = -INF
	return PENDING


func _returned(p: int, score: int) -> void:
	if score > _best[p]:
		_best[p] = score
		if p == 0:
			_iter_best = _mv[0][_i[0]]
	if score > _alpha[p]:
		_alpha[p] = score
	_i[p] += 1
	if _alpha[p] >= _beta[p]:
		_i[p] = _mv[p].size()


## Moves that win a land go first; they are the likeliest best moves.
func _ordered(moves: PackedInt32Array) -> PackedInt32Array:
	var first := PackedInt32Array()
	var rest := PackedInt32Array()
	for mv in moves:
		if _state.wins_land(mv):
			first.append(mv)
		else:
			rest.append(mv)
	first.append_array(rest)
	return first


func _pick_move() -> int:
	if _iter_best != -1:
		# A deeper pass that has already searched last pass's best move fully
		# only replaces it with a move it proved better.
		return _iter_best
	if _done_best != -1:
		return _done_best
	return _root_moves[0]


## The score of the position for the side to move.
func _evaluate() -> int:
	var score := _side_score(R.CROSS) - _side_score(R.RING)
	if _state.to_move == R.RING:
		score = -score
	return score


## What one side has on the board: lands won (the centre and corners count
## more), two lands in a row with the third still open, and two in a row
## inside open lands.
func _side_score(player: int) -> int:
	var s := _state
	var comp := XoriaAIState.completions
	var pop := XoriaAIState.popcount
	var lands: int = s.cross_lands if player == R.CROSS else s.ring_lands
	var open := R.FULL & ~s.closed_lands
	var v := pop[lands] * LAND
	v += pop[lands & CENTRE_BIT] * CENTRE_LAND + pop[lands & CORNERS] * CORNER_LAND
	v += pop[comp[lands] & open] * BIG_THREAT
	for land in 9:
		if open & (1 << land) == 0:
			continue
		var mine: int = s.cross[land] if player == R.CROSS else s.ring[land]
		var empty: int = R.FULL & ~(s.cross[land] | s.ring[land])
		v += pop[comp[mine] & empty] * SMALL_THREAT
	return v
