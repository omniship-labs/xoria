extends RefCounted
## Plays seeded matches on several threads at once, for the ladder (issue #39).
## Game g uses seeds seed_base + 2g and seed_base + 2g + 1, and the sides swap
## every game, so a match replays exactly whatever the thread count (with work
## limits; with time budgets the moves depend on the machine's speed).

const R = preload("res://core/rules.gd")
const Match = preload("res://tests/ai/match.gd")

var _make_a: Callable
var _make_b: Callable
var _games: int
var _seed_base: int
var _budget_ms: int
var _next: int = 0
var _result := {"a": 0, "b": 0, "tied": 0}
var _mutex := Mutex.new()


## Returns {a, b, tied}. budget_ms -1 gives each level its own budget.
static func run(make_a: Callable, make_b: Callable, games: int, seed_base: int,
		budget_ms: int, threads: int) -> Dictionary:
	var r := new()
	r._make_a = make_a
	r._make_b = make_b
	r._games = games
	r._seed_base = seed_base
	r._budget_ms = budget_ms
	var pool: Array[Thread] = []
	for t in maxi(threads, 1):
		var th := Thread.new()
		th.start(r._worker)
		pool.append(th)
	for th in pool:
		th.wait_to_finish()
	return r._result


func _worker() -> void:
	while true:
		_mutex.lock()
		var g := _next
		_next += 1
		_mutex.unlock()
		if g >= _games:
			return
		var a: XoriaComputerPlayer = _make_a.call(_seed_base + g * 2)
		var b: XoriaComputerPlayer = _make_b.call(_seed_base + g * 2 + 1)
		var a_side := R.CROSS if g % 2 == 0 else R.RING
		var board: XoriaBoard = Match.play_game(a, b, _budget_ms) if a_side == R.CROSS \
			else Match.play_game(b, a, _budget_ms)
		_mutex.lock()
		if board.winner == R.TIED:
			_result.tied += 1
		elif board.winner == a_side:
			_result.a += 1
		else:
			_result.b += 1
		_mutex.unlock()
