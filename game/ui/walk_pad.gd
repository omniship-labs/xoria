class_name XoriaWalkPad
extends Control
## Walk's touch controls on phones: a thumb stick in the left corner, and a Jump
## button in the right one. The stick's outer ring lights up when it is pushed
## far enough to run. XoriaWalkControls hands it the fingers that land on it.

const PAL = preload("res://game/ui/palette.gd")
const STICK := 136.0
const THROW := STICK * 0.36
const DEAD := 0.12
const SLACK := 18.0
const JUMP := 92.0

enum Part { NONE, STICK_PART, JUMP_PART }

## The stick now: x right, y ahead, up to 1 long.
var stick := Vector2.ZERO
var _fingers := {}
var _knob := Vector2.ZERO


func _init() -> void:
	name = "WalkPad"
	custom_minimum_size = Vector2(STICK + JUMP + 16.0, STICK)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_name = "Walk stick and Jump button"


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		clear()


func centre_of(part: Part) -> Vector2:
	if part == Part.JUMP_PART:
		return Vector2(size.x - JUMP * 0.5 - 6.0, STICK - JUMP * 0.5 - 6.0)
	return Vector2(STICK * 0.5, STICK * 0.5)


func part_at(screen_pos: Vector2) -> Part:
	if not is_visible_in_tree():
		return Part.NONE
	var p := _local(screen_pos)
	if p.distance_to(centre_of(Part.STICK_PART)) <= STICK * 0.5 + SLACK:
		return Part.STICK_PART
	if p.distance_to(centre_of(Part.JUMP_PART)) <= JUMP * 0.5 + SLACK:
		return Part.JUMP_PART
	return Part.NONE


## A finger came down: true when it landed on the stick or the button.
func press(index: int, screen_pos: Vector2) -> bool:
	var part := part_at(screen_pos)
	if part == Part.NONE:
		return false
	if part == Part.STICK_PART and _fingers.values().has(part):
		return true
	_fingers[index] = part
	move_finger(index, screen_pos)
	queue_redraw()
	return true


func owns(index: int) -> bool:
	return _fingers.has(index)


func is_jump(index: int) -> bool:
	return _fingers.get(index, Part.NONE) == Part.JUMP_PART


func move_finger(index: int, screen_pos: Vector2) -> void:
	if _fingers.get(index, Part.NONE) != Part.STICK_PART:
		return
	_knob = (_local(screen_pos) - centre_of(Part.STICK_PART)).limit_length(THROW)
	var v := Vector2(_knob.x, -_knob.y) / THROW
	var push := v.length()
	stick = Vector2.ZERO if push < DEAD else v / push * (push - DEAD) / (1.0 - DEAD)
	queue_redraw()


func release(index: int) -> void:
	if _fingers.get(index, Part.NONE) == Part.STICK_PART:
		_knob = Vector2.ZERO
		stick = Vector2.ZERO
	_fingers.erase(index)
	queue_redraw()


func clear() -> void:
	_fingers.clear()
	_knob = Vector2.ZERO
	stick = Vector2.ZERO
	queue_redraw()


func _local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _draw() -> void:
	var c := centre_of(Part.STICK_PART)
	var r := STICK * 0.5
	var runs := stick.length() >= XoriaWalkControls.RUN_FROM
	draw_circle(c, r, Color(PAL.GLASS, 0.5))
	draw_arc(c, r, 0.0, TAU, 64, Color(PAL.CREAM, 0.9) if runs else Color(PAL.GLASS_EDGE, 0.8),
		3.0 if runs else 1.5, true)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_chevron(c + way * r * 0.7, way, 11.0)
	var held := _fingers.values().has(Part.STICK_PART)
	draw_circle(c + _knob, 24.0, Color(PAL.CREAM, 0.5 if held else 0.28))
	draw_arc(c + _knob, 24.0, 0.0, TAU, 40, Color(PAL.CREAM, 0.7), 1.5, true)
	var j := centre_of(Part.JUMP_PART)
	var down := _fingers.values().has(Part.JUMP_PART)
	draw_circle(j, JUMP * 0.5, Color(PAL.CREAM, 0.45) if down else Color(PAL.GLASS, 0.6))
	draw_arc(j, JUMP * 0.5, 0.0, TAU, 48, Color(PAL.GLASS_EDGE, 0.9), 1.5, true)
	_chevron(j + Vector2.UP * 17.0, Vector2.UP, 17.0)
	var font := get_theme_default_font()
	var word: Vector2 = font.get_string_size("Jump", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, j + Vector2(-word.x * 0.5, 17.0), "Jump", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PAL.CREAM)


func _chevron(at: Vector2, dir: Vector2, px: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var back := at - dir * px * 0.5
	draw_polyline(PackedVector2Array([back + side * px * 0.7, at + dir * px * 0.5, back - side * px * 0.7]),
		Color(PAL.CREAM, 0.85), 2.5, true)
