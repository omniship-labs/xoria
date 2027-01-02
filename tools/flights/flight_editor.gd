extends Node
## The flight editor: bend the drone's way from one land to another over a view
## of the lands you can turn, then watch it fly. Run this scene from the Godot editor
## (open flight_editor.tscn, then Run Current Scene). Changes are saved at once
## to game/camera/flight_routes.tres, which the game flies.

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
const G := preload("res://game/world/board_geometry.gd")
const M := preload("res://game/camera/camera_math.gd")

## How near the pointer must be to a dot or the line to take hold of it (px).
const GRAB := 18.0
## Metres of board the view from straight above shows from top to bottom.
const MAP_SPAN := 46.0
## The view's lens (degrees): long, so from above it reads as a map.
const LENS := 30.0
## The least the view looks down (degrees), so the pointer always finds ground.
const LOWEST := 22.0
## The handle that raises the chosen point stands this far above it (px).
const HANDLE := 40.0
## A point not aimed anywhere shows its target this far ahead (metres).
const AIM_REACH := 6.0
const TURNS := ["With path", "Early", "Steady", "Late"]
## The automatic way is shown as dots this close to it (metres).
const DOT_FIT := 0.7

var world: XoriaWorld
## The game camera for the screen being edited: the computer's or the phone's.
var rig: XoriaCameraRig
## Editing what phones (upright screens) do.
var phone := false
var _wide_rig: XoriaCameraRig
var _phone_rig: XoriaCameraRig
## The phone's screen, shown while its camera is the one to look through.
var _phone_pane: SubViewportContainer
var _shade: ColorRect
var _shape_buttons: Array[Button] = []

## A phone held upright, in the game's own units, and how big it shows here.
const PHONE := Vector2i(390, 844)
const PHONE_SHOWN := Vector2i(296, 640)
## The one view of the lands: from straight above, or turned and tilted.
var view: Camera3D
var _round := 0.0
var _down := 90.0
var _away := 86.0
var _middle := Vector3.ZERO
var _map_button: Button
var _3d_button: Button
var _title: Label
## The pieces that only show once both lands are chosen.
var _picked_only: Array[Control] = []
var _undo_button: Button
var _resets: Array[Button] = []
## What the held mouse button does: turns the view, or raises the chosen point
## (moving a point is `drag`).
var _turning := false
var _lifting := false
var _press_at := Vector2.ZERO
var _moved := false
## Screen y and height when a raise began, and the height a moved point is at.
var _lift_from := Vector2.ZERO
var _drag_y := 0.0
## The flight as it stands.
var _path: XoriaFlightPath
var _picture: Control
## The mode that adjusts where the camera ends up for each land.
var views: Control
var _views_button: Button
var _flights_button: Button
var _look_card: Control
var _tilting := false
## Where the routes are saved; tests point it elsewhere.
var save_path := XoriaFlightRoutes.PATH

var from := -1
var to := -1
var dots := PackedVector2Array()
var drag := -1
## The dot whose height, tilt and speed the sliders change, or -1.
var selected := -1
## Height and tilt for each dot, where it looks, and each stretch's speed and
## turning (see XoriaFlightRoutes).
var tune := PackedVector3Array()
var looks := PackedVector2Array()
var stretches := PackedVector3Array()
## The chosen stretch (0 is from the start to the first point), or -1.
var leg := -1
var flying := false
var _track := PackedVector2Array()
## Earlier states of this flight, each [points, settings, looks, stretches].
var _undo: Array[Array] = []
var _before: Array = []
var _dot_box: VBoxContainer
var _dot_title: Label
var _sliders: Array[HSlider] = []
var _values: Array[Label] = []
var _preview: SubViewportContainer
var _caption: Label
var _eye: Camera3D
## Dragging the spot the chosen point looks at.
var _aiming := false
## A press on the line that has not moved yet: [stretch, place, height].
var _on_line: Array = []
var _look_label: Label
var _look_reset: Button
var _leg_box: VBoxContainer
var _leg_title: Label
var _turn_buttons: Array[Button] = []
var _other_way: Button
var _reverse: Button
## The timeline: how far through the flight (0 to 1) is shown, and whether it
## is running.
var at_time := 0.0
var playing := false
var _scrubbed := false
var _time_slider: HSlider
var _time_label: Label
var _play_button: Button
var _timeline: PanelContainer
var _seconds := 0.0
## How far a dragged picture has gone sideways, so a tilt does not also turn.
var _swung := 0.0

## Name, lowest, highest, step and the words at either end of each slider:
## height and tilt are a point's, speed is a stretch's.
const SETTINGS := [["Height", 0.5, 15.0, 0.1, "Low", "High"],
	["Camera", -70.0, 30.0, 1.0, "Down", "Up"],
	["Speed", 0.3, 3.0, 0.1, "Slow", "Fast"]]
const ACCENT := Color(1, 0.78, 0.2)
const AIMED := Color(0.35, 0.75, 1.0)
const INK := Color(0.08, 0.09, 0.12, 0.9)
## Button pictures, drawn here so the editor needs no files: SVG paths in a
## 24 by 24 square.
const ICONS := {
	"map": "M3 6l6-3 6 3 6-3v15l-6 3-6-3-6 3z M9 3v15 M15 6v15",
	"cube": "M12 2l9 5v10l-9 5-9-5V7z M3 7l9 5 9-5 M12 12v10",
	"play": "M7 4l13 8-13 8z",
	"pause": "M8 4v16 M16 4v16",
	"mist": "M3 8h13 M6 12h15 M3 16h12",
	"undo": "M9 5L4 10l5 5 M4 10h10a6 6 0 0 1 0 12h-3",
	"reset": "M4 12a8 8 0 1 0 3-6 M7 1v5h5",
	"lands": "M4 7h14l-4-4 M20 17H6l4 4",
	"eye": "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z M12 9a3 3 0 1 0 0 6 3 3 0 1 0 0-6z",
	"screen": "M3 4h18v12H3z M8 20h8 M12 16v4",
	"phone": "M7 2h10v20H7z M11 19h2",
	"trash": "M4 7h16 M9 7V4h6v3 M6 7l1 14h10l1-14 M10 11v6 M14 11v6",
}

var _draw: Control
var _hint: Label
var _bar: HBoxContainer


