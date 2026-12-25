class_name XoriaWalkControls
extends Node
## The controls of Explore's Walk.
## - Phone: a thumb stick at the left walks, and runs when pushed all the way; a
##   Jump button at the right. A drag anywhere else looks round, a pinch moves
##   the camera closer or further.
## - Computer: WASD or the arrow keys walk, Shift runs, Space jumps, a drag looks
##   round and the scroll wheel moves the camera closer or further.
## - Controller: left stick to walk and run, A to jump, right stick to look.
## Swimming and climbing need nothing of their own: they swim wherever there is
## water, and climb whatever steep thing they are pushed at: ahead is up, back is
## down, and Jump springs further up, or off it.
##
## Events come in through handle(), so tests can feed them.

signal used
signal jump_pressed
signal jump_released
signal zoomed(factor: float)

@export var look_per_px := 0.005
## Radians per second at full right stick.
@export var stick_look := 2.6
@export var scroll_zoom := 1.12
const DEAD_ZONE := 0.18
## A stick pushed further than this runs.
const RUN_FROM := 0.92

## The thumb stick and Jump button on phones, or null.
var pad: XoriaWalkPad
var active := false:
	set(v):
		if v == active:
			return
		active = v
		_reset()

var _keys := {}
var _touches := {}
var _dragging := 0
var _look := Vector2.ZERO


func _reset() -> void:
	_keys.clear()
	_touches.clear()
	_dragging = 0
	_look = Vector2.ZERO
	if pad:
		pad.clear()
	jump_released.emit()


func _unhandled_input(event: InputEvent) -> void:
	if active and handle(event):
		get_viewport().set_input_as_handled()


## Takes one input event; true when it was the walk's.
func handle(event: InputEvent) -> bool:
	if event is InputEventKey:
		return _key(event)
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
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_dragging = maxi(_dragging + (1 if event.pressed else -1), 0)
			return true
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				var closer: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
				zoomed.emit(scroll_zoom if closer else 1.0 / scroll_zoom)
			return true
	if event is InputEventMagnifyGesture:
		zoomed.emit(event.factor)
		return true
	if event is InputEventPanGesture:
		_turn(event.delta * 12.0)
		return true
	if event is InputEventMouseMotion and _dragging > 0:
		_turn(event.relative)
		return true
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		_jump(event.pressed)
		return true
	return false


func _key(event: InputEventKey) -> bool:
	var k: int = event.physical_keycode
	if k not in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_SHIFT]:
		return false
	if event.echo:
		return true
	if k == KEY_SPACE:
		_jump(event.pressed)
	elif event.pressed:
		_keys[k] = true
		used.emit()
	else:
		_keys.erase(k)
	return true


func _jump(down: bool) -> void:
	if down:
		used.emit()
		jump_pressed.emit()
	else:
		jump_released.emit()


func _turn(px: Vector2) -> void:
	_look += Vector2(px.x, -px.y) * look_per_px
	used.emit()


func _touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		used.emit()
		if pad and pad.press(event.index, event.position):
			if pad.is_jump(event.index):
				jump_pressed.emit()
			return
		_touches[event.index] = event.position
		return
	if pad and pad.owns(event.index):
		var jumping := pad.is_jump(event.index)
		pad.release(event.index)
		if jumping:
			jump_released.emit()
		return
	_touches.erase(event.index)


func _drag(event: InputEventScreenDrag) -> void:
	if pad and pad.owns(event.index):
		pad.move_finger(event.index, event.position)
		return
	var before: Vector2 = _touches.get(event.index, event.position - event.relative)
	_touches[event.index] = event.position
	if _touches.size() == 1:
		_turn(event.relative)
		return
	if _touches.size() != 2:
		return
	for i: int in _touches:
		if i != event.index:
			var was := before.distance_to(_touches[i])
			var now := event.position.distance_to(_touches[i])
			if was > 1.0 and now > 1.0:
				zoomed.emit(now / was)


func _held(a: int, b: int) -> float:
	return 1.0 if _keys.has(a) or _keys.has(b) else 0.0


## The walk asked for: x right, y ahead, up to 1 long.
func move_vector() -> Vector2:
	var m := Vector2(_held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT),
		_held(KEY_W, KEY_UP) - _held(KEY_S, KEY_DOWN))
	return (m + _stick()).limit_length(1.0)


func _stick() -> Vector2:
	var m := pad.stick if pad else Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		m += _axes(pads[0], JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	return m


static func _axes(joypad: int, x: JoyAxis, y: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(joypad, x), -Input.get_joy_axis(joypad, y))
	return Vector2.ZERO if v.length() < DEAD_ZONE else v


func wants_to_run() -> bool:
	return _keys.has(KEY_SHIFT) or _stick().length() >= RUN_FROM


## The turn of the view since the last call, in radians (x right, y up).
func take_look(delta: float) -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		l += _axes(pads[0], JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) * stick_look * delta
	return l
