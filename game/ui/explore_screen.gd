class_name XoriaExploreScreen
extends Control
## Explore (UX spec, Explore mode; mockup "Explore"): free flight over the
## world with a round Back button and a Walk button at the top left and a big camera
## button for photo mode at the bottom right. A glass strip at the bottom
## names the controls, and fades once the drone has flown a little.
## Everything else on screen is the world, and every drag or key that misses
## a button goes to the drone.

signal back_pressed
signal photo_pressed
## Walk or Fly was pressed: go about as one of the people, or fly again.
signal walk_pressed

const PAL = preload("res://game/ui/palette.gd")
## The hints stay this long after the drone first moves, in seconds.
const HINT_SECONDS := 6.0

var back_button: Button
var photo_button: Button
## Phones only: thumb sticks like a drone controller's (decision 24 Dec).
var sticks: XoriaFlySticks
## Phones only, while walking: a stick to walk and a Jump button.
var walk_pad: XoriaWalkPad
## Beside Back: Walk while flying, Fly while walking.
var walk_button: Button
var walking := false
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(row)
	row.add_child(back_button)
	walk_button = XoriaUI.icon_pill(XoriaIcon.WALK, "Walk")
	walk_button.pressed.connect(func() -> void: walk_pressed.emit())
	row.add_child(walk_button)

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
	# In its own box, so on phones it can stand above the look slider.
	_photo_box = MarginContainer.new()
	_photo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_photo_box.size_flags_vertical = Control.SIZE_SHRINK_END
	_photo_box.add_child(photo_button)
	_bottom.add_child(_photo_box)

	_touch = DisplayServer.is_touchscreen_available() and XoriaPhoneTier.is_phone()
	sticks = XoriaFlySticks.new()
	_bottom.add_child(sticks)
	walk_pad = XoriaWalkPad.new()
	_bottom.add_child(walk_pad)
	set_touch(_touch)
	resized.connect(_refit_hints)


## On phones the thumb sticks show, the camera button stands above the look
## slider, and the hints stack: above the left stick on a tall screen, between
## the sticks on a wide one.
func set_touch(on: bool) -> void:
	_touch = on
	sticks.visible = on and not walking
	walk_pad.visible = on and walking
	var under: Control = walk_pad if walking else sticks
	_photo_box.add_theme_constant_override("margin_bottom",
		int(under.custom_minimum_size.y + XoriaFlySticks.GAP) if on else 0)
	_align_hints()
	_place_hints()
	_fill_hints()


## Walking or flying: the button offers the other, and the controls and hints
## are the ones for it.
func set_walking(on: bool) -> void:
	walking = on
	XoriaUI.set_icon_pill(walk_button, XoriaIcon.DRONE if on else XoriaIcon.WALK, "Fly" if on else "Walk", false)
	set_touch(_touch)
	_show_hints()


var _hint_box: MarginContainer
var _photo_box: MarginContainer


func _place_hints() -> void:
	_hint_box.add_theme_constant_override("margin_bottom",
		int(XoriaFlySticks.STICK + XoriaFlySticks.GAP) if _touch and _over_stick() else 0)


## Whether the hints sit above the left stick: where there is no room for them
## between the two.
func _over_stick() -> bool:
	return _portrait or XoriaHud.stacks(size)


## The controls for this device, as short pairs: the key in bold, then what
## it does.
func hint_pairs() -> Array:
	if walking:
		if _touch:
			return [["Stick", "to walk or run"], ["Drag", "to look round"], ["Rocks and trees", "to climb"]]
		return [["WASD", "to walk"], ["Shift", "to run"], ["Space", "to jump"], ["Drag", "to look round"],
			["Rocks, trees, ladders", "push to climb"]]
	if _touch:
		return [["Left stick", "up, down, turn"], ["Right stick", "to fly"],
			["Eye slider", "to look up or down"], ["Drag", "to move"], ["Pinch", "to zoom"],
			["Double tap", "to fly there"]]
	return [["Drag", "to move"], ["Scroll", "to zoom"], ["Right-drag", "to turn and tilt"],
		["Double-click", "to fly there"], ["WASD", "to fly"]]


## The narrowest screen with room for the hints in one row beside the camera
## button.
const HINTS_ABREAST := 1000.0


func _hints_stack() -> bool:
	return _portrait or _touch or (size.x > 0.0 and size.x < HINTS_ABREAST and size.y >= XoriaHud.LEAST_STACK_HEIGHT)


func _refit_hints() -> void:
	_align_hints()
	_place_hints()
	if (_hint_row is VBoxContainer) != _hints_stack():
		_fill_hints()


func _align_hints() -> void:
	hints.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if _over_stick() or (_hints_stack() and not _touch) \
		else Control.SIZE_SHRINK_CENTER
	_hint_box.size_flags_horizontal = hints.size_flags_horizontal


func _fill_hints() -> void:
	if _hint_row:
		hints.remove_child(_hint_row)
		_hint_row.queue_free()
	_hint_row = VBoxContainer.new() if _hints_stack() else HBoxContainer.new()
	_hint_row.add_theme_constant_override("separation", 6 if _hints_stack() else 22)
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


## Room kept above an achievement's toast, in UI pixels: beside the buttons at
## the top where the screen is wide, under them on an upright phone.
func toast_px() -> float:
	return 84.0 if _portrait else 20.0


## Phone portrait: the hints stack, and sit clear of the camera button.
func set_portrait(on: bool) -> void:
	if on == _portrait:
		return
	_portrait = on
	_bottom.add_theme_constant_override("margin_bottom", 28 if on else 32)
	_align_hints()
	_place_hints()
	_fill_hints()


## Shows the hints again, as when Explore opens.
func on_shown() -> void:
	_show_hints()


func _show_hints() -> void:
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
