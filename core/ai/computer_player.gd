class_name XoriaComputerPlayer
extends RefCounted
## The one interface every computer level answers (Technical design, Computer
## players): think(board, time budget) returns a move.
##
## A search can also run in slices, so the web build (no threads) thinks a few
## milliseconds each frame and never stutters:
##
##     player.begin(board, budget_ms)
##     # each frame:
##     if player.step(4):
##         var move := player.best_move()
##
## The time budget counts only the time spent inside step(), so a level plays
## equally well in slices and in one go; in slices it takes longer by the clock.
##
## Every level takes a random seed. With a work limit set (nodes or playouts
## instead of milliseconds), the same seed and position always give the same
## move, so tests can replay a game exactly.

const R = preload("res://core/rules.gd")

## The land in the middle of the grid.
const MIDDLE_LAND := 4

## Name shown to the team and in tests, such as "Beginner".
var level_name: String = "Computer"
## The random seed this player was given.
var seed_value: int = 0
## When above 0, the search stops after this much work (nodes or playouts,
## depending on the level) and ignores the clock. Used for exact replays.
var work_limit: int = 0
## Work done in the last think (nodes or playouts), for tests and tuning.
var work_done: int = 0
## Thinking time spent so far in the current think, in microseconds.
var time_spent_usec: int = 0

var rng := RandomNumberGenerator.new()

var _state: XoriaAIState
var _budget_usec: int = 0
var _deadline_usec: int = 0
var _done: bool = true
var _move: int = -1
var _cancelled: bool = false


func _init(p_seed: int = 0) -> void:
	set_seed(p_seed)


func set_seed(p_seed: int) -> void:
	seed_value = p_seed
	rng.seed = hash(p_seed)


## Thinks about the position for up to budget_ms of thinking time and returns
## a legal move, or -1 when the game is over.
func think(board: XoriaBoard, budget_ms: int) -> int:
	begin(board, budget_ms)
	while not step(budget_ms + 1000):
		pass
	return best_move()


## Starts thinking about a position. Follow with step() until it returns true.
func begin(board: XoriaBoard, budget_ms: int) -> void:
	_state = XoriaAIState.from_board(board)
	_budget_usec = maxi(budget_ms, 1) * 1000
	time_spent_usec = 0
	work_done = 0
	_cancelled = false
	_done = false
	_move = -1
	var legal := _state.legal_moves()
	if legal.is_empty():
		_done = true
		return
	if legal.size() == 1:
		_move = legal[0]
		_done = true
		return
	_move = legal[0]
	_begin_search(legal)


## Thinks for up to slice_ms. Returns true once the move is ready.
func step(slice_ms: int) -> bool:
	if _done:
		return true
	var start := Time.get_ticks_usec()
	if work_limit > 0:
		_deadline_usec = start + maxi(slice_ms, 1) * 1000
		# Exact replays: the clock may pause the search, never end it.
	else:
		var left := _budget_usec - time_spent_usec
		_deadline_usec = start + mini(maxi(slice_ms, 1) * 1000, left)
	var finished := _work()
	time_spent_usec += Time.get_ticks_usec() - start
	var used_up := work_done >= work_limit if work_limit > 0 else time_spent_usec >= _budget_usec
	if finished or _cancelled or used_up:
		_move = _pick_move()
		_done = true
	return _done


## True once the move is ready.
func is_done() -> bool:
	return _done


## The chosen move once step() has returned true (until then, the best so far).
func best_move() -> int:
	if _done:
		return _move
	return _pick_move()


## Stops thinking. The move picked so far stays available from best_move().
func cancel() -> void:
	_cancelled = true


## True when the current slice or the whole budget is used up, or the search
## was cancelled. Searches call this every few hundred nodes.
func _out_of_time() -> bool:
	if _cancelled:
		return true
	if work_limit > 0 and work_done >= work_limit:
		return true
	return Time.get_ticks_usec() >= _deadline_usec


## Swap rule: whether the computer, playing ring, switches sides after
## cross's first move. One simple rule for every level for now: it takes
## the cross when the first mark went into the middle land, the strongest
## opening. Personalities may override this. When the person swaps instead,
## the computer just plays the other mark; nothing to decide.
func wants_swap(board: XoriaBoard) -> bool:
	return board.can_swap() and R.land_of(board.moves[0]) == MIDDLE_LAND


## Overridden by each level ---------------------------------------------------

## Sets up a search of _state, which has at least two legal moves.
func _begin_search(_legal: PackedInt32Array) -> void:
	pass


## Searches until _out_of_time(). Returns true when the search has finished on
## its own (it has nothing more to learn about the position).
func _work() -> bool:
	return true


## The move to play given the search so far. Must be legal in the position.
func _pick_move() -> int:
	return _move
