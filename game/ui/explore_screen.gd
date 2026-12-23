class_name XoriaExploreScreen
extends Control
## Explore (UX spec, Explore mode; mockup "Explore"): free flight over the
## world with only a round Back button at the top left and a big camera
## button for photo mode at the bottom right. A glass strip at the bottom
## names the controls, and fades once the drone has flown a little.
## Everything else on screen is the world, and every drag or key that misses
## a button goes to the drone.

signal back_pressed
signal photo_pressed

const PAL = preload("res://game/ui/palette.gd")
## The hints stay this long after the drone first moves, in seconds.
const HINT_SECONDS := 6.0

var back_button: Button
var photo_button: Button
## Phones only: the fly pad at the bottom left (decision 23 Dec).
var dpad: XoriaDPad
var hints: PanelContainer
var _hint_row: BoxContainer
var _portrait := false
var _touch := false
var _hint_left := -1.0
var _top: MarginContainer
var _bottom: MarginContainer


func _init() -> void:
	name = "Explore"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Drags and keys pass through to the drone.
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_top = MarginContainer.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_top.add_theme_constant_override("margin_left", 28)
	_top.add_theme_constant_override("margin_top", 24)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	back_button = XoriaUI.icon_button(XoriaIcon.BACK, "Back")
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	_top.add_child(back_button)

	_bottom = MarginContainer.new()
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.add_theme_constant_override("margin_left", 32)
	_bottom.add_theme_constant_override("margin_right", 32)
	_bottom.add_theme_constant_override("margin_bottom", 32)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)

	hints = XoriaUI.glass_panel(18, 12, 20)
	hints.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hints.size_flags_vertical = Control.SIZE_SHRINK_END
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.modulate.a = 0.92
	# The hints sit in their own box, so on phones they can stand above the pad.
	_hint_box = MarginContainer.new()
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint_box.size_flags_vertical = Control.SIZE_SHRINK_END
	_bottom.add_child(_hint_box)
	_hint_box.add_child(hints)

	photo_button = XoriaUI.icon_button(XoriaIcon.CAMERA, "Photo mode")
	photo_button.custom_minimum_size = Vector2(68, 68)
	photo_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	photo_button.size_flags_vertical = Control.SIZE_SHRINK_END
	photo_button.pressed.connect(func() -> void: photo_pressed.emit())
	_bottom.add_child(photo_button)

	_touch = DisplayServer.is_touchscreen_available() and (OS.has_feature("mobile")
		or OS.has_feature("web_ios") or OS.has_feature("web_android"))
	dpad = XoriaDPad.new()
	dpad.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	dpad.size_flags_vertical = Control.SIZE_SHRINK_END
	_bottom.add_child(dpad)
	set_touch(_touch)


## On phones the fly pad shows and the hints sit above it.
func set_touch(on: bool) -> void:
	_touch = on
	dpad.visible = on
	_hint_box.add_theme_constant_override("margin_bottom", int(XoriaDPad.TOP + XoriaDPad.PAD + 16.0) if on else 0)
	_fill_hints()


var _hint_box: MarginContainer


## The controls for this device, as short pairs: the key in bold, then what
## it does.
func hint_pairs() -> Array:
	if _touch:
		return [["Drag", "to move"], ["Pinch", "to zoom"], ["Twist", "to turn"],
			["Two fingers", "up or down to tilt"], ["Double tap", "to fly there"],
			["Pad", "to fly, turn, up and down"]]
	return [["Drag", "to move"], ["Scroll", "to zoom"], ["Right-drag", "to turn and tilt"],
		["Double-click", "to fly there"], ["WASD", "to fly"]]


func _fill_hints() -> void:
	if _hint_row:
		hints.remove_child(_hint_row)
		_hint_row.queue_free()
	_hint_row = VBoxContainer.new() if _portrait else HBoxContainer.new()
	_hint_row.add_theme_constant_override("separation", 6 if _portrait else 22)
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.add_child(_hint_row)
	for pair in hint_pairs():
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 5)
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var key := XoriaUI.label(pair[0], 15, PAL.CREAM, 700)
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		var what := XoriaUI.label(pair[1], 15, PAL.CREAM, 500)
		what.autowrap_mode = TextServer.AUTOWRAP_OFF
		one.add_child(key)
		one.add_child(what)
		_hint_row.add_child(one)


## Phone portrait: the hints stack, and sit clear of the camera button.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	_bottom.add_theme_constant_override("margin_bottom", 28 if on else 32)
	hints.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if on else Control.SIZE_SHRINK_CENTER
	_hint_box.size_flags_horizontal = hints.size_flags_horizontal
	_fill_hints()


## Shows the hints again, as when Explore opens.
func on_shown() -> void:
	hints.visible = true
	hints.modulate.a = 0.92
	_hint_left = -1.0


## The drone moved: the hints fade a few seconds later.
func drone_used() -> void:
	if _hint_left < 0.0 and hints.visible:
		_hint_left = HINT_SECONDS


func _process(delta: float) -> void:
	if _hint_left < 0.0 or not visible:
		return
	_hint_left -= delta
	if _hint_left <= 1.0:
		hints.modulate.a = 0.92 * clampf(_hint_left, 0.0, 1.0)
	if _hint_left <= 0.0:
		hints.visible = false
		_hint_left = -1.0


## Escape (or a controller's B) goes back, like the Back button.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()
