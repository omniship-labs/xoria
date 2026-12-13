class_name XoriaComputerTurn
extends RefCounted
## Plays the computer's turns against the person (issue #41, feature 8). No
## nodes: main.gd calls update() every frame and says whether a move may go
## down now.
##
## The computer starts thinking as soon as its turn begins, so it thinks while
## the drone flies to its land, and places its mark once the flight and the
## last mark have settled and it has thought for at least MIN_THINK_MS (so a
## quick level still looks like it considered the move).
##
## Undo during its turn cancels the search and drops it. Going to the
## background just stops the frames: a threaded search keeps going and the
## sliced web search carries on with the next update(), so thinking resumes
## where it was.

## The computer started or stopped thinking.
signal thinking_changed(on: bool)

## The shortest time the computer seems to think, in milliseconds.
const MIN_THINK_MS := 700

var session: XoriaGameSession
var player: XoriaComputerPlayer
var task: XoriaThinkTask
## Overrides for tests: the shortest think, the thinking budget (-1: the
## level's own), and threads (null: by platform).
var min_think_ms := MIN_THINK_MS
var budget_override_ms := -1
var use_thread: Variant = null
## Phones give Expert and Mirrow a shorter budget.
var on_phone := OS.has_feature("mobile") or OS.has_feature("web_android") \
	or OS.has_feature("web_ios")

## The position the current task thinks about, by its moves.
var _task_moves := PackedInt32Array()
var _started_msec := 0
var _thinking := false


func _init(s: XoriaGameSession) -> void:
	session = s


## A new player for the session's level. Call at the start of each game.
func new_game(p_seed: int = randi()) -> void:
	cancel()
	player = null
	if session.is_vs_computer():
		player = XoriaComputerLevels.make(session.computer_level, p_seed)


func is_thinking() -> bool:
	return _thinking


## The thinking time for each move, in milliseconds.
func budget_ms() -> int:
	if budget_override_ms >= 0:
		return budget_override_ms
	return XoriaComputerLevels.budget_ms(session.computer_level, on_phone)


## Call once per frame. may_place: whether a mark may go down now (no flight,
## no mark rising, no menu). Returns the move it played, or -1.
func update(may_place: bool) -> int:
	if player == null or not session.is_computer_turn():
		cancel()
		return -1
	var b := session.board()
	if task == null or _task_moves != b.moves:
		_start(b)
	if not task.poll():
		return -1
	if not may_place or Time.get_ticks_msec() - _started_msec < min_think_ms:
		return -1
	var mv := task.move
	_clear()
	if not session.play(mv):
		push_error("The computer chose an illegal move %d" % mv)
		return -1
	return mv


## Stops thinking and throws the search away (Undo, leaving the game).
func cancel() -> void:
	if task != null:
		task.cancel()
		# A threaded search stops within one step; wait so the thread ends.
		task.wait()
	_clear()


func _start(b: XoriaBoard) -> void:
	cancel()
	_task_moves = b.moves.duplicate()
	_started_msec = Time.get_ticks_msec()
	task = XoriaThinkTask.new(player, b, budget_ms(), use_thread)
	_set_thinking(true)


func _clear() -> void:
	task = null
	_task_moves = PackedInt32Array()
	_set_thinking(false)


func _set_thinking(on: bool) -> void:
	if _thinking == on:
		return
	_thinking = on
	thinking_changed.emit(on)
