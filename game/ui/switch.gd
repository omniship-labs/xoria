class_name XoriaSwitch
extends Control
## A 52 by 30 on/off switch: off is a faint pill with a cream knob, on is the
## cream pill with a dark knob. Its touch area is 52 by 44, the switch drawn
## in the middle. It takes focus, flips with Enter or Space, and tells screen
## readers its name (tooltip_text unless accessibility_name is set) and
## whether it is on.

signal toggled(on: bool)

const TRACK := Vector2(52, 30)

var on := false:
	set(v):
		on = v
		queue_redraw()
		queue_accessibility_update()
var disabled := false:
	set(v):
		disabled = v
		mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_NONE if v else Control.FOCUS_ALL
		queue_redraw()
		queue_accessibility_update()


func _init() -> void:
	custom_minimum_size = Vector2(TRACK.x, XoriaUI.MIN_TOUCH)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Flips the switch as a tap would.
func flip() -> void:
	if disabled:
		return
	on = not on
	toggled.emit(on)


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		flip()
		accept_event()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		flip()
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
		var ae := get_accessibility_element()
		if not ae.is_valid():
			return
		DisplayServer.accessibility_update_set_role(ae, DisplayServer.ROLE_CHECK_BOX)
		DisplayServer.accessibility_update_set_role_description(ae, "switch")
		var n := accessibility_name if not accessibility_name.is_empty() else tooltip_text
		DisplayServer.accessibility_update_set_name(ae, n)
		DisplayServer.accessibility_update_set_checked(ae, on)
		if disabled:
			DisplayServer.accessibility_update_set_flag(ae, DisplayServer.FLAG_DISABLED, true)
		else:
			DisplayServer.accessibility_update_add_action(ae, DisplayServer.ACTION_CLICK, func(_v: Variant) -> void: flip())


func _draw() -> void:
	var r := Rect2(Vector2(0, (size.y - TRACK.y) * 0.5), TRACK)
	var a := 0.45 if disabled else 1.0
	var track := XoriaPalette.PRIMARY if on else XoriaPalette.SWITCH_OFF
	var knob := XoriaPalette.INK if on else XoriaPalette.CREAM
	var box := StyleBoxFlat.new()
	box.bg_color = Color(track, track.a * a)
	box.set_corner_radius_all(15)
	box.anti_aliasing = true
	draw_style_box(box, r)
	if has_focus():
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = XoriaPalette.FOCUS
		ring.set_border_width_all(2)
		ring.set_corner_radius_all(18)
		ring.anti_aliasing = true
		draw_style_box(ring, r.grow(3))
	var x := 37.0 if on else 15.0
	draw_circle(r.position + Vector2(x, 15), 11, Color(knob, a), true, -1.0, true)
