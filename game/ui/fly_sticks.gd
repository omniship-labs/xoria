class_name XoriaFlySticks
extends Control
## Explore's two thumb sticks for phones, laid out like a drone controller
## (decision 24 Dec, replacing the fly pad of 23 Dec). The usual layout
## ("mode 2"):
## - Left stick: up climbs, down sinks, left and right turn on the spot.
## - Right stick: up flies forward, down back, left and right slide sideways.
## - Look slider, above the right stick: up looks up, down looks down, like the
##   camera wheel on a drone controller.
## Let go and the stick springs back to the middle, and the drone holds where
## it is.
##
## The widget spans the bottom of the screen with one stick in each corner.
## XoriaExploreControls hands it the fingers that land on a stick; every
## other finger still makes the maps-style gestures.

const PAL = preload("res://game/ui/palette.gd")
## Each stick's base, in UI pixels across.
const STICK := 136.0
## The knob's travel from the middle to full push, in UI pixels.
const THROW := STICK * 0.36
## Within this share of full push, a stick asks for nothing.
const DEAD := 0.1
## A finger this far outside the base (pixels) still takes the stick.
const SLACK := 14.0

## The look slider: its width, height and travel, in UI pixels.
const TILT_W := 56.0
const TILT_H := 124.0
const TILT_THROW := TILT_H * 0.3
const GAP := 16.0
## Where the sticks start, below the look slider.
const TOP := TILT_H + GAP

enum Stick { NONE, LEFT, RIGHT, TILT }

## The left stick now: x right (turn), y up (climb), each -1 to 1.
var left := Vector2.ZERO
## The right stick now: x right (slide), y up (forward), each -1 to 1.
var right := Vector2.ZERO
## The look slider now: -1 looks down, 1 looks up.
var tilt := 0.0
## Fingers on a stick or the slider: index -> Stick.
var _fingers := {}
## Where each stick's knob is drawn, relative to its middle, in pixels.
var _knob := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]


func _init() -> void:
	name = "FlySticks"
	custom_minimum_size = Vector2(STICK * 2.0 + GAP, TOP + STICK)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_name = "Fly sticks"


## Hidden (photo mode, Back) with a thumb still down: nothing stays pushed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		clear()


func centre_of(side: Stick) -> Vector2:
	match side:
		Stick.LEFT:
			return Vector2(STICK * 0.5, TOP + STICK * 0.5)
		Stick.TILT:
			return Vector2(size.x - TILT_W * 0.5, TILT_H * 0.5)
	return Vector2(size.x - STICK * 0.5, TOP + STICK * 0.5)


func _tilt_rect() -> Rect2:
	return Rect2(size.x - TILT_W, 0.0, TILT_W, TILT_H)


## Which stick, if any, a screen point (the same space as input events) is on.
func side_at(screen_pos: Vector2) -> Stick:
	if not is_visible_in_tree():
		return Stick.NONE
	var p := _local(screen_pos)
	if _tilt_rect().grow(8.0).has_point(p):
		return Stick.TILT
	for side: Stick in [Stick.LEFT, Stick.RIGHT]:
		if p.distance_to(centre_of(side)) <= STICK * 0.5 + SLACK:
			return side
	return Stick.NONE


## A finger came down: true when it took a stick.
func press(index: int, screen_pos: Vector2) -> bool:
	var side := side_at(screen_pos)
	# One thumb to a stick: a second finger on it is ignored, not a drag.
	if side == Stick.NONE:
		return false
	if _fingers.values().has(side):
		return true
	_fingers[index] = side
	move_finger(index, screen_pos)
	return true


func owns(index: int) -> bool:
	return _fingers.has(index)


## A finger on a stick moved: the knob follows it, up to full push.
func move_finger(index: int, screen_pos: Vector2) -> void:
	if not _fingers.has(index):
		return
	var side: Stick = _fingers[index]
	var off := _local(screen_pos) - centre_of(side)
	if side == Stick.TILT:
		off = Vector2(0.0, clampf(off.y, -TILT_THROW, TILT_THROW))
		_knob[side] = off
		tilt = _shape(-off.y / TILT_THROW)
		queue_redraw()
		return
	off = off.limit_length(THROW)
	_knob[side] = off
	var v := Vector2(off.x, -off.y) / THROW
	var value := Vector2(_shape(v.x), _shape(v.y))
	if side == Stick.LEFT:
		left = value
	else:
		right = value
	queue_redraw()


## A finger let go: its stick springs back to the middle.
func release(index: int) -> bool:
	if not _fingers.has(index):
		return false
	var side: Stick = _fingers[index]
	_fingers.erase(index)
	_knob[side] = Vector2.ZERO
	if side == Stick.LEFT:
		left = Vector2.ZERO
	elif side == Stick.TILT:
		tilt = 0.0
	else:
		right = Vector2.ZERO
	queue_redraw()
	return true


