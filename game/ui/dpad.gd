class_name XoriaDPad
extends Control
## Explore's on-screen D-pad for phones (decision 23 Dec): a round pad to fly
## forward, back and to either side, and a pill beside it to rise and sink.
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

## The move being asked for now (x right, y up, z forward), for drawing.
var move := Vector3.ZERO:
	set(v):
		if v != move:
			move = v
			queue_redraw()


func _init() -> void:
	name = "DPad"
	custom_minimum_size = Vector2(PAD + GAP + LIFT_W, PAD)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_name = "Fly pad"


func _pad_centre() -> Vector2:
	return Vector2(PAD, PAD) * 0.5


func _lift_rect() -> Rect2:
	return Rect2(PAD + GAP, 0.0, LIFT_W, PAD)


## Whether a screen point (the same space as input events) is on the pad or
## the pill.
func contains(screen_pos: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	var p := _local(screen_pos)
	return p.distance_to(_pad_centre()) <= PAD * 0.5 + 10.0 or _lift_rect().grow(8.0).has_point(p)


## The move a finger at screen_pos asks for: on the pad, toward where it is
## from the middle (full speed at the rim); on the pill, up or down.
func move_at(screen_pos: Vector2) -> Vector3:
	var p := _local(screen_pos)
	if _lift_rect().grow(8.0).has_point(p):
		return Vector3(0.0, 1.0 if p.y < PAD * 0.5 else -1.0, 0.0)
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


func _chevron(at: Vector2, dir: Vector2, size: float, lit: bool) -> void:
	var side := Vector2(-dir.y, dir.x)
	var tip := at + dir * size * 0.5
	var back := at - dir * size * 0.5
	var col := Color(PAL.CREAM, 1.0 if lit else 0.7)
	draw_polyline(PackedVector2Array([back + side * size * 0.7, tip, back - side * size * 0.7]),
		col, 3.0 if lit else 2.5, true)
