class_name XoriaTitleScreen
extends Control
## Title: the world from high above, the Xoria logo at the top, and one glass
## bar at the bottom with Play, Explore and Settings (UX spec, mockup "Title
## screen"). Explore comes with play mode 3, so it shows but waits until then.

signal play_pressed
signal settings_pressed

var play_button: Button
var settings_button: Button
var _top: MarginContainer
var _bottom: MarginContainer
var _explore: Button
var _portrait := false


func _init() -> void:
	name = "Title"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var top := MarginContainer.new()
	_top = top
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("margin_top", 56)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	top.add_child(XoriaUI.logo(140))

	var bottom := MarginContainer.new()
	_bottom = bottom
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("margin_bottom", 48)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	var bar := XoriaUI.glass_panel(28, 14, 14)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)
	play_button = XoriaUI.button("Play", true, true, 52)
	play_button.custom_minimum_size.x = 168
	play_button.pressed.connect(func() -> void: play_pressed.emit())
	var explore := XoriaUI.button("Explore", false, false, 52)
	_explore = explore
	explore.custom_minimum_size.x = 140
	explore.tooltip_text = "Comes with Explore mode"
	var settings := XoriaUI.icon_button(XoriaIcon.GEAR, "Settings")
	settings_button = settings
	settings.custom_minimum_size = Vector2(52, 52)
	settings.pressed.connect(func() -> void: settings_pressed.emit())
	for b in [play_button, explore, settings]:
		row.add_child(b)


## Phone portrait (UX spec, canvas board PhoneTop): a smaller logo with
## tighter letter spacing, and a narrower bar within thumb reach.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	for c in _top.get_children():
		c.queue_free()
		_top.remove_child(c)
	_top.add_child(XoriaUI.logo(76, 0.14) if on else XoriaUI.logo(140))
	_top.add_theme_constant_override("margin_top", 72 if on else 56)
	_bottom.add_theme_constant_override("margin_bottom", 40 if on else 48)
	play_button.custom_minimum_size.x = 150 if on else 168
	_explore.custom_minimum_size.x = 112 if on else 140


func on_shown() -> void:
	play_button.grab_focus()
