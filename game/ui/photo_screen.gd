class_name XoriaPhotoScreen
extends Control
## Photo mode (issue #48; UX spec "Photo mode"; canvas board "Explore photo
## mode"): the world is paused and the drone still flies, to frame the shot.
## Done at the top left, a quiet "The world is paused" at the top centre,
## thirds lines to frame by, and a round shutter at the bottom centre. Every
## button and line hides while the shot is taken; a glass note with a small
## picture of the shot then says where it went.

signal done_pressed
signal shutter_pressed

const PAL = preload("res://game/ui/palette.gd")
## How long the saved note stays, in seconds (real time: the world is paused).
const NOTE_SECONDS := 3.0

var done_button: Button
var shutter: Button
var paused_pill: PanelContainer
var note: PanelContainer
var note_picture: TextureRect
var note_label: Label
var thirds: Control
var _note_tween: Tween
var _top: MarginContainer


func _init() -> void:
	name = "Photo"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	thirds = _Thirds.new()
	thirds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thirds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(thirds)

	_top = MarginContainer.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top.add_theme_constant_override("margin_left", 28)
	_top.add_theme_constant_override("margin_right", 28)
	_top.add_theme_constant_override("margin_top", 24)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	done_button = XoriaUI.button("Done", true, false, 44)
	done_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	done_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	done_button.pressed.connect(func() -> void: done_pressed.emit())
	_top.add_child(done_button)
	paused_pill = XoriaUI.glass_panel(999, 10, 18)
	paused_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	paused_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	paused_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paused := XoriaUI.label("The world is paused", 14, PAL.CREAM, 500)
	paused.autowrap_mode = TextServer.AUTOWRAP_OFF
	paused_pill.add_child(paused)
	_top.add_child(paused_pill)

	var bottom := MarginContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("margin_bottom", 36)
	bottom.add_theme_constant_override("margin_right", 32)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	shutter = _shutter_button()
	shutter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	shutter.pressed.connect(func() -> void: shutter_pressed.emit())
	bottom.add_child(shutter)

	note = XoriaUI.glass_panel(16, 8, 8)
	note.size_flags_horizontal = Control.SIZE_SHRINK_END
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_child(row)
	note_picture = TextureRect.new()
	note_picture.custom_minimum_size = Vector2(96, 60)
	note_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	note_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	note_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(note_picture)
	note_label = XoriaUI.label("", 14, PAL.CREAM, 500)
	note_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	note_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(note_label)
	var pad := Control.new()
	pad.custom_minimum_size.x = 4
	row.add_child(pad)
	bottom.add_child(note)


## The round shutter: a cream ring round a cream disc.
func _shutter_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(78, 78)
	b.tooltip_text = "Take the photo"
	b.accessibility_name = "Take the photo"
	b.focus_mode = Control.FOCUS_ALL
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(PAL.CREAM, 0.25)
	ring.border_color = PAL.CREAM
	ring.set_border_width_all(4)
	ring.set_corner_radius_all(999)
	ring.corner_detail = 16
	ring.anti_aliasing = true
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, ring)
	var pressed_ring: StyleBoxFlat = ring.duplicate()
	pressed_ring.bg_color = Color(PAL.CREAM, 0.5)
	b.add_theme_stylebox_override("pressed", pressed_ring)
	var disc := Panel.new()
	var d := StyleBoxFlat.new()
	d.bg_color = PAL.CREAM
	d.set_corner_radius_all(999)
	d.corner_detail = 16
	d.anti_aliasing = true
	disc.add_theme_stylebox_override("panel", d)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP]:
		disc.set_offset(side, 11)
	for side in [SIDE_RIGHT, SIDE_BOTTOM]:
		disc.set_offset(side, -11)
	b.add_child(disc)
	return b


func set_portrait(_on: bool) -> void:
	pass


func on_shown() -> void:
	note.visible = false
	shutter.grab_focus()


## Shows the saved note with a small picture of the shot, then fades it.
func show_saved(image: Image, text: String) -> void:
	note_picture.texture = ImageTexture.create_from_image(image) if image and not image.is_empty() else null
	note_label.text = text
	note.visible = true
	note.modulate.a = 1.0
	if _note_tween:
		_note_tween.kill()
	_note_tween = create_tween()
	# The world is paused (time scale 0), so the note keeps real time.
	_note_tween.set_ignore_time_scale(true)
	_note_tween.tween_interval(NOTE_SECONDS)
	_note_tween.tween_property(note, "modulate:a", 0.0, 0.4)
	_note_tween.tween_callback(func() -> void: note.visible = false)


## Escape (or a controller's B) is Done.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		done_pressed.emit()


## Thin lines at the thirds, to frame by.
class _Thirds extends Control:
	func _draw() -> void:
		var col := Color(XoriaPalette.CREAM, 0.35)
		for i: int in [1, 2]:
			var x := size.x * i / 3.0
			var y := size.y * i / 3.0
			draw_line(Vector2(x, 0), Vector2(x, size.y), col, 1.0)
			draw_line(Vector2(0, y), Vector2(size.x, y), col, 1.0)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()
