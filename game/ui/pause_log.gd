class_name XoriaPauseLog
extends Node
## Finds the pauses in real play (issue #71). The performance check (performance_check.gd)
## times what it sets up itself; this watches the game as it is played, for as
## long as the frame meter shows, and keeps the longest frames: when each came,
## what the game was doing and what had just happened. The performance check puts them
## in its report.
##
## Like the meter it is for measuring, not for players, and nothing runs until
## it is asked for.

## A frame is a pause when it takes this long, in milliseconds, and this many
## times what frames were taking just before it.
const PAUSE_MS := 50.0
const TIMES_USUAL := 1.5
## How many pauses are kept, and how long after something happened a pause is
## put down to it, in seconds.
const KEPT := 8
const BLAME := 0.6
## How quickly the usual frame follows the frames.
const FOLLOW := 0.1

## What the game is doing now, in a word or two; empty when it isn't playing,
## so those frames aren't counted. main.gd sets it.
var doing := func() -> String: return ""
var recording := false:
	set = _set_recording
## One entry per thing the game was doing: { frames, total_ms, longest_ms, pauses }.
var spent := {}
## The longest pauses, longest first: { ms, code_ms, at, doing, after, shaders }.
var pauses: Array[Dictionary] = []

var _began := 0
var _last := 0
var _usual := 0.0
var _noted := ""
var _noted_at := 0
var _code_from := 0
var _code_usec := 0
var _shaders := 0


func _init() -> void:
	name = "PauseLog"


func _ready() -> void:
	set_process(recording)


func _set_recording(on: bool) -> void:
	if on == recording:
		return
	recording = on
	set_process(on)
	if on:
		clear()
		get_tree().process_frame.connect(_code_starts)
		RenderingServer.frame_pre_draw.connect(_code_ends)
	else:
		get_tree().process_frame.disconnect(_code_starts)
		RenderingServer.frame_pre_draw.disconnect(_code_ends)


func _exit_tree() -> void:
	recording = false


func clear() -> void:
	spent = {}
	pauses = []
	_began = Time.get_ticks_usec()
	_last = 0
	_usual = 0.0
	_noted = ""


## Something happened that a pause may come from: "a mark on Jungle falls".
func note(what: String) -> void:
	if recording:
		_noted = what
		_noted_at = Time.get_ticks_usec()


## Away from the game the frames stand still: that is no pause.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_PAUSED]:
		_last = 0


func _code_starts() -> void:
	_code_from = Time.get_ticks_usec()


func _code_ends() -> void:
	_code_usec = Time.get_ticks_usec() - _code_from


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var shaders := _shaders_made()
	if _last > 0:
		var after := _noted if now - _noted_at < BLAME * 1e6 else ""
		add_frame((now - _last) / 1000.0, _code_usec / 1000.0, doing.call(), after,
			(now - _began) / 1e6, shaders - _shaders)
	_last = now
	_shaders = shaders


## Counts one frame: how long it took and how much of that was the game's code.
func add_frame(ms: float, code_ms: float, what: String, after: String, at: float, shaders: int) -> void:
	if what.is_empty():
		_usual = 0.0
		return
	var s: Dictionary = spent.get_or_add(what, {"frames": 0, "total_ms": 0.0, "longest_ms": 0.0, "pauses": 0})
	s.frames += 1
	s.total_ms += ms
	s.longest_ms = maxf(s.longest_ms, ms)
	if _usual > 0.0 and is_pause(ms, _usual):
		s.pauses += 1
		pauses.append({"ms": ms, "code_ms": code_ms, "at": at, "doing": what, "after": after, "shaders": shaders})
		pauses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
		pauses.resize(mini(pauses.size(), KEPT))
	_usual = lerpf(_usual, minf(ms, _usual * 2.0), FOLLOW) if _usual > 0.0 else ms


static func is_pause(ms: float, usual: float) -> bool:
	return ms >= PAUSE_MS and ms >= usual * TIMES_USUAL


## Shaders the graphics driver has had to make so far, one kind of pause.
static func _shaders_made() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))


# --- As tables, for the performance check's report ----------------------------------------

## How much play it has watched, as "2:05".
func watched() -> String:
	return clock(spent.values().reduce(func(sum: float, s: Dictionary) -> float: return sum + s.total_ms, 0.0) / 1000.0)


static func clock(seconds: float) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


## How the frames went for each thing the game did, the longest frame first.
static func spent_rows(by: Dictionary) -> Array[Array]:
	var out: Array[Array] = [["Frames while", "Average", "Longest", "Pauses"]]
	var order := by.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return by[a].longest_ms > by[b].longest_ms)
	for what: String in order:
		var s: Dictionary = by[what]
		out.append([what, "%.1f ms" % (s.total_ms / s.frames), "%.0f ms" % s.longest_ms, str(int(s.pauses))])
	return out


## The longest pauses: what had just happened (or what the game was doing), when
## it was, how long it took and how much of that was the game's own code.
static func pause_rows(list: Array[Dictionary]) -> Array[Array]:
	if list.is_empty():
		return [["No pauses so far"]]
	var out: Array[Array] = [["Longest pauses", "At", "Took", "Code"]]
	for p in list:
		var what: String = p.doing if p.after.is_empty() else "After " + p.after
		if p.shaders > 0:
			what += " *"
		out.append([what, clock(p.at), "%.0f ms" % p.ms, "%.0f ms" % p.code_ms])
	if list.any(func(p: Dictionary) -> bool: return p.shaders > 0):
		out.append(["* a new shader was made", "", "", ""])
	return out