func _ready() -> void:
	world = WORLD.instantiate()
	add_child(world)
	world.set_night(false)
	_wide_rig = _new_rig(self)
	rig = _wide_rig
	view = Camera3D.new()
	view.fov = LENS
	view.far = 800.0
	# The map stays clear while the picture shows the mist a flight ends in.
	view.cull_mask &= ~XoriaLandShade.MIST_LAYER
	add_child(view)
	_aim()
	_build_ui()
	_show_map()


func _new_rig(parent: Node, routes: XoriaFlightRoutes = null) -> XoriaCameraRig:
	var made: XoriaCameraRig = RIG.instantiate()
	made.world = world
	made.routes = routes
	made.arrived.connect(_on_arrived)
	parent.add_child(made)
	return made


## Switches between what computers (wide screens) and phones (upright) do.
func set_phone(on: bool) -> void:
	if on != phone:
		var routes := rig.routes
		phone = on
		if on and _phone_rig == null:
			_phone_rig = _new_rig(_phone_pane.get_child(0), routes)
		rig = _phone_rig if on else _wide_rig
		rig.routes = routes
		# Only one camera at a time drives the world's weather and detail.
		_wide_rig.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		if _phone_rig:
			_phone_rig.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		flying = false
		view.make_current()
		_undo.clear()
		selected = -1
		leg = -1
		if to >= 0:
			_load()
			set_3d_plain()
			if not views.visible:
				set_3d(false)
		if views.visible and views.land >= 0:
			views.open(views.land)
	_say()


## Where changes are written: the shared book, or the phone's own.
func book() -> XoriaFlightRoutes:
	return rig.routes.upright_layer() if phone else rig.routes


## Where this flight is read from: a phone follows the computer's route until
## it has its own.
func drawn() -> XoriaFlightRoutes:
	return rig.routes.for_flight(phone, from, to)


## A place in the window, in the units of the screen the rig looks through.
func on_rig_screen(at: Vector2) -> Vector2:
	if not phone:
		return at
	return (at - _phone_pane.global_position) * (Vector2(PHONE) / _phone_pane.size)


