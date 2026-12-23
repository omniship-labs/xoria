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
##
## With the swap rule on, the computer may switch sides after the person's
## first cross (XoriaComputerPlayer.wants_swap); the person then plays ring.
##
## Mirrow (feature 9) learns from every finished game against the computer,
## whatever the level, and its profile stays in the save folder on the device.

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
## Where Mirrow's profile is kept (tests point it elsewhere).
var profile_path := XoriaMirrowProfile.DEFAULT_PATH
## Mirrow's profile, loaded the first time it's needed.
var profile: XoriaMirrowProfile
## Phones give Expert and Mirrow a shorter budget.
var on_phone := OS.has_feature("mobile") or OS.has_feature("web_android") \
	or OS.has_feature("web_ios")

## The position the current task thinks about, by its moves.
var _task_moves := PackedInt32Array()
var _started_msec := 0
var _thinking := false


var _learned_this_game := false


func _init(s: XoriaGameSession) -> void:
	session = s
	session.started.connect(func(_b: XoriaBoard) -> void: _learned_this_game = false)
	session.game_ended.connect(func(_w: int, _l: int, _b: XoriaBoard) -> void: learn())


## A new player for the session's level. Call at the start of each game.
func new_game(p_seed: int = randi()) -> void:
	cancel()
	player = null
	if session.is_vs_computer():
		if session.is_lesson():
			player = XoriaLessonPlayer.new(p_seed)
			return
		var mirrow := session.computer_level == XoriaComputerLevels.Level.MIRROW
		player = XoriaComputerLevels.make(session.computer_level, p_seed,
			mirrow_profile() if mirrow else null)


## Mirrow's profile, loaded from the save folder (a new one if there is none).
func mirrow_profile() -> XoriaMirrowProfile:
	if profile == null:
		profile = XoriaMirrowProfile.load_from(profile_path)
	return profile


## Mirrow learns from a finished game against the computer, once per game, and
## saves at once. Unfinished games teach it nothing.
func learn() -> bool:
	if _learned_this_game or not session.is_vs_computer() or not session.board().is_over():
		return false
	var you := session.seat_marks[1 - session.computer_seat]
	if not mirrow_profile().learn(session.record, you):
		return false
	_learned_this_game = true
	var err := profile.save(profile_path)
	if err != OK:
		push_warning("Couldn't save what Mirrow learned (error %d)" % err)
	return true


## How many finished games Mirrow has learned from.
func mirrow_games() -> int:
	return mirrow_profile().games_learned


## Forget (feature 9): deletes Mirrow's saved profile. A game in progress keeps
## playing as it was and teaches the new profile nothing; the next game starts
## fresh.
func forget_mirrow() -> void:
	XoriaMirrowProfile.forget(profile_path)
	profile = null
	_learned_this_game = true


func is_thinking() -> bool:
	return _thinking


## The thinking time for each move, in milliseconds.
func budget_ms() -> int:
	if budget_override_ms >= 0:
		return budget_override_ms
	var mirrow := session.computer_level == XoriaComputerLevels.Level.MIRROW
	return XoriaComputerLevels.budget_ms(session.computer_level, on_phone,
		mirrow_profile() if mirrow else null)


## Call once per frame. may_place: whether a mark may go down now (no flight,
## no mark rising, no menu). Returns the move it played, or -1.
func update(may_place: bool) -> int:
	if player == null or not session.is_computer_turn():
		cancel()
		return -1
	var b := session.board()
	# Swap rule: right after the first cross, the computer may take it
	# instead of answering. It decides once the view has settled.
	if task == null and b.can_swap() and player.wants_swap(b):
		if may_place:
			session.computer_swap()
		return -1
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
