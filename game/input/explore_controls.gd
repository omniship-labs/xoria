class_name XoriaExploreControls
extends Node
## Explore mode's controls (UX spec, Explore mode; issue #47): turns keys,
## the mouse, fingers and a controller into the drone's move and look, and
## hands them to the camera rig each frame.
##
## Decision (23 Dec): Explore moves like a maps app, so it needs no learning.
## - Phone: drag to move over the lands, pinch to go closer or further, twist
##   two fingers to turn, drag two fingers up or down to tilt, and double tap
##   a spot to glide there. A quick drag let go keeps sliding and slows to
##   a stop. A fly pad at the bottom left flies forward, back
##   and to the sides, with a pill beside it to rise and sink and one above
##   it to turn left and right (XoriaDPad): a
##   finger that starts on it steers and takes no part in the gestures.
## - Computer: drag to move, scroll to go closer or further (toward the
##   pointer), right-drag to turn and tilt, double-click a spot to glide
##   there. WASD or the arrow keys still fly,
##   with Space and Shift to rise and sink.
## - Controller: left stick to fly, right stick to look, the triggers to rise
##   and sink, the shoulder buttons for speed.
##
## Events come in through handle(), so tests can feed them; _unhandled_input
## calls it while the controls are on.

## Something moved the drone or turned it (the hints fade after this).
signal used

## Radians of turn per pixel of mouse or look-thumb drag.
@export var look_per_px := 0.004
## Radians of tilt per pixel of two-finger drag up or down.
@export var tilt_per_px := 0.006
## How much closer one scroll step goes (a share of the way to the ground).
@export var scroll_zoom := 1.15
## Radians per second of turn at full right stick.
@export var stick_turn := 2.2
const DEAD_ZONE := 0.18

var rig: XoriaCameraRig
## Explore's fly pad on phones, or null.
var dpad: XoriaDPad
## Fingers that started on the fly pad: index -> where it is now.
var _pad_fingers := {}
var active := false:
	set(v):
		active = v
		_reset()

## Keys held, by physical keycode.
var _keys := {}
var _mouse_look := false
var _mouse_pan := false
## Fingers on the screen: index -> where it is now.
var _touches := {}
## Each finger's last move up or down, to tell a tilt from a pinch.
var _last_dy := {}
var _look := Vector2.ZERO
## A one-finger drag let go while moving keeps sliding and slows down, as in
## a maps app: pixels per second, or zero.
var _fling := Vector2.ZERO
## The last one-finger drag's speed, pixels per second, and when it came.
var _drag_velocity := Vector2.ZERO
var _drag_usec := 0
## Fling slows by this share each second (e^-FLING_SLOW per second).
const FLING_SLOW := 4.0
## A drag let go slower than this, or longer than FLING_HOLD after its last
## move, just stops.
const FLING_MIN := 150.0
const FLING_HOLD_USEC := 120000


func _reset() -> void:
	_keys.clear()
	_touches.clear()
	_pad_fingers.clear()
	_last_dy.clear()
	_mouse_look = false
	_mouse_pan = false
	_look = Vector2.ZERO
	_fling = Vector2.ZERO
	_drag_velocity = Vector2.ZERO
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
			MOUSE_BUTTON_LEFT:
				_mouse_pan = event.pressed
				if event.pressed and rig:
					rig.stop_glide()
					if event.double_click:
						rig.free_glide_to(event.position)
				return true
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_mouse_look = event.pressed
				return true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and rig:
					var f := scroll_zoom if event.button_index == MOUSE_BUTTON_WHEEL_UP \
						else 1.0 / scroll_zoom
					rig.free_zoom_at(pow(f, maxf(event.factor, 1.0)), event.position)
					used.emit()
				return true
	if event is InputEventMagnifyGesture:
		# A trackpad pinch.
		if rig:
			rig.free_zoom_at(event.factor, event.position)
			used.emit()
		return true
	if event is InputEventPanGesture:
		# Two fingers on a trackpad slide the ground, like a drag.
		if rig:
			rig.free_pan_pixels(-event.delta * 8.0)
			used.emit()
		return true
	if event is InputEventMouseMotion:
		if _mouse_look:
			# Right-drag: across turns, up and down tilts.
			_add_look(event.relative * look_per_px)
			return true
		if _mouse_pan:
			if rig:
				rig.free_pan_pixels(event.relative)
			used.emit()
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
	if event.pressed and dpad and dpad.contains(event.position):
		_pad_fingers[event.index] = event.position
		used.emit()
		if rig:
			rig.stop_glide()
		return
	if not event.pressed and _pad_fingers.has(event.index):
		_pad_fingers.erase(event.index)
		return
	if event.pressed:
		_touches[event.index] = event.position
		_fling = Vector2.ZERO
		_drag_velocity = Vector2.ZERO
		used.emit()
		if rig:
			rig.stop_glide()
			if event.double_tap and _touches.size() == 1:
				rig.free_glide_to(event.position)
	else:
		# The last finger off after a quick slide: the ground keeps going.
		if _touches.size() == 1 and _touches.has(event.index) \
				and _drag_velocity.length() > FLING_MIN \
				and Time.get_ticks_usec() - _drag_usec < FLING_HOLD_USEC:
			_fling = _drag_velocity
		_drag_velocity = Vector2.ZERO
		_touches.erase(event.index)
		_last_dy.erase(event.index)


