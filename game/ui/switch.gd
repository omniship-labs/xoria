class_name XoriaSwitch
extends Control
## A 52 by 30 on/off switch: off is a faint pill with a cream knob, on is the
## cream pill with a dark knob.

signal toggled(on: bool)

var on := false:
	set(v):
		on = v
		queue_redraw()
var disabled := false:
	set(v):
		disabled = v
		mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(52, 30)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		on = not on
		toggled.emit(on)
		accept_event()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, Vector2(52, 30))
	var a := 0.45 if disabled else 1.0
	var track := XoriaPalette.PRIMARY if on else XoriaPalette.SWITCH_OFF
	var knob := XoriaPalette.INK if on else XoriaPalette.CREAM
	var box := StyleBoxFlat.new()
	box.bg_color = Color(track, track.a * a)
	box.set_corner_radius_all(15)
	box.anti_aliasing = true
	draw_style_box(box, r)
	var x := 37.0 if on else 15.0
	draw_circle(Vector2(x, 15), 11, Color(knob, a), true, -1.0, true)
