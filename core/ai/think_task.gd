class_name XoriaThinkTask
extends RefCounted
## Runs one computer move without stutter (Technical design, Computer players):
## on a worker thread on desktop and phones, and in small slices each frame in
## the web build, which has no threads. The game layer starts it as the drone
## flight begins and calls poll() every frame until it returns true.
##
##     var task := XoriaThinkTask.new(player, board, budget_ms)
##     # each frame:
##     if task.poll():
##         play(task.move)
##
## Going to the background just stops the polls; the thread keeps thinking, and
## the sliced search resumes with the next poll. Undo during the computer's turn
## calls cancel() and throws the task away.

## How much thinking each frame gets when there are no threads, in milliseconds.
const WEB_SLICE_MS := 4

## The move, once poll() has returned true; -1 before that.
var move: int = -1
## Whether this task runs on a thread (false means slices on the caller's frame).
var threaded: bool = false

var _player: XoriaComputerPlayer
var _thread: Thread
var _done: bool = false
var _finished_flag: bool = false
var _mutex := Mutex.new()


## use_thread: true or false to force a mode; leave out to pick by platform.
func _init(player: XoriaComputerPlayer, board: XoriaBoard, budget_ms: int,
		use_thread: Variant = null) -> void:
	_player = player
	threaded = can_use_threads() if use_thread == null else bool(use_thread)
	_player.begin(board, budget_ms)
	if _player.is_done():
		_finish()
		return
	if threaded:
		_thread = Thread.new()
		_thread.start(_run_thread)


## False in the web build, which is exported without threads.
static func can_use_threads() -> bool:
	return not OS.has_feature("web")


## Call once per frame. Returns true once the move is ready.
func poll(slice_ms: int = WEB_SLICE_MS) -> bool:
	if _done:
		return true
	if threaded:
		_mutex.lock()
		var ready := _finished_flag
		_mutex.unlock()
		if ready:
			_thread.wait_to_finish()
			_finish()
	elif _player.step(slice_ms):
		_finish()
	return _done


func is_done() -> bool:
	return _done


## Stops the search early. poll() then returns true with the best move so far.
func cancel() -> void:
	_player.cancel()


## Blocks until the move is ready (for tests and tools, never in a frame).
func wait() -> int:
	while not poll(50):
		OS.delay_msec(1)
	return move


## A search thread must never outlive its task. If the app is closed from the
## app switcher mid-search, the tree is torn down while the thread still runs;
## stop the search and join it first so teardown cannot touch freed objects.
func _notification(what: int) -> void:
	# Inline, not shutdown(): the object is already going away here, so calling
	# its own methods fails with a null instance.
	if what == NOTIFICATION_PREDELETE and _thread != null and _thread.is_started():
		if _player != null:
			_player.cancel()
		_thread.wait_to_finish()


## Stops the search and joins the thread, if it is still running. Safe to call
## more than once.
func shutdown() -> void:
	if _thread != null and _thread.is_started():
		_player.cancel()
		_thread.wait_to_finish()


func _run_thread() -> void:
	while not _player.step(50):
		pass
	_mutex.lock()
	_finished_flag = true
	_mutex.unlock()


func _finish() -> void:
	move = _player.best_move()
	_done = true
