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
		if not has_meta("knob"):
			set_meta("knob", 1.0 if on else 0.0)
		on = v
		# The knob slides across and the track fills in, instead of jumping.
		XoriaUI.ease_value(self, "knob", 1.0 if v else 0.0, func(_t: float) -> void: queue_redraw())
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
		AccessibilityServer.update_set_role(ae, AccessibilityServer.ROLE_CHECK_BOX)
		AccessibilityServer.update_set_role_description(ae, "switch")
		var n := accessibility_name if not accessibility_name.is_empty() else tooltip_text
		AccessibilityServer.update_set_name(ae, n)
		AccessibilityServer.update_set_checked(ae, on)
		if disabled:
			AccessibilityServer.update_set_flag(ae, AccessibilityServer.FLAG_DISABLED, true)
		else:
			AccessibilityServer.update_add_action(ae, AccessibilityServer.ACTION_CLICK, func(_v: Variant) -> void: flip())


func _draw() -> void:
	var r := Rect2(Vector2(0, (size.y - TRACK.y) * 0.5), TRACK)
	var a := 0.45 if disabled else 1.0
	# How far across the knob is: 0 off, 1 on (eases between them).
	var t := float(get_meta("knob", 1.0 if on else 0.0))
	var track := XoriaUI.mix(XoriaPalette.SWITCH_OFF, XoriaPalette.PRIMARY, t)
	var knob := XoriaUI.mix(XoriaPalette.CREAM, XoriaPalette.INK, t)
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
	var x := lerpf(15.0, 37.0, t)
	XoriaCrisp.circle(self, r.position + Vector2(x, 15), 11, Color(knob, a))