func clear() -> void:
	_fingers.clear()
	_knob = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	tilt = 0.0
	left = Vector2.ZERO
	right = Vector2.ZERO
	queue_redraw()


## A dead middle, then a soft start, so small pushes give fine control and a
## full push full speed (a drone controller's "expo").
static func _shape(x: float) -> float:
	var a := absf(x)
	if a < DEAD:
		return 0.0
	var t := (a - DEAD) / (1.0 - DEAD)
	return signf(x) * t * (0.4 + 0.6 * t)


func _local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _draw() -> void:
	for side: Stick in [Stick.LEFT, Stick.RIGHT]:
		var c := centre_of(side)
		var r := STICK * 0.5
		draw_circle(c, r, Color(PAL.GLASS, 0.5))
		draw_arc(c, r, 0.0, TAU, 64, Color(PAL.GLASS_EDGE, 0.8), 1.5, true)
		var v: Vector2 = left if side == Stick.LEFT else right
		var up_lit := v.y > 0.05
		var down_lit := v.y < -0.05
		_chevron(c + Vector2.UP * r * 0.7, Vector2.UP, 11.0, up_lit)
		_chevron(c + Vector2.DOWN * r * 0.7, Vector2.DOWN, 11.0, down_lit)
		if side == Stick.LEFT:
			_turn_arrow(c + Vector2(-r * 0.68, 0), -1.0, v.x < -0.05)
			_turn_arrow(c + Vector2(r * 0.68, 0), 1.0, v.x > 0.05)
		else:
			_chevron(c + Vector2.LEFT * r * 0.7, Vector2.LEFT, 11.0, v.x < -0.05)
			_chevron(c + Vector2.RIGHT * r * 0.7, Vector2.RIGHT, 11.0, v.x > 0.05)
		var knob: Vector2 = _knob[side]
		_draw_knob(c + knob, 24.0, _fingers.values().has(side))
	# The look slider.
	var box := StyleBoxFlat.new()
	box.bg_color = Color(PAL.GLASS, 0.5)
	box.border_color = Color(PAL.GLASS_EDGE, 0.8)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(TILT_W * 0.5))
	draw_style_box(box, _tilt_rect())
	var t := centre_of(Stick.TILT)
	_chevron(t + Vector2.UP * TILT_H * 0.38, Vector2.UP, 11.0, tilt > 0.05)
	_chevron(t + Vector2.DOWN * TILT_H * 0.38, Vector2.DOWN, 11.0, tilt < -0.05)
	var at: Vector2 = t + _knob[Stick.TILT]
	_draw_knob(at, 19.0, _fingers.values().has(Stick.TILT))
	# An eye on its knob: this one looks, it doesn't fly.
	var col := Color(PAL.CREAM, 0.95)
	var lid := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		lid.append(at + Vector2(cos(a) * 10.0, sin(a) * absf(sin(a)) * 6.5))
	draw_polyline(lid, col, 1.8, true)
	draw_circle(at, 2.8, col)


func _draw_knob(at: Vector2, r: float, held: bool) -> void:
	draw_circle(at, r, Color(PAL.CREAM, 0.5 if held else 0.28))
	draw_arc(at, r, 0.0, TAU, 40, Color(PAL.CREAM, 0.7), 1.5, true)


## A small curved arrow turning left (side -1) or right (side 1).
func _turn_arrow(at: Vector2, side: float, lit: bool) -> void:
	var col := Color(PAL.CREAM, 1.0 if lit else 0.7)
	var w := 3.0 if lit else 2.5
	var r := 9.0
	var mid := at + Vector2(0, 3)
	var a0 := PI * 1.15 if side > 0.0 else PI * -0.15
	var a1 := PI * 1.85 if side > 0.0 else PI * -0.85
	draw_arc(mid, r, a0, a1, 14, col, w, true)
	var head := mid + Vector2(cos(a1), sin(a1)) * r
	var along := Vector2(-sin(a1), cos(a1)) * (1.0 if a1 > a0 else -1.0)
	var side_v := Vector2(-along.y, along.x)
	draw_polyline(PackedVector2Array([head - along * 5.0 + side_v * 4.0, head,
		head - along * 5.0 - side_v * 4.0]), col, w, true)


func _chevron(at: Vector2, dir: Vector2, size_px: float, lit: bool) -> void:
	var side := Vector2(-dir.y, dir.x)
	var tip := at + dir * size_px * 0.5
	var back := at - dir * size_px * 0.5
	var col := Color(PAL.CREAM, 1.0 if lit else 0.7)
	draw_polyline(PackedVector2Array([back + side * size_px * 0.7, tip, back - side * size_px * 0.7]),
		col, 3.0 if lit else 2.5, true)