## One finger slides the ground; two pinch to go closer or further, twist to
## turn round the middle of the screen, and drag up or down together to tilt.
func _drag(event: InputEventScreenDrag) -> void:
	if _pad_fingers.has(event.index):
		_pad_fingers[event.index] = event.position
		return
	var before: Vector2 = _touches.get(event.index, event.position - event.relative)
	_touches[event.index] = event.position
	used.emit()
	if _touches.size() == 1:
		if rig:
			rig.free_pan_pixels(event.relative)
		_drag_velocity = event.velocity
		_drag_usec = Time.get_ticks_usec()
		return
	_drag_velocity = Vector2.ZERO
	if _touches.size() != 2:
		return
	var other: Vector2
	for i in _touches:
		if i != event.index:
			other = _touches[i]
	var was := before - other
	var now := event.position - other
	if was.length() < 1.0 or now.length() < 1.0:
		return
	var centre := (event.position + other) * 0.5
	if rig:
		rig.free_zoom_at(now.length() / was.length(), centre)
		rig.free_twist(-was.angle_to(now))
		# Both fingers sliding up together tilts toward the horizon, down
		# toward the ground (each event moves one finger, so half its move is
		# the middle's move).
		var dy := event.relative.y
		var other_dy: float = _last_dy.get(_other_index(event.index), 0.0)
		if absf(dy) > absf(event.relative.x) and dy * other_dy > 0.0:
			rig.free_tilt(-dy * 0.5 * tilt_per_px)
	_last_dy[event.index] = event.relative.y


func _other_index(index: int) -> int:
	for i in _touches:
		if i != index:
			return i
	return -1


func _held(a: int, b: int = -1) -> float:
	return 1.0 if _keys.has(a) or (b >= 0 and _keys.has(b)) else 0.0


## Slides the ground on by a fling's speed over delta seconds, slowing it.
func step_fling(delta: float) -> void:
	if _fling == Vector2.ZERO or rig == null:
		return
	rig.free_pan_pixels(_fling * delta)
	_fling *= exp(-FLING_SLOW * delta)
	if _fling.length() < 20.0:
		_fling = Vector2.ZERO


func is_flinging() -> bool:
	return _fling != Vector2.ZERO


## The move asked for now: x right, y up, z forward, each -1 to 1.
func move_vector() -> Vector3:
	var m := Vector3(
		_held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT),
		_held(KEY_SPACE, KEY_E) - _held(KEY_SHIFT, KEY_Q),
		_held(KEY_W, KEY_UP) - _held(KEY_S, KEY_DOWN))
	var pad := Vector3.ZERO
	if dpad:
		for i in _pad_fingers:
			pad += dpad.move_at(_pad_fingers[i])
		dpad.move = pad
		dpad.turn = pad_turn()
	m += pad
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


## The turn the pad's turn pill asks for now: -1 left to 1 right.
func pad_turn() -> float:
	var t := 0.0
	if dpad:
		for i in _pad_fingers:
			t += dpad.turn_at(_pad_fingers[i])
	return clampf(t, -1.0, 1.0)


## The turn gathered since the last call, in radians (x right, y up),
## including the right stick over delta seconds.
func take_look(delta: float) -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	l.x += pad_turn() * stick_turn * 0.6 * delta
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var p: int = pads[0]
		l += Vector2(_axis(p, JOY_AXIS_RIGHT_X), -_axis(p, JOY_AXIS_RIGHT_Y)) * stick_turn * delta
	return l


var _last_usec := 0


func _process(_delta: float) -> void:
	# Real time, so the sticks still turn while photo mode pauses the world.
	var now := Time.get_ticks_usec()
	var dt := 0.0 if _last_usec == 0 else minf(float(now - _last_usec) / 1e6, 0.1)
	_last_usec = now
	if not active or rig == null:
		return
	var m := move_vector()
	if m != Vector3.ZERO:
		_fling = Vector2.ZERO
	step_fling(dt)
	rig.free_move = m
	rig.add_free_look(take_look(dt))
