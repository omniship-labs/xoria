class_name XoriaExploreControls
extends Node
## Explore mode's controls (UX spec, Explore mode; issue #47): turns keys,
## the mouse, fingers and a controller into the drone's move and look, and
## hands them to the camera rig each frame.
##
## - Desktop: WASD or the arrow keys to fly, drag the mouse to look, Space and
##   Shift to rise and sink, scroll to change speed.
## - Phone: one thumb drags to fly, the other to look (left and right halves of
##   the screen), and two fingers on the same half pinch to rise and sink.
## - Controller: left stick to fly, right stick to look, the triggers to rise
##   and sink, the shoulder buttons for speed.
##
## Events come in through handle(), so tests can feed them; _unhandled_input
## calls it while the controls are on.

## Something moved the drone or turned it (the hints fade after this).
signal used

## Radians of turn per pixel of mouse or look-thumb drag.
@export var look_per_px := 0.004
## Pixels of thumb drag that make full speed on the fly thumb.
@export var stick_px := 70.0
## Pixels of pinch per second of full climb.
@export var pinch_px := 120.0
## Radians per second of turn at full right stick.
@export var stick_turn := 2.2
const DEAD_ZONE := 0.18

var rig: XoriaCameraRig
var active := false:
	set(v):
		active = v
		_reset()

## Keys held, by physical keycode.
var _keys := {}
var _mouse_look := false
## Fingers on the screen: index -> {"role": "fly"|"look"|"pinch", "start", "at"}.
var _touches := {}
var _pinch_climb := 0.0
var _pinch_last := 0.0
var _look := Vector2.ZERO


func _reset() -> void:
	_keys.clear()
	_touches.clear()
	_mouse_look = false
	_pinch_climb = 0.0
	_look = Vector2.ZERO
	if rig:
		rig.free_move = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if active and handle(event):
		get_viewport().set_input_as_handled()


## Takes one input event; true when it was the drone's.
func handle(event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.echo:
			return true
		var k: int = event.physical_keycode
		if k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SPACE,
				KEY_SHIFT, KEY_Q, KEY_E]:
			if event.pressed:
				_keys[k] = true
				used.emit()
			else:
				_keys.erase(k)
			return true
		return false
	if event is InputEventScreenTouch:
		_touch(event)
		return true
	if event is InputEventScreenDrag:
		_drag(event)
		return true
	# Emulated mouse from a finger is handled as touch above.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return true
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_mouse_look = event.pressed
				return true
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed and rig:
					rig.free.change_speed(1)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and rig:
					rig.free.change_speed(-1)
				return true
	if event is InputEventMouseMotion and _mouse_look:
		_add_look(event.relative * look_per_px)
		return true
	if event is InputEventJoypadButton and event.pressed and rig:
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			rig.free.change_speed(1)
			return true
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			rig.free.change_speed(-1)
			return true
	return false


func _add_look(px_turn: Vector2) -> void:
	# Dragging right turns right; dragging up looks up.
	_look += Vector2(px_turn.x, -px_turn.y)
	used.emit()


func _touch(event: InputEventScreenTouch) -> void:
	if not event.pressed:
		var gone: Dictionary = _touches.get(event.index, {})
		_touches.erase(event.index)
		if gone.get("role") == "pinch":
			# The other finger of the pinch goes back to its stick.
			for i in _touches:
				if _touches[i]["role"] == "pinch":
					_touches[i]["role"] = _role_for(_touches[i]["at"])
					_touches[i]["start"] = _touches[i]["at"]
			_pinch_climb = 0.0
		return
	var role := _role_for(event.position)
	# A second finger on the same half pinches with the first.
	for i in _touches:
		if _touches[i]["role"] == role:
			_touches[i]["role"] = "pinch"
			role = "pinch"
			_pinch_last = (_touches[i]["at"] as Vector2).distance_to(event.position)
			break
	_touches[event.index] = {"role": role, "start": event.position, "at": event.position}
	used.emit()


func _drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		_touches[event.index] = {"role": _role_for(event.position), "start": event.position,
			"at": event.position}
	var t: Dictionary = _touches[event.index]
	t["at"] = event.position
	match t["role"]:
		"look":
			_add_look(event.relative * look_per_px)
		"pinch":
			var pts := []
			for i in _touches:
				if _touches[i]["role"] == "pinch":
					pts.append(_touches[i]["at"])
			if pts.size() == 2:
				var d: float = (pts[0] as Vector2).distance_to(pts[1])
				# Spreading the fingers rises, pinching them sinks.
				_pinch_climb = clampf((d - _pinch_last) / maxf(pinch_px * 0.1, 1.0), -1.0, 1.0)
				_pinch_last = d
		_:
			used.emit()


## Left half of the screen flies, right half looks.
func _role_for(pos: Vector2) -> String:
	var w := 1280.0
	if is_inside_tree():
		w = get_viewport().get_visible_rect().size.x
	return "fly" if pos.x < w * 0.5 else "look"


func _held(a: int, b: int = -1) -> float:
	return 1.0 if _keys.has(a) or (b >= 0 and _keys.has(b)) else 0.0


## The move asked for now: x right, y up, z forward, each -1 to 1.
func move_vector() -> Vector3:
	var m := Vector3(
		_held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT),
		_held(KEY_SPACE, KEY_E) - _held(KEY_SHIFT, KEY_Q),
		_held(KEY_W, KEY_UP) - _held(KEY_S, KEY_DOWN))
	for i in _touches:
		var t: Dictionary = _touches[i]
		if t["role"] == "fly":
			var d: Vector2 = (t["at"] - t["start"]) / stick_px
			d = d.limit_length(1.0)
			m.x += d.x
			m.z -= d.y
	m.y += _pinch_climb
	# A controller, if one is plugged in.
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var p: int = pads[0]
		m.x += _axis(p, JOY_AXIS_LEFT_X)
		m.z -= _axis(p, JOY_AXIS_LEFT_Y)
		m.y += Input.get_joy_axis(p, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(p, JOY_AXIS_TRIGGER_LEFT)
	return Vector3(clampf(m.x, -1, 1), clampf(m.y, -1, 1), clampf(m.z, -1, 1))


func _axis(pad: int, axis: int) -> float:
	var v := Input.get_joy_axis(pad, axis)
	return 0.0 if absf(v) < DEAD_ZONE else v


## The turn gathered since the last call, in radians (x right, y up),
## including the right stick over delta seconds.
func take_look(delta: float) -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var p: int = pads[0]
		l += Vector2(_axis(p, JOY_AXIS_RIGHT_X), -_axis(p, JOY_AXIS_RIGHT_Y)) * stick_turn * delta
	# The pinch only climbs while the fingers move.
	_pinch_climb = move_toward(_pinch_climb, 0.0, delta * 4.0)
	return l


var _last_usec := 0


func _process(_delta: float) -> void:
	# Real time, so the sticks still turn while photo mode pauses the world.
	var now := Time.get_ticks_usec()
	var dt := 0.0 if _last_usec == 0 else minf(float(now - _last_usec) / 1e6, 0.1)
	_last_usec = now
	if not active or rig == null:
		return
	rig.free_move = move_vector()
	rig.add_free_look(take_look(dt))
