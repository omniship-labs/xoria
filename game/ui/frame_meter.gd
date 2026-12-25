class_name XoriaFrameMeter
extends Label

## A small readout of frames a second and the slowest frame, to measure the
## game against the performance budgets on a real phone (Technical design,
## Performance budgets; issue #71). Hidden until asked for: a three-finger tap
## on a touch screen, or F3 on a keyboard. Updates twice a second.

## Start the performance check (performance_check.gd).
signal performance_check_pressed
## Open the connection log (connection_log_panel.gd).
signal connection_log_pressed

const WINDOW := 0.5

## Only shows beside the meter, and only while can_test says a test may run.
var performance_check_button: Button
## Shows with the meter, anywhere in the game.
var connection_log_button: Button
var can_test := func() -> bool: return false

var _time := 0.0
var _frames := 0
var _worst := 0.0
var _touches := {}


func _init() -> void:
	name = "FrameMeter"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(8, 8)
	add_theme_font_size_override("font_size", 12)
	add_theme_color_override("font_color", Color.WHITE)
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 4)
	performance_check_button = XoriaUI.button("Performance check", true, false, 44)
	performance_check_button.position = Vector2(4, 232)  # clear of the players and the map
	performance_check_button.visible = false
	performance_check_button.pressed.connect(func() -> void: performance_check_pressed.emit())
	add_child(performance_check_button)
	connection_log_button = XoriaUI.button("Connection log", true, false, 44)
	connection_log_button.position = Vector2(4, 284)
	connection_log_button.pressed.connect(func() -> void: connection_log_pressed.emit())
	add_child(connection_log_button)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = true
			if _touches.size() == 3:
				toggle()
		else:
			_touches.erase(event.index)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		toggle()


func toggle() -> void:
	visible = not visible
	_time = 0.0
	_frames = 0
	_worst = 0.0
	performance_check_button.visible = visible and can_test.call()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _time >= WINDOW:
		text = summary(_frames, _time, _worst) + "\n" + drawn(get_viewport())
		performance_check_button.visible = visible and can_test.call()
		_time = 0.0
		_frames = 0
		_worst = 0.0


## What the last frame drew and the memory the pictures take:
## "255 draws · 320k triangles · 410 MB".
static func drawn(vp: Viewport) -> String:
	var rid := vp.get_viewport_rid()
	var draws := 0
	var triangles := 0
	for pass_type in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		draws += RenderingServer.viewport_get_render_info(rid, pass_type,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		triangles += RenderingServer.viewport_get_render_info(rid, pass_type,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	return "%d draws · %dk triangles · %d MB" % [draws, roundi(triangles / 1000.0),
		roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)]


## "58 fps · slowest 21.4 ms"
static func summary(frames: int, seconds: float, worst: float) -> String:
	var fps := roundi(frames / seconds) if seconds > 0.0 else 0
	return "%d fps · slowest %.1f ms" % [fps, worst * 1000.0]