## The phone's screen, over a dimmed window.
func _build_phone(root: Control) -> void:
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.04, 0.07, 0.85)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	root.add_child(_shade)
	_phone_pane = SubViewportContainer.new()
	_phone_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone_pane.visible = false
	root.add_child(_phone_pane)
	_phone_pane.set_anchors_preset(Control.PRESET_CENTER)
	_phone_pane.offset_left = -PHONE_SHOWN.x / 2.0
	_phone_pane.offset_right = PHONE_SHOWN.x / 2.0
	_phone_pane.offset_top = -PHONE_SHOWN.y / 2.0 + 30.0
	_phone_pane.offset_bottom = PHONE_SHOWN.y / 2.0 + 30.0
	var screen := SubViewport.new()
	screen.gui_disable_input = true
	screen.size = PHONE_SHOWN
	screen.size_2d_override = PHONE
	screen.size_2d_override_stretch = true
	_phone_pane.add_child(screen)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	layer.add_child(_draw)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _look()
	layer.add_child(root)
	_build_phone(root)

	# Whose screen is being edited.
	var shapes := _card(root, Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	shapes.offset_top = 70.0
	shapes.offset_bottom = 70.0
	var both := HBoxContainer.new()
	shapes.add_child(both)
	_shape_buttons = [_button(both, "Computer", set_phone.bind(false), "screen"),
		_button(both, "Phone", set_phone.bind(true), "phone")]
	for b in _shape_buttons:
		b.toggle_mode = true

	# Three small pieces along the top: where the flight goes, how to look at
	# it, and what to do with it.
	var where := _card(root, Control.PRESET_TOP_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 19)
	where.add_child(_title)

	# What is being changed: the flights, or where the camera stops to play.
	var jobs := _card(root, Control.PRESET_CENTER_TOP, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	var job := HBoxContainer.new()
	jobs.add_child(job)
	_flights_button = _button(job, "Flights", show_views.bind(false), "lands")
	_views_button = _button(job, "Playing views", show_views.bind(true), "eye")

	# How to look at the map while changing a flight.
	var switcher := _card(root, Control.PRESET_CENTER_TOP, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	switcher.offset_top = 82.0
	switcher.offset_bottom = 82.0
	_look_card = switcher
	var choice := HBoxContainer.new()
	switcher.add_child(choice)
	_map_button = _button(choice, "From above", set_3d.bind(false), "map")
	_3d_button = _button(choice, "At an angle", set_3d.bind(true), "cube")
	for b: Button in [_map_button, _3d_button, _flights_button, _views_button]:
		b.toggle_mode = true

	var actions := _card(root, Control.PRESET_TOP_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 8)
	actions.add_child(_bar)
	var go := _button(_bar, "Watch it fly", fly, "play", Color.BLACK)
	go.add_theme_stylebox_override("normal", _box(ACCENT, 8))
	go.add_theme_stylebox_override("hover", _box(ACCENT.lightened(0.25), 8))
	go.add_theme_color_override("font_color", Color.BLACK)
	go.add_theme_color_override("font_hover_color", Color.BLACK)
	# Pictures alone for the rest; hovering names them.
	_undo_button = _button(_bar, "", undo, "undo")
	_undo_button.tooltip_text = "Undo"
	_button(_bar, "", automatic, "reset").tooltip_text = "Start this path over"
	_button(_bar, "", restart, "lands").tooltip_text = "Choose other lands"
	for card: Control in [actions]:
		_picked_only.append(card)

	# Along the bottom: one line saying what the mouse does now.
	var foot := _card(root, Control.PRESET_CENTER_BOTTOM, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_hint = Label.new()
	foot.add_child(_hint)

	_build_dot_box(root)
	_build_leg_box(root)
	_build_preview(root)
	_build_timeline(root)
	views = XoriaPlayViews.new()
	views.editor = self
	root.add_child(views)
	root.move_child(views, _phone_pane.get_index() + 1)


static func _box(colour: Color, round_by: int, margin: int = 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(round_by)
	box.set_content_margin_all(margin)
	return box


static func _look() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
	theme.set_stylebox("panel", "PanelContainer", _box(INK, 14, 12))
	var plain := Color(1, 1, 1, 0.1)
	theme.set_stylebox("normal", "Button", _box(plain, 8))
	theme.set_stylebox("hover", "Button", _box(Color(1, 1, 1, 0.22), 8))
	theme.set_stylebox("pressed", "Button", _box(Color(1, 1, 1, 0.38), 8))
	theme.set_stylebox("disabled", "Button", _box(Color(1, 1, 1, 0.03), 8))
	theme.set_stylebox("hover_pressed", "Button", _box(Color(1, 1, 1, 0.38), 8))
	theme.set_constant("h_separation", "Button", 6)
	return theme


## A rounded panel held to one edge or corner of the window, 12 px in.
func _card(root: Control, preset: Control.LayoutPreset, grow_x: Control.GrowDirection,
		grow_y: Control.GrowDirection) -> PanelContainer:
	var panel := PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 12)
	panel.grow_horizontal = grow_x
	panel.grow_vertical = grow_y
	return panel


static func _icon(name_of: String, colour: Color) -> Texture2D:
	var ink := "#" + colour.to_html(false)
	var image := Image.new()
	image.load_svg_from_string(('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
		+ '<path d="%s" fill="%s" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>')
		% [ICONS[name_of], ink if name_of == "play" else "none", ink])
	return ImageTexture.create_from_image(image)


func _button(parent: Control, text: String, action: Callable, icon := "",
		colour := Color.WHITE) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(40, 40)
	if icon:
		button.icon = _icon(icon, colour)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text.is_empty() \
			else HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


## The chosen point's card: two sliders and where it looks.
func _build_dot_box(root: Control) -> void:
	var made := _setting_card(root)
	_dot_box = made[0]
	_dot_title = made[1]
	for i in 2:
		_setting(_dot_box, i)
	var head := HBoxContainer.new()
	_dot_box.add_child(head)
	_look_label = Label.new()
	_look_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_look_label)
	_look_reset = _button(head, "Auto", reset_look)
	_look_reset.custom_minimum_size = Vector2(52, 30)
	var tip := Label.new()
	tip.text = "Drag the blue target to aim the camera."
	tip.add_theme_font_size_override("font_size", 13)
	tip.modulate.a = 0.6
	_dot_box.add_child(tip)
	_button(_dot_box, "Delete this point", func() -> void: delete_dot(selected), "trash")


## The chosen stretch's card: its speed and how it turns.
func _build_leg_box(root: Control) -> void:
	var made := _setting_card(root)
	_leg_box = made[0]
	_leg_title = made[1]
	_setting(_leg_box, 2)
	var label := Label.new()
	label.text = "How it turns"
	_leg_box.add_child(label)
	var row := HBoxContainer.new()
	_leg_box.add_child(row)
	for mode in TURNS.size():
		var b := _button(row, TURNS[mode], set_turning.bind(mode))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_turn_buttons.append(b)
	_other_way = _button(_leg_box, "Turn the other way round", func() -> void: turn_other_way())
	_other_way.toggle_mode = true
	_reverse = _button(_leg_box, "Fly in reverse", func() -> void: fly_in_reverse())
	_reverse.toggle_mode = true


## A card at the bottom left: [its column, its title].
func _setting_card(root: Control) -> Array:
	var card := _card(root, Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	card.offset_bottom = -76.0
	card.offset_top = -76.0
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 300
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	column.visibility_changed.connect(func() -> void: card.visible = column.visible)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 19)
	column.add_child(title)
	return [column, title]


## One slider with its name, its Auto button and words at its ends.
func _setting(box: VBoxContainer, i: int) -> void:
	var head := HBoxContainer.new()
	box.add_child(head)
	var value := Label.new()
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(value)
	_values.append(value)
	var auto := _button(head, "Auto", reset_setting.bind(i))
	auto.custom_minimum_size = Vector2(52, 30)
	_resets.append(auto)
	var row := HBoxContainer.new()
	box.add_child(row)
	for end in 2:
		var word := Label.new()
		word.text = SETTINGS[i][4 + end]
		word.custom_minimum_size.x = 44
		word.modulate.a = 0.6
		row.add_child(word)
	var slider := HSlider.new()
	slider.min_value = SETTINGS[i][1]
	slider.max_value = SETTINGS[i][2]
	slider.step = SETTINGS[i][3]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.drag_started.connect(_remember)
	slider.value_changed.connect(set_setting.bind(i))
	slider.drag_ended.connect(func(_changed: bool) -> void: _save())
	row.add_child(slider)
	row.move_child(slider, 1)
	_sliders.append(slider)


## Along the bottom: play the flight at its real speed, or drag through it.
func _build_timeline(root: Control) -> void:
	_timeline = _card(root, Control.PRESET_CENTER_BOTTOM, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_timeline.add_child(row)
	_play_button = _button(row, "", toggle_play, "play")
	_time_slider = HSlider.new()
	_time_slider.max_value = 1.0
	_time_slider.step = 0.001
	_time_slider.custom_minimum_size = Vector2(360, 28)
	_time_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_time_slider.focus_mode = Control.FOCUS_NONE
	_time_slider.scrollable = false
	_time_slider.value_changed.connect(scrub)
	_time_slider.draw.connect(_paint_marks)
	_time_slider.gui_input.connect(_mark_input)
	row.add_child(_time_slider)
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 92
	row.add_child(_time_label)


## When (0 to 1) the drone is halfway along stretch k: where its arrow sits.
func arrow_time(k: int) -> float:
	var s0 := _place(k - 1) if k > 0 else 0.0
	var s1 := _place(k) if k < dots.size() else 1.0
	return _path.time_at((s0 + s1) * 0.5)


## Where point i is on the timeline, in the slider's own space.
func mark_on_timeline(i: int) -> Vector2:
	var half := _time_slider.get_theme_icon("grabber").get_width() * 0.5
	return Vector2(lerpf(half, _time_slider.size.x - half, _path.time_at(_place(i))),
		_time_slider.size.y * 0.5)


## The points, numbered, where the drone passes them in time.
func _paint_marks() -> void:
	if to < 0 or _path == null:
		return
	var font := _time_slider.get_theme_default_font()
	for i in dots.size():
		var at := mark_on_timeline(i)
		_time_slider.draw_circle(at, 9.0, Color.BLACK)
		_time_slider.draw_circle(at, 7.5, Color(1, 0.4, 0.1) if i == selected else Color.WHITE)
		var number := str(i + 1)
		var wide := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		_time_slider.draw_string(font, at + Vector2(-wide * 0.5, 4.0), number,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK)


## A click on a point's mark goes to that moment and chooses the point.
func _mark_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if not button or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT \
			or to < 0 or _path == null:
		return
	for i in dots.size():
		if absf(mark_on_timeline(i).x - button.position.x) < 9.0:
			choose_at_time(i)
			_time_slider.accept_event()
			return


## Chooses point i and shows the moment the drone passes it.
func choose_at_time(i: int) -> void:
	selected = i
	leg = -1
	playing = false
	_show_time(_path.time_at(_place(i)))


## Shows the flight as it is t of the way through its time (0 to 1).
func scrub(t: float) -> void:
	playing = false
	_show_time(t)


func toggle_play() -> void:
	playing = not playing
	if playing and at_time >= 1.0:
		at_time = 0.0
	_show_time(at_time)


func _show_time(t: float) -> void:
	at_time = clampf(t, 0.0, 1.0)
	_scrubbed = true
	_say()


func _process(delta: float) -> void:
	if not playing or _seconds <= 0.0:
		return
	at_time = minf(at_time + delta / _seconds, 1.0)
	playing = at_time < 1.0
	_say()


## What the drone sees at the chosen dot; dragging it tilts the camera.
func _build_preview(root: Control) -> void:
	var card := _card(root, Control.PRESET_BOTTOM_RIGHT, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_picture = card
	var column := VBoxContainer.new()
	card.add_child(column)
	var caption := Label.new()
	_caption = caption
	caption.add_theme_font_size_override("font_size", 14)
	column.add_child(caption)
	_preview = SubViewportContainer.new()
	_preview.custom_minimum_size = Vector2(360, 202)
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview.stretch = true
	_preview.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	_preview.gui_input.connect(_tilt_input)
	column.add_child(_preview)
	var view := SubViewport.new()
	view.gui_disable_input = true
	_preview.add_child(view)
	_eye = Camera3D.new()
	_eye.near = 0.1
	_eye.far = 800.0
	view.add_child(_eye)


## Dragging the picture pulls the scenery with it: down looks up, and sideways
## turns the camera.
func _tilt_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and selected >= 0:
			_tilting = true
			_scrubbed = false
			_swung = 0.0
			_remember()
		elif _tilting:
			_tilting = false
			if _state() == _undo.back():
				_undo.pop_back()
			_save()
			_say()
	var motion := event as InputEventMouseMotion
	if motion and _tilting and selected >= 0:
		if not is_zero_approx(motion.relative.y):
			var now: float = _sliders[1].value
			set_setting(clampf(now + motion.relative.y * 0.4, SETTINGS[1][1], SETTINGS[1][2]), 1)
		_swung += motion.relative.x
		if absf(_swung) > 12.0:
			var here := _at_dot(selected)
			var ahead := -here.basis.z
			var way := Vector2(ahead.x, ahead.z).normalized().rotated(deg_to_rad(-_swung * 0.3))
			_swung = 0.0
			aim_at(Vector2(here.origin.x, here.origin.z) + way * AIM_REACH)


## The drone's camera as it passes point i.
func _at_dot(i: int) -> Transform3D:
	# Not drawn yet: the dot's place is the nearest on the drone's own way.
	return _path.frame(_path.time_at(_place(i)))


## The ground under the drone, also where it flies under a tree or a bridge.
func _ground_below(at: Vector3) -> float:
	if world.room and world.room.at(at.x, at.z, at.y).y < XoriaDroneRoom.SKY:
		return world.room.at(at.x, at.z, at.y).x - XoriaDroneRoom.APART
	return world.terrain.height_at(at.x, at.z)


## The cards and the picture, for what is chosen and where the timeline is.
func _show_cards() -> void:
	var ready := to >= 0 and not flying and _path != null \
		and not (views != null and views.visible)
	_timeline.visible = ready
	_dot_box.visible = ready and selected >= 0 and selected < dots.size()
	_leg_box.visible = ready and leg >= 0 and leg < stretches.size()
	_picture.visible = ready and (_dot_box.visible or _scrubbed)
	if not ready:
		playing = false
		rig.arrival_land = -1
		return
	# The mist comes in where the flight ends, as in the game.
	rig.arrival_land = to if _scrubbed and at_time >= 1.0 else -1
	_seconds = rig.flight_length(rig.land_pose(from), rig.land_pose(to))
	_time_slider.set_value_no_signal(at_time)
	_time_slider.queue_redraw()
	_time_label.text = "%.1f of %.1f s" % [at_time * _seconds, _seconds]
	_play_button.icon = _icon("pause" if playing else "play", Color.WHITE)
	_play_button.tooltip_text = "Pause" if playing else "Play at real speed"
	if _picture.visible:
		# Upright for a phone, and the card shrinks to it.
		_preview.custom_minimum_size = Vector2(150, 325) if phone else Vector2(360, 202)
		_picture.reset_size()
		var xf := _path.frame(at_time) if _scrubbed else _at_dot(selected)
		var board := world.board.global_transform
		_eye.fov = rig.vfov
		_eye.global_transform = Transform3D(board.basis.orthonormalized() * xf.basis, board * xf.origin)
		_caption.text = "What the camera sees" if _scrubbed or selected < 0 \
			else "From this point. Drag to look around."
	if _dot_box.visible:
		var xf := _at_dot(selected)
		_dot_title.text = "Point %d of %d" % [selected + 1, dots.size()]
		var now := [xf.origin.y - _ground_below(xf.origin),
			-rad_to_deg(asin(clampf(xf.basis.z.y, -1.0, 1.0)))]
		for i in 2:
			var own: bool = tune[selected][i] <= XoriaFlightRoutes.AUTO
			_show_setting(i, now[i] if own else tune[selected][i], own)
		var aimed := looks[selected].x > XoriaFlightRoutes.AUTO
		_look_label.text = "Looks: at the target" if aimed else "Looks: the way it flies"
		_look_reset.disabled = not aimed
	if _leg_box.visible:
		var first := "start" if leg == 0 else "point %d" % leg
		var last := "the end" if leg == dots.size() else "point %d" % (leg + 1)
		_leg_title.text = "From %s to %s" % [first, last]
		var now := stretches[leg]
		_show_setting(2, now.x, is_equal_approx(now.x, 1.0))
		for mode in _turn_buttons.size():
			_turn_buttons[mode].set_pressed_no_signal(int(now.y) == mode)
		_other_way.set_pressed_no_signal(int(now.z) & XoriaFlightRoutes.OTHER_WAY != 0)
		_reverse.set_pressed_no_signal(int(now.z) & XoriaFlightRoutes.REVERSE != 0)


func _show_setting(i: int, value: float, own: bool) -> void:
	_sliders[i].set_value_no_signal(value)
	_values[i].text = "%s: %s" % [SETTINGS[i][0], _in_words(i, value)]
	_resets[i].disabled = own


static func _in_words(which: int, value: float) -> String:
	if which == 0:
		return "%.1f m off the ground" % value
	if which == 1:
		if absf(value) < 0.5:
			return "level"
		return "%d° %s" % [roundi(absf(value)), "down" if value < 0.0 else "up"]
	if is_equal_approx(value, 1.0):
		return "normal"
	return "%.1f times %s" % [value, "as fast"]


## Gives the chosen point's height or tilt, or the chosen stretch's speed, back
## to the drone.
func reset_setting(which: int) -> void:
	if (which == 2 and leg < 0) or (which < 2 and selected < 0):
		return
	_remember()
	set_setting(1.0 if which == 2 else XoriaFlightRoutes.AUTO, which)
	_save()


## Sets height (0) or tilt (1) at the chosen point, or the speed (2) of the
## chosen stretch.
func set_setting(value: float, which: int) -> void:
	_scrubbed = false
	if which == 2:
		if leg < 0:
			return
		var l := stretches[leg]
		l.x = value
		stretches[leg] = l
	else:
		if selected < 0:
			return
		var t := tune[selected]
		t[which] = value
		tune[selected] = t
	_apply_tune()


## Aims the camera at a place on the ground as it passes the chosen point.
func aim_at(spot: Vector2) -> void:
	if selected < 0:
		return
	_scrubbed = false
	looks[selected] = spot
	_apply_tune()


func reset_look() -> void:
	if selected < 0:
		return
	_remember()
	aim_at(XoriaFlightRoutes.NO_AIM)
	_save()


## How the chosen stretch turns (XoriaFlightRoutes.TURN_).
func set_turning(mode: int) -> void:
	if leg < 0:
		return
	_remember()
	var l := stretches[leg]
	l.y = mode
	stretches[leg] = l
	_apply_tune()
	_save()


func turn_other_way() -> void:
	_flip(XoriaFlightRoutes.OTHER_WAY)


## Backs along the chosen stretch, or faces forward again.
func fly_in_reverse() -> void:
	_flip(XoriaFlightRoutes.REVERSE)


func _flip(flag: int) -> void:
	if leg < 0:
		return
	_remember()
	var l := stretches[leg]
	l.z = int(l.z) ^ flag
	stretches[leg] = l
	_apply_tune()
	_save()


func reset_dot() -> void:
	if selected < 0:
		return
	_remember()
	tune[selected] = Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0)
	looks[selected] = XoriaFlightRoutes.NO_AIM
	_apply_tune()
	_save()


func _apply_tune() -> void:
	_write()
	_rebuild()
	_say()


func _write() -> void:
	book().set_route(from, to, dots, tune, looks, stretches)


func _state() -> Array:
	var k := XoriaFlightRoutes.key(from, to)
	return [book().routes.get(k, PackedVector2Array()).duplicate(),
		book().tweaks.get(k, PackedVector3Array()).duplicate(),
		book().aims.get(k, PackedVector2Array()).duplicate(),
		book().legs.get(k, PackedVector3Array()).duplicate()]


func _remember() -> void:
	_undo.append(_state())


## The two ready-made views: straight down on the whole board, or at an angle
## on the chosen flight. From either the view can be turned at will.
func set_3d(on: bool) -> void:
	if views.visible:
		show_views(false)
	_round = 0.0
	_down = 90.0
	_away = MAP_SPAN * 0.5 / tan(deg_to_rad(LENS) * 0.5)
	_middle = Vector3.ZERO
	# A phone's flights run far south of the board: fit the whole path in.
	var south := G.HALF_BOARD
	if _path:
		# High points show further out than the ground under them.
		for p in _path.points:
			south = maxf(south, p.z + p.y * 0.35)
	if on and to >= 0:
		var a := G.land_center(from)
		var b := G.land_center(to)
		_down = 40.0
		_middle = (a + b) * 0.5
		_middle.z += (south - G.HALF_BOARD) * 0.5
		_away = (a.distance_to(b) * 0.7 + 18.0 + south - G.HALF_BOARD) * 2.6
	elif south > G.HALF_BOARD + 3.0:
		var span := south + G.HALF_BOARD + 12.0
		_middle = Vector3(0.0, 0.0, (south - G.HALF_BOARD) * 0.5)
		_away = span * 0.5 / tan(deg_to_rad(LENS) * 0.5)
	_aim()
	_say()


func _aim() -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(_round)) * Basis(Vector3.RIGHT, deg_to_rad(-_down))
	var board := world.board.global_transform
	view.global_transform = Transform3D(board.basis.orthonormalized() * turn,
		board * (_middle + turn.z * _away))
	if _draw:
		_draw.queue_redraw()


## Turns the view round the lands and tilts it (degrees).
func turn_view(round_by: float, down_by: float) -> void:
	_round = wrapf(_round + round_by, -180.0, 180.0)
	_down = clampf(_down + down_by, LOWEST, 90.0)
	_aim()
	_say()


## Comes nearer (less than 1) or goes further, holding the ground under `at`.
func zoom_view(by: float, at: Vector2) -> void:
	var under := to_ground(at)
	var held := Vector3(under.x, 0.0, under.y)
	var away := clampf(_away * by, 25.0, 170.0)
	_middle = held + (_middle - held) * (away / _away)
	_middle = _middle.clamp(Vector3(-18, 0, -18), Vector3(18, 0, 18))
	_away = away
	_aim()


func _say() -> void:
	var through_phone: bool = phone and (flying or (views.visible and views.land >= 0))
	_phone_pane.visible = through_phone
	_shade.visible = through_phone
	for i in _shape_buttons.size():
		_shape_buttons[i].set_pressed_no_signal((i == 1) == phone)
	_shape_buttons[0].get_parent().get_parent().visible = not flying
	_show_cards()
	var looking := views != null and views.visible
	_views_button.set_pressed_no_signal(looking)
	_flights_button.set_pressed_no_signal(not looking)
	_views_button.get_parent().get_parent().visible = not flying
	_look_card.visible = not looking and not flying
	for card in _picked_only:
		card.visible = to >= 0 and not flying
	var above := _down >= 89.5 and is_zero_approx(_round)
	_map_button.set_pressed_no_signal(above)
	_3d_button.set_pressed_no_signal(not above)
	_undo_button.disabled = _undo.is_empty()
	_title.get_parent().visible = not flying
	if from < 0:
		_title.text = "Step 1: click the land to fly from"
	elif to < 0:
		_title.text = "Step 2: click the land to fly to"
	else:
		_title.text = "%s to %s" % [_name(from), _name(to)]
	if flying:
		_hint.text = "Click anywhere to stop and go back."
	elif to < 0:
		_hint.text = "Drag to turn the view. Scroll to zoom."
	else:
		_hint.text = "Drag the line to bend it. Click a point or the line for its settings."
		if phone and drawn() != book():
			_hint.text = "Phones follow the computer's path until you change it here."
	# The timeline takes the bottom of the window once a flight is chosen.
	_hint.get_parent().visible = flying or to < 0 or (selected < 0 and leg < 0)
	var hint_up := -76.0 if _timeline.visible else -12.0
	_hint.get_parent().offset_bottom = hint_up
	_hint.get_parent().offset_top = hint_up
	if looking:
		_map_button.set_pressed_no_signal(false)
		_3d_button.set_pressed_no_signal(false)
		for card in _picked_only:
			card.visible = false
		_title.text = "Where the camera stops to play" if views.land < 0 \
			else "Playing view: %s" % _name(views.land)
		_hint.text = "Click a land." if views.land < 0 \
			else "Drag to move the view. Scroll to come closer."
		_hint.get_parent().visible = views.land < 0
	_draw.queue_redraw()


static func _name(land: int) -> String:
	return str(XoriaLandArt.LANDS[land]).capitalize()


## Into or out of the playing-view mode. It starts on the land the flight goes
## to; with none chosen, the next click on a land picks one.
func show_views(on: bool) -> void:
	if views.visible == on:
		_say()
		return
	views.visible = on
	views.land = -1
	views.spot = -1
	if on:
		selected = -1
		leg = -1
		if to >= 0:
			views.open(to)
			return
		set_3d_plain()
	else:
		view.make_current()
		if to >= 0:
			_load()
	_say()


## Straight down on the whole board.
func set_3d_plain() -> void:
	_round = 0.0
	_down = 90.0
	_away = MAP_SPAN * 0.5 / tan(deg_to_rad(LENS) * 0.5)
	_middle = Vector3.ZERO
	view.make_current()
	_aim()


func restart() -> void:
	from = -1
	to = -1
	selected = -1
	leg = -1
	playing = false
	_scrubbed = false
	dots.clear()
	_track.clear()
	_path = null
	_undo.clear()
	view.make_current()
	set_3d(false)


## Shows the route from one land to another, ready to change.
func pick(a: int, b: int) -> void:
	from = a
	to = b
	selected = -1
	leg = -1
	at_time = 0.0
	playing = false
	_scrubbed = false
	_undo.clear()
	_load()
	set_3d(false)


func _load() -> void:
	dots = drawn().route(from, to)
	tune = drawn().tweak(from, to)
	looks = drawn().aim(from, to)
	stretches = drawn().leg(from, to)
	_rebuild()
	if dots.is_empty():
		dots = _simplify(_track, DOT_FIT)
		for i in dots.size():
			tune.append(Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0))
			looks.append(XoriaFlightRoutes.NO_AIM)
		for i in dots.size() + 1:
			stretches.append(XoriaFlightRoutes.PLAIN_LEG)
	selected = mini(selected, dots.size() - 1)
	leg = mini(leg, dots.size())
	_say()


func _rebuild() -> void:
	_path = rig.flight_path(rig.land_pose(from), rig.land_pose(to))
	_track = _path._track_points
	_draw.queue_redraw()


## Keeps the dots as this flight's route and saves.
func _keep() -> void:
	_write()
	_save()
	_rebuild()
	_say()


func _save() -> void:
	var error := ResourceSaver.save(rig.routes, save_path)
	if error != OK:
		push_error("Could not save the flight routes: %s" % error_string(error))


func undo() -> void:
	if _undo.is_empty():
		return
	var was: Array = _undo.pop_back()
	book().set_route(from, to, was[0], was[1], was[2], was[3])
	_save()
	_load()


## Forgets the drawn route: the drone finds its own way again.
func automatic() -> void:
	_remember()
	selected = -1
	leg = -1
	book().set_route(from, to, PackedVector2Array())
	book().set_route(to, from, PackedVector2Array())
	_save()
	_load()


func fly() -> void:
	if to < 0:
		return
	flying = true
	playing = false
	rig.view_land(from, true)
	rig.camera.make_current()
	_phone_pane.visible = phone
	_shade.visible = phone
	rig.view_land(to)
	_say()


func _on_arrived() -> void:
	if not flying:
		return
	await get_tree().create_timer(1.0).timeout
	if flying and not rig.is_flying():
		_show_map()


func _show_map() -> void:
	flying = false
	view.make_current()
	_say()


## Where a place (board x, z, at height y) shows on screen.
func to_screen(p: Vector2, y: float = 0.0) -> Vector2:
	return view.unproject_position(world.board.global_transform * Vector3(p.x, y, p.y))


## The place at height y that shows at `at`.
func to_ground(at: Vector2, y: float = 0.0) -> Vector2:
	var back := world.board.global_transform.affine_inverse()
	var origin := back * view.project_ray_origin(at)
	var dir := back.basis * view.project_ray_normal(at)
	var p := origin + dir * ((y - origin.y) / minf(dir.y, -0.01))
	return Vector2(p.x, p.z).clamp(Vector2.ONE * -23.0, Vector2.ONE * 23.0)


## How far along the way (0 to 1) a point of the route lies.
func _place(i: int) -> float:
	if i < _path.dot_places.size():
		return _path.dot_places[i]
	return float(_nearest(dots[i])) / maxi(_track.size() - 1, 1)


## A point where the drone passes it, up in the air.
func _in_air(i: int) -> Vector3:
	return _path.frame(_path.time_at(_place(i))).origin


func _on_screen(p: Vector3) -> Vector2:
	return to_screen(Vector2(p.x, p.z), p.y)


## Where point i is taken hold of on screen.
func dot_on_screen(i: int) -> Vector2:
	return _on_screen(_in_air(i))


## The handle that raises the chosen point.
func handle_on_screen() -> Vector2:
	return dot_on_screen(selected) + Vector2(0.0, -HANDLE)


## The place the chosen point looks at: its target, or else a little way ahead.
func _aim_spot() -> Vector2:
	if looks[selected].x > XoriaFlightRoutes.AUTO:
		return looks[selected]
	var here := _at_dot(selected)
	var ahead := -here.basis.z
	return Vector2(here.origin.x, here.origin.z) + Vector2(ahead.x, ahead.z).normalized() * AIM_REACH


## Where that target is taken hold of on screen.
func aim_on_screen() -> Vector2:
	var spot := _aim_spot()
	return to_screen(spot, world.terrain.height_at(spot.x, spot.y))


## A button let go anywhere ends a drag, also over a panel.
func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
		release()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if flying:
		if button and button.pressed:
			rig.skip_flight()
			_show_map()
	elif views.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_Z \
				and event.is_command_or_control_pressed():
			views.undo()
	elif button and button.pressed:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				press(button.position)
			MOUSE_BUTTON_RIGHT:
				remove_at(button.position)
			MOUSE_BUTTON_WHEEL_UP:
				zoom_view(0.9, button.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_view(1.1, button.position)
	elif motion and (_turning or _lifting or _aiming or drag >= 0 or not _on_line.is_empty()):
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drag_to(motion.position, motion.relative)
		else:
			release() # let go where no release reached us
	elif event is InputEventMagnifyGesture:
		zoom_view(1.0 / event.factor, event.position)
	elif event is InputEventPanGesture:
		zoom_view(1.0 + event.delta.y * 0.03, event.position)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_Z \
			and event.is_command_or_control_pressed():
		undo()


## Takes hold of whatever is under the pointer: the raise handle, the target, a
## point, the line (drag to bend it, click to choose the stretch), or else the
## view itself.
func press(at: Vector2) -> void:
	_press_at = at
	_moved = false
	if to < 0:
		_turning = true
		return
	_before = _state()
	playing = false
	_scrubbed = false
	if selected >= 0 and handle_on_screen().distance_to(at) < GRAB:
		_lifting = true
		_lift_from = Vector2(at.y, _sliders[0].value)
		return
	if selected >= 0 and aim_on_screen().distance_to(at) < GRAB:
		_aiming = true
		return
	drag = _dot_at(at)
	if drag >= 0:
		selected = drag
		leg = -1
		_drag_y = _in_air(drag).y
		_say()
		return
	_on_line = _segment_at(at)
	_turning = _on_line.is_empty()


func drag_to(at: Vector2, by: Vector2 = Vector2.ZERO) -> void:
	# A shaky click is still a click.
	_moved = _moved or at.distance_to(_press_at) > 4.0
	if not _moved:
		return
	if not _on_line.is_empty():
		_add_dot(_on_line)
		_on_line = []
	if _turning:
		turn_view(-by.x * 0.35, by.y * 0.3)
	elif _lifting:
		# As far as the point would move on screen, at its distance.
		var away := view.global_position.distance_to(world.board.global_transform * _in_air(selected))
		var metres := 2.0 * away * tan(deg_to_rad(LENS) * 0.5) / get_viewport().get_visible_rect().size.y
		set_setting(clampf(_lift_from.y + (_lift_from.x - at.y) * metres,
			SETTINGS[0][1], SETTINGS[0][2]), 0)
	elif _aiming:
		var spot := _aim_spot()
		aim_at(to_ground(at, world.terrain.height_at(spot.x, spot.y)))
	elif drag >= 0:
		dots[drag] = to_ground(at, _drag_y)
		_write()
		_rebuild()


## A new point on a stretch, which becomes two with the same settings.
func _add_dot(spot: Array) -> void:
	drag = spot[0]
	dots.insert(drag, spot[1])
	tune.insert(drag, Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0))
	looks.insert(drag, XoriaFlightRoutes.NO_AIM)
	stretches.insert(drag, stretches[drag])
	_drag_y = spot[2]
	selected = drag
	leg = -1
	_keep()


func release() -> void:
	if _turning:
		_turning = false
		if not _moved:
			if to < 0:
				_choose_land(_press_at)
			else:
				selected = -1
				leg = -1
				_say()
		return
	if not _on_line.is_empty():
		leg = _on_line[0]
		selected = -1
		_on_line = []
		_say()
		return
	if drag < 0 and not _lifting and not _aiming:
		return
	drag = -1
	_lifting = false
	_aiming = false
	if book().routes.has(XoriaFlightRoutes.key(from, to)):
		if _state() != _before:
			_undo.append(_before)
			_save()
	_say()


func _choose_land(at: Vector2) -> void:
	var under := to_ground(at)
	var land := G.land_at_point(Vector3(under.x, 0.0, under.y))
	if land < 0 or land == from:
		return
	if from < 0:
		from = land
		_say()
	else:
		pick(from, land)


func remove_at(at: Vector2) -> void:
	delete_dot(_dot_at(at))


func delete_dot(i: int) -> void:
	if to < 0 or i < 0 or i >= dots.size() or dots.size() <= 1:
		return
	_remember()
	dots.remove_at(i)
	tune.remove_at(i)
	looks.remove_at(i)
	# The two stretches beside it become one, set like the first.
	stretches.remove_at(i + 1)
	selected = -1
	leg = -1
	_keep()


func _dot_at(at: Vector2) -> int:
	var best := -1
	var near := GRAB
	for i in dots.size():
		var d := dot_on_screen(i).distance_to(at)
		if d < near:
			near = d
			best = i
	return best


## The new point a press on the line makes: [where in the list, where on the
## ground, how high the drone is there], or empty if the line is not there.
func _segment_at(at: Vector2) -> Array:
	var hit := -1
	var near := GRAB
	var air := _path.points
	for i in range(1, air.size()):
		var on := Geometry2D.get_closest_point_to_segment(at, _on_screen(air[i - 1]), _on_screen(air[i]))
		if on.distance_to(at) < near:
			near = on.distance_to(at)
			hit = i
	if hit < 0:
		return []
	var s := _path.along_at(float(hit) / (air.size() - 1))
	# Before the first point that lies further along.
	var k := 0
	while k < dots.size() and _place(k) < s:
		k += 1
	return [k, _track[roundi(s * (_track.size() - 1))], air[hit].y]


func _nearest(p: Vector2) -> int:
	var best := 0
	for i in _track.size():
		if _track[i].distance_squared_to(p) < _track[best].distance_squared_to(p):
			best = i
	return best


## The few points that keep a line within `fit` metres of itself (without its
## two ends), at least one.
static func _simplify(line: PackedVector2Array, fit: float) -> PackedVector2Array:
	var keep := {}
	var stack: Array[Vector2i] = [Vector2i(0, line.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var far := -1
		var most := fit
		for i in range(span.x + 1, span.y):
			var d := line[i].distance_to(
				Geometry2D.get_closest_point_to_segment(line[i], line[span.x], line[span.y]))
			if d > most:
				most = d
				far = i
		if far >= 0:
			keep[far] = true
			stack.append(Vector2i(span.x, far))
			stack.append(Vector2i(far, span.y))
	var at := keep.keys()
	at.sort()
	var out := PackedVector2Array()
	for i: int in at:
		out.append(line[i])
	if out.is_empty():
		out.append(line[line.size() / 2])
	return out


func _paint() -> void:
	if flying or (views.visible and views.land >= 0):
		# Nothing drawn over a camera's own picture.
		return
	var font := _draw.get_theme_default_font()
	for land in 9:
		var c := Vector2(G.land_center(land).x, G.land_center(land).z)
		var half := G.LAND_SIZE * 0.5
		var corners := PackedVector2Array()
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
			corners.append(to_screen(c + k * half))
		var chosen := land == from or land == to
		_draw.draw_polyline(corners, Color(1, 1, 1, 0.9 if chosen else 0.25), 4.0 if chosen else 1.0, true)
		if chosen:
			var word := "From" if land == from else "To"
			var mid := to_screen(c) - Vector2(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x * 0.5, 0)
			_draw.draw_string_outline(font, mid, word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, Color.BLACK)
			_draw.draw_string(font, mid, word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	if to < 0 or _path == null:
		return
	var air := _path.points
	var points := PackedVector2Array()
	for p in air:
		points.append(_on_screen(p))
	# Posts down to the ground show the height, once the view is tilted.
	if _down < 85.0:
		for i in range(0, air.size(), 12):
			var foot := to_screen(Vector2(air[i].x, air[i].z), world.terrain.height_at(air[i].x, air[i].z))
			_draw.draw_line(points[i], foot, Color(1, 0.85, 0.2, 0.7), 2.0, true)
			_draw.draw_circle(foot, 3.0, Color(1, 0.85, 0.2, 0.7))
	_draw.draw_polyline(points, Color(0, 0, 0, 0.7), 9.0, true)
	_draw.draw_polyline(points, ACCENT, 5.0, true)
	if leg >= 0 and leg < stretches.size():
		var chosen := PackedVector2Array()
		var s0 := _place(leg - 1) if leg > 0 else 0.0
		var s1 := _place(leg) if leg < dots.size() else 1.0
		for i in air.size():
			var s := _path.along_at(float(i) / (air.size() - 1))
			if s >= s0 - 0.005 and s <= s1 + 0.005:
				chosen.append(points[i])
		if chosen.size() > 1:
			_draw.draw_polyline(chosen, Color.WHITE, 7.0, true)
	# An arrowhead on each stretch shows which way it flies; in reverse it
	# points back, the way the drone faces, and is blue.
	for k in stretches.size():
		var i := clampi(roundi(arrow_time(k) * (points.size() - 1)), 0, points.size() - 4)
		var back := int(stretches[k].z) & XoriaFlightRoutes.REVERSE != 0
		var ahead := (points[i + 3] - points[i]).normalized() * (-1.0 if back else 1.0)
		var side := ahead.orthogonal()
		var head := PackedVector2Array([points[i] + ahead * 14.0,
			points[i] + side * 10.0, points[i] - side * 10.0])
		_draw.draw_colored_polygon(head, AIMED if back else ACCENT)
		head.append(head[0])
		_draw.draw_polyline(head, Color.BLACK, 1.5, true)
	for end: Vector2 in [points[0], points[points.size() - 1]]:
		_draw.draw_circle(end, 9.0, Color.BLACK)
		_draw.draw_circle(end, 6.0, ACCENT)
	for i in dots.size():
		var at := dot_on_screen(i)
		_draw.draw_circle(at, 11.0, Color.BLACK)
		_draw.draw_circle(at, 8.0, Color(1, 0.4, 0.1) if i == selected else Color.WHITE)
	if _scrubbed:
		# Where the drone is on the timeline, and which way it looks.
		var xf := _path.frame(at_time)
		var here := _on_screen(xf.origin)
		var ahead := -xf.basis.z
		var tip := _on_screen(xf.origin + Vector3(ahead.x, 0.0, ahead.z).normalized() * 3.0)
		_draw.draw_line(here, tip, Color.BLACK, 7.0, true)
		_draw.draw_line(here, tip, AIMED, 4.0, true)
		_draw.draw_circle(here, 12.0, Color.BLACK)
		_draw.draw_circle(here, 9.0, AIMED)
	if selected >= 0 and selected < dots.size():
		# The target the camera looks at from here: drag it to aim.
		var mark := aim_on_screen()
		_draw.draw_dashed_line(dot_on_screen(selected), mark, AIMED, 2.0, 8.0, true)
		_draw.draw_circle(mark, 13.0, Color.BLACK)
		_draw.draw_arc(mark, 9.0, 0.0, TAU, 24, AIMED, 3.0, true)
		_draw.draw_circle(mark, 3.0, AIMED)
		# The handle above the chosen point: drag it to raise or lower.
		var grip := handle_on_screen()
		_draw.draw_line(dot_on_screen(selected) + Vector2(0, -11), grip, Color.WHITE, 3.0, true)
		_draw.draw_circle(grip, 13.0, Color.BLACK)
		_draw.draw_circle(grip, 11.0, Color.WHITE)
		for way: float in [-1.0, 1.0]:
			_draw.draw_colored_polygon(PackedVector2Array([grip + Vector2(0, way * 8.0),
				grip + Vector2(-5, way * 2.0), grip + Vector2(5, way * 2.0)]), Color.BLACK)
