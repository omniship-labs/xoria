class_name XoriaPauseLog
extends Control
## Finds the pauses in real play (issue #71). The speed test (speed_test.gd)
## times a picture that stands still; this one watches the game as it is
## played, for as long as the frame meter shows, and keeps the longest frames:
## when each came, what the game was doing and what had just happened. The
## Pauses button beside the meter shows them on one panel that fits in one
## screenshot.
##
## Like the meter it is for measuring, not for players, and nothing runs until
## it is asked for.

signal closed
## Share was pressed: send these results on (main.gd opens the share sheet).
signal share_pressed(text: String)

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

var done_button: Button
var again_button: Button
var share_button: Button
var _holder: CenterContainer
var _portrait := false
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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_holder = CenterContainer.new()
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)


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


# --- The panel ------------------------------------------------------------------

func set_portrait(tall: bool) -> void:
	if tall == _portrait:
		return
	_portrait = tall
	if visible:
		on_shown()


func on_shown() -> void:
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	var panel := XoriaUI.glass_panel(24, 12, 16)
	_holder.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var tables := BoxContainer.new()
	tables.vertical = _portrait
	tables.add_theme_constant_override("separation", 10 if _portrait else 28)
	col.add_child(tables)
	tables.add_child(XoriaSpeedTest.table(spent_rows(spent)))
	tables.add_child(XoriaSpeedTest.table(pause_rows(pauses)))
	var about := XoriaUI.label(XoriaSpeedTest.device_line(), 11, XoriaPalette.MUTED)
	about.custom_minimum_size.x = 280
	col.add_child(about)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	again_button = XoriaUI.button("Start again", true, false, 44)
	again_button.pressed.connect(func() -> void:
		clear()
		closed.emit())
	share_button = XoriaUI.button("Share", true, false, 44)
	share_button.pressed.connect(func() -> void: share_pressed.emit(report()))
	done_button = XoriaUI.button("Done", true, true, 44)
	done_button.pressed.connect(func() -> void: closed.emit())
	for b: Button in [again_button, share_button, done_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)


## The results as text, to share.
func report() -> String:
	var played := int((Time.get_ticks_usec() - _began) / 1e6)
	return "\n\n".join(["Xoria pauses, after %d:%02d of play" % [played / 60, played % 60],
		XoriaSpeedTest.as_text(spent_rows(spent)), XoriaSpeedTest.as_text(pause_rows(pauses)),
		XoriaSpeedTest.device_line()])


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
		out.append([what, "%d:%02d" % [int(p.at) / 60, int(p.at) % 60], "%.0f ms" % p.ms, "%.0f ms" % p.code_ms])
	if list.any(func(p: Dictionary) -> bool: return p.shaders > 0):
		out.append(["* a new shader was made", "", "", ""])
	return out
