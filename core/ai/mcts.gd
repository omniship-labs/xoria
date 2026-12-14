class_name XoriaMCTS
extends XoriaComputerPlayer
## Monte Carlo tree search (Game design, section 6): plays many quick random
## games from the position and picks the move that did best. It needs no
## hand-written score. Expert is this search with a time budget per move, and
## Mirrow is this search playing against your own habits.
##
## Each piece of work is one playout: walk down the tree by UCT, grow it by one
## position's moves, play randomly to the end, and count the result back up.
## The tree lives in flat arrays, so the search can stop after any playout and
## carry on in the next slice.

## How much UCT favours moves it hasn't tried much over moves that did well.
## 0.5 beat 1.2, 0.8 and 0.3 against Strong in seeded 40-game tests (#39).
var exploration: float = 0.5

## Per node of the tree.
var _nmove := PackedInt32Array()
var _parent := PackedInt32Array()
var _first := PackedInt32Array()
var _count := PackedInt32Array()
var _visits := PackedInt32Array()
## Results for the player who made the node's move: 1 a win, 0.5 a draw.
var _value := PackedFloat32Array()
var _mover := PackedByteArray()

## The side the search plays for (the side to move at the root).
var _me: int = R.CROSS
var _winning_now: int = -1


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "MCTS"


func _begin_search(legal: PackedInt32Array) -> void:
	_me = _state.to_move
	for arr in [_nmove, _parent, _first, _count, _visits, _mover]:
		arr.resize(0)
	_value.resize(0)
	_add_node(-1, -1, R.other(_me))
	_expand(0, legal)
	# A move that wins the game now needs no search.
	_winning_now = -1
	for mv in legal:
		_state.make(mv)
		var won := _state.winner == _me
		_state.unmake()
		if won:
			_winning_now = mv
			break


func _add_node(move: int, parent: int, mover: int) -> void:
	_nmove.append(move)
	_parent.append(parent)
	_first.append(-1)
	_count.append(0)
	_visits.append(0)
	_value.append(0.0)
	_mover.append(mover)


## Adds a child for every legal move, in a random order.
func _expand(node: int, legal: PackedInt32Array) -> void:
	var moves := legal.duplicate()
	for k in range(moves.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t := moves[k]
		moves[k] = moves[j]
		moves[j] = t
	_first[node] = _nmove.size()
	_count[node] = moves.size()
	var mover := _state.to_move
	for mv in moves:
		_add_node(mv, node, mover)


func _work() -> bool:
	if _winning_now >= 0:
		return true
	while not _out_of_time():
		_playout()
		work_done += 1
	return false


func _playout() -> void:
	var node := 0
	var made := 0
	while _count[node] > 0:
		node = _select(node)
		_state.make(_nmove[node])
		made += 1
	if not _state.is_over() and _visits[node] > 0:
		_expand(node, _state.legal_moves())
		node = _first[node]
		_state.make(_nmove[node])
		made += 1
	var winner := _state.winner
	var rolled := 0
	while winner == R.NONE:
		_state.make(_rollout_move())
		rolled += 1
		winner = _state.winner
	for i in rolled + made:
		_state.unmake()
	while node != -1:
		_visits[node] += 1
		if winner == R.TIED:
			_value[node] += 0.5
		elif winner == _mover[node]:
			_value[node] += 1.0
		node = _parent[node]


## Picks the child to walk down: one not tried yet, else the best by UCT.
func _select(node: int) -> int:
	var first := _first[node]
	var n := _count[node]
	if _state.to_move != _me:
		var predicted := _predicted_reply()
		if predicted >= 0:
			for c in range(first, first + n):
				if _nmove[c] == predicted:
					return c
	var log_n := log(float(_visits[node]))
	var best := first
	var best_score := -1.0
	for c in range(first, first + n):
		var v := _visits[c]
		if v == 0:
			return c
		var score := _value[c] / v + exploration * sqrt(log_n / v)
		if score > best_score:
			best_score = score
			best = c
	return best


## A move for the playout: a random open land it may play in, then a field
## that takes that land if there is one, else a random empty field.
func _rollout_move() -> int:
	if _state.to_move != _me:
		var predicted := _predicted_reply()
		if predicted >= 0:
			return predicted
	var land := _state.sent_to
	if land == R.ANY_LAND:
		land = _random_bit(_state.playable_lands())
	var empty := _state.empty_fields(land)
	# Take the land when the move is there: random games that miss free lands
	# say little about a position. A land already won (open won boards) has
	# nothing left to take.
	var mine: int = _state.cross[land] if _state.to_move == R.CROSS else _state.ring[land]
	var takes: int = XoriaAIState.completions[mine] & empty
	if takes and _state.land_owner[land] == R.NONE:
		return land * 9 + _random_bit(takes)
	return land * 9 + _random_bit(empty)


func _random_bit(pattern: int) -> int:
	var k := rng.randi_range(0, XoriaAIState.popcount[pattern] - 1)
	for i in 9:
		if pattern & (1 << i):
			if k == 0:
				return i
			k -= 1
	return -1


## The opponent's expected reply in the current search position, or -1 to let
## the search choose. Mirrow overrides this with your habits.
func _predicted_reply() -> int:
	return -1


## The most tried move at the root.
func _pick_move() -> int:
	if _winning_now >= 0:
		return _winning_now
	var first := _first[0]
	var best := _nmove[first]
	var most := -1
	for c in range(first, first + _count[0]):
		if _visits[c] > most:
			most = _visits[c]
			best = _nmove[c]
	return best


## How often each root move was tried and how well it did, for analysis and
## tests: {move: [visits, win rate]}.
func root_stats() -> Dictionary:
	var out := {}
	var first := _first[0]
	for c in range(first, first + _count[0]):
		var v := _visits[c]
		out[_nmove[c]] = [v, _value[c] / v if v > 0 else 0.0]
	return out
