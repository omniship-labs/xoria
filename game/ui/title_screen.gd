class_name XoriaTitleScreen
extends Control
## Title: the world from high above, the Xoria logo at the top, and one glass
## bar at the bottom with Play, Explore, Achievements and Settings (UX spec,
## mockup "Title screen"; Achievements from issue #331).

signal play_pressed
signal explore_pressed
signal settings_pressed
signal achievements_pressed

var play_button: Button
var settings_button: Button
var achievements_button: Button
var _top: MarginContainer
var _bottom: MarginContainer
var _explore: Button
var _row: HBoxContainer
var _portrait := false


func _init() -> void:
	name = "Title"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	add_child(_title_wash())
	var top := MarginContainer.new()
	_top = top
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# The wordmark art has 40 px of room round its letters for the shadow, so
	# the letters start 56 px down, as on the mockup.
	top.add_theme_constant_override("margin_top", 16)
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
	_row = row
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)
	play_button = XoriaUI.button("Play", true, true, 52)
	play_button.custom_minimum_size.x = 168
	play_button.pressed.connect(func() -> void: play_pressed.emit())
	var explore := XoriaUI.button("Explore", true, false, 52)
	_explore = explore
	explore.custom_minimum_size.x = 140
	explore.pressed.connect(func() -> void: explore_pressed.emit())
	var settings := XoriaUI.icon_button(XoriaIcon.GEAR, "Settings")
	settings_button = settings
	settings.custom_minimum_size = Vector2(52, 52)
	settings.pressed.connect(func() -> void: settings_pressed.emit())
	settings.accessibility_name = "Settings"
	var trophy := XoriaUI.icon_button(XoriaIcon.TROPHY, "Achievements")
	achievements_button = trophy
	trophy.accessibility_name = "Achievements"
	trophy.custom_minimum_size = Vector2(52, 52)
	trophy.pressed.connect(func() -> void: achievements_pressed.emit())
	for b in [play_button, explore, trophy, settings]:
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
	_top.add_theme_constant_override("margin_top", 44 if on else 16)
	_bottom.add_theme_constant_override("margin_bottom", 40 if on else 48)
	# Four buttons across a 390 px phone: slimmer pills and round buttons.
	_explore.custom_minimum_size.x = 100 if on else 140
	play_button.custom_minimum_size.x = 120 if on else 168
	for b in [achievements_button, settings_button]:
		b.custom_minimum_size = Vector2(48, 48) if on else Vector2(52, 52)
	_row.add_theme_constant_override("separation", 10 if on else 12)


## The mockup's soft dark pool behind the wordmark: an ellipse 60% of the
## screen wide and 40% tall round a point 22% down, warm near-black at 32%
## fading out by 70% of the way to its edge. The same in both looks, so the
## cream letters read on a bright morning sky too.
func _title_wash() -> Control:
	var g := Gradient.new()
	g.set_color(0, Color(0.04, 0.03, 0.024, 0.32))
	g.set_color(1, Color(0.04, 0.03, 0.024, 0.0))
	g.set_offset(1, 0.7)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var wash := TextureRect.new()
	wash.name = "TitleWash"
	wash.texture = tex
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.set_meta(XoriaThemeSwitch.FIXED, true)
	# 1.2 screens wide, 0.8 tall, centred 22% down.
	wash.anchor_left = -0.1
	wash.anchor_right = 1.1
	wash.anchor_top = 0.22 - 0.4
	wash.anchor_bottom = 0.22 + 0.4
	return wash


## How far the logo and the button bar have faded in (0 hidden, 1 shown),
## for the launch glide. The logo stays where it always sits on screen.
func set_reveal(logo: float, actions: float) -> void:
	_top.modulate.a = logo
	_bottom.modulate.a = actions


func logo_alpha() -> float:
	return _top.modulate.a


func actions_alpha() -> float:
	return _bottom.modulate.a


func on_shown() -> void:
	play_button.grab_focus()
