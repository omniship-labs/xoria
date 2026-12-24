class_name XoriaDPad
extends Control
## Explore's on-screen D-pad for phones (decision 23 Dec): a round pad to fly
## forward, back and to either side, a pill beside it to rise and sink, and a
## pill above it to turn left and right.
## It only draws; XoriaExploreControls asks it what a finger on it means, so
## a finger that starts on the pad steers and every other finger still makes
## the maps-style gestures.

const PAL = preload("res://game/ui/palette.gd")
## The pad's width, the gap, and the rise-and-sink pill's width, in UI pixels.
const PAD := 150.0
const GAP := 14.0
const LIFT_W := 56.0
## Within this far of the pad's middle (pixels), a finger asks for no move.
const DEAD := 12.0
## The turn pill above the pad: its height, in UI pixels.
const TURN_H := 48.0
## Where the pad and the rise-and-sink pill start, below the turn pill.
const TOP := TURN_H + GAP

## The turn being asked for now (-1 left, 1 right), for drawing.
var turn := 0.0:
	set(v):
		if v != turn:
			turn = v
			queue_redraw()
## The move being asked for now (x right, y up, z forward), for drawing.
var move := Vector3.ZERO:
	set(v):
		if v != move:
			move = v
			queue_redraw()


func _init() -> void:
	name = "DPad"
	custom_minimum_size = Vector2(PAD + GAP + LIFT_W, TOP + PAD)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_name = "Fly pad"


func _pad_centre() -> Vector2:
	return Vector2(PAD * 0.5, TOP + PAD * 0.5)


func _lift_rect() -> Rect2:
	return Rect2(PAD + GAP, TOP, LIFT_W, PAD)


func _turn_rect() -> Rect2:
	return Rect2(0.0, 0.0, PAD, TURN_H)


## The turn a finger at screen_pos asks for: -1 on the left half of the turn
## pill, 1 on the right, 0 anywhere else.
func turn_at(screen_pos: Vector2) -> float:
	var p := _local(screen_pos)
	if not _turn_rect().grow(8.0).has_point(p):
		return 0.0
	return -1.0 if p.x < PAD * 0.5 else 1.0


## Whether a screen point (the same space as input events) is on the pad or
## the pill.
func contains(screen_pos: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	var p := _local(screen_pos)
	return p.distance_to(_pad_centre()) <= PAD * 0.5 + 10.0 or _lift_rect().grow(8.0).has_point(p) \
		or _turn_rect().grow(8.0).has_point(p)


## The move a finger at screen_pos asks for: on the pad, toward where it is
## from the middle (full speed at the rim); on the pill, up or down.
func move_at(screen_pos: Vector2) -> Vector3:
	var p := _local(screen_pos)
	if _turn_rect().grow(8.0).has_point(p):
		return Vector3.ZERO
	if _lift_rect().grow(8.0).has_point(p):
		return Vector3(0.0, 1.0 if p.y < _lift_rect().get_center().y else -1.0, 0.0)
	var d := p - _pad_centre()
	if d.length() < DEAD:
		return Vector3.ZERO
	var v := (d / (PAD * 0.38)).limit_length(1.0)
	return Vector3(v.x, 0.0, -v.y)


func _local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _draw() -> void:
	var c := _pad_centre()
	var r := PAD * 0.5
	draw_circle(c, r, Color(PAL.GLASS, 0.55))
	draw_arc(c, r, 0.0, TAU, 64, Color(PAL.GLASS_EDGE, 0.8), 1.5, true)
	# Four chevrons; the one in the way being flown lights up.
	var flat := Vector2(move.x, -move.z)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var lit := flat.length() > 0.1 and flat.normalized().dot(dir) > 0.7
		_chevron(c + dir * r * 0.62, dir, 13.0, lit)
	# The thumb dot follows the move.
	draw_circle(c + flat * r * 0.38, 18.0, Color(PAL.CREAM, 0.25 if flat == Vector2.ZERO else 0.45))
	# Rise and sink.
	var lift := _lift_rect()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(PAL.GLASS, 0.55)
	box.border_color = Color(PAL.GLASS_EDGE, 0.8)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(LIFT_W * 0.5))
	draw_style_box(box, lift)
	var mid := lift.get_center()
	_chevron(mid + Vector2(0, -PAD * 0.25), Vector2.UP, 12.0, move.y > 0.1)
	_chevron(mid + Vector2(0, PAD * 0.25), Vector2.DOWN, 12.0, move.y < -0.1)
	# Turn left and right: two curved arrows.
	var tr := _turn_rect()
	var tbox := box.duplicate() as StyleBoxFlat
	tbox.set_corner_radius_all(int(TURN_H * 0.5))
	draw_style_box(tbox, tr)
	var tc := tr.get_center()
	_turn_arrow(tc + Vector2(-PAD * 0.22, 0), -1.0, turn < -0.1)
	_turn_arrow(tc + Vector2(PAD * 0.22, 0), 1.0, turn > 0.1)
	draw_line(tc + Vector2(0, -TURN_H * 0.3), tc + Vector2(0, TURN_H * 0.3),
		Color(PAL.GLASS_EDGE, 0.8), 1.0, true)


## A curved arrow turning left (side -1) or right (side 1).
func _turn_arrow(at: Vector2, side: float, lit: bool) -> void:
	var col := Color(PAL.CREAM, 1.0 if lit else 0.7)
	var w := 3.0 if lit else 2.5
	var r := 11.0
	# An arc over the top, its head on the side it turns to.
	var a0 := PI * 1.15 if side > 0.0 else PI * -0.15
	var a1 := PI * 1.85 if side > 0.0 else PI * -0.85
	draw_arc(at + Vector2(0, 4), r, a0, a1, 16, col, w, true)
	var end_a := a1
	var head := at + Vector2(0, 4) + Vector2(cos(end_a), sin(end_a)) * r
	var along := Vector2(-sin(end_a), cos(end_a)) * (1.0 if a1 > a0 else -1.0)
	var side_v := Vector2(-along.y, along.x)
	draw_polyline(PackedVector2Array([head - along * 6.0 + side_v * 5.0, head,
		head - along * 6.0 - side_v * 5.0]), col, w, true)


func _chevron(at: Vector2, dir: Vector2, size: float, lit: bool) -> void:
	var side := Vector2(-dir.y, dir.x)
	var tip := at + dir * size * 0.5
	var back := at - dir * size * 0.5
	var col := Color(PAL.CREAM, 1.0 if lit else 0.7)
	draw_polyline(PackedVector2Array([back + side * size * 0.7, tip, back - side * size * 0.7]),
		col, 3.0 if lit else 2.5, true)
