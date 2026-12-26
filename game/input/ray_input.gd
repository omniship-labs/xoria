class_name XoriaRayInput
extends Node
## Input arrives as a ray (Technical design, Built ready for headsets). This
## node turns mouse and touch into "point along this ray" and "select", so
## game code never sees a screen position. Controllers and hands feed the same
## signals later.
##
## A click or tap is point + select: the play view places the mark at once.

signal pointed(origin: Vector3, direction: Vector3)
## from_touch is true for a finger (a finger has no hover to point first).
signal selected(origin: Vector3, direction: Vector3, from_touch: bool)
signal cancelled
## A drag on empty space, in pixels, for camera panning.
signal dragged(relative: Vector2)
signal zoomed(steps: float)
## Two fingers twisting, in radians: positive turns the view right (the
## fingers turning anticlockwise), like turning a map.
signal twisted(angle: float)

@export var camera: Camera3D

## Pixels a press may move and still count as a tap or click.
const TAP_SLOP := 12.0

var _press_pos := Vector2.ZERO
var _pressed := false
var _dragging := false
var _touches := {}
var _pinch_start := 0.0
var _twist_from := 0.0
## Turns smaller than this (radians) gather before a twist is sent, so a
## pinch that wobbles a little does not turn.
const TWIST_SLOP := 0.06
## Two or more fingers touched since the screen was last clear: a pinch or a
## gesture such as the frame meter's three-finger tap, never a tap on a field.
var _multi_touch := false


func ray_from_screen(pos: Vector2) -> Array:
	if camera == null:
		return []
	# Beside a fold the picture is slid sideways (XoriaCameraRig), which Godot's
	# rays leave out.
	if camera.projection == Camera3D.PROJECTION_FRUSTUM:
		pos += Vector2(camera.frustum_offset.x, -camera.frustum_offset.y) \
			/ camera.size * camera.get_viewport().get_visible_rect().size.y
	return [camera.project_ray_origin(pos), camera.project_ray_normal(pos)]


func _unhandled_input(event: InputEvent) -> void:
	if camera == null:
		return
	if event is InputEventMouseMotion:
		var touch_motion: bool = event.device == InputEvent.DEVICE_ID_EMULATION
		if _pressed and not _touches.size():
			if not _dragging and event.position.distance_to(_press_pos) > TAP_SLOP:
				_dragging = true
			if _dragging:
				dragged.emit(event.relative)
				return
		# A finger only points with a tap, never by moving over the board.
		if not touch_motion:
			_emit_point(event.position)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_pressed = true
					_dragging = false
					_press_pos = event.position
				else:
					if _pressed and not _dragging and _touches.size() < 2 and not _multi_touch:
						var r := ray_from_screen(event.position)
						var from_touch: bool = event.device == InputEvent.DEVICE_ID_EMULATION
						if not from_touch:
							pointed.emit(r[0], r[1])
						selected.emit(r[0], r[1], from_touch)
					_pressed = false
					_dragging = false
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					cancelled.emit()
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					zoomed.emit(1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					zoomed.emit(-1.0)
	elif event is InputEventScreenTouch:
		if event.pressed:
			if _touches.is_empty():
				_multi_touch = false
			_touches[event.index] = event.position
			if _touches.size() >= 2:
				_multi_touch = true
			if _touches.size() == 2:
				_pinch_start = _pinch_distance()
				_twist_from = _pinch_angle()
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			var d := _pinch_distance()
			if _pinch_start > 0.0 and absf(d - _pinch_start) > 20.0:
				zoomed.emit((d - _pinch_start) / 60.0)
				_pinch_start = d
			var turned := angle_difference(_twist_from, _pinch_angle())
			if absf(turned) > TWIST_SLOP:
				# Fingers turning clockwise on screen turn the land with them,
				# so the view turns left.
				twisted.emit(-turned)
				_twist_from = _pinch_angle()


func _pinch_angle() -> float:
	var pts := _touches.values()
	return ((pts[1] as Vector2) - (pts[0] as Vector2)).angle()


func _pinch_distance() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


func _emit_point(pos: Vector2) -> void:
	var r := ray_from_screen(pos)
	if r.size() == 2:
		pointed.emit(r[0], r[1])
