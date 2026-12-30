class_name XoriaPlayViews
extends Control
## The flight editor's playing-view mode: the game's own camera on a land,
## moved by hand. Drag to move it, scroll or pinch to come closer, sliders for
## tilt and distance. Saved with the routes.

## Name, lowest, highest, step and the words at either end of each slider.
const SLIDERS := [["Tilt", -25.0, 25.0, 1.0, "Flatter", "Steeper"],
	["Distance", 0.5, 1.8, 0.01, "Near", "Far"]]
## The furthest the view can be moved from the automatic one (metres).
const REACH := 8.0
## The same for the mist round the land, and for a bank of mist's own.
const AROUND := ["Mist around", 0.0, 1.0, 0.05, "None", "Thick"]
const RADIUS := ["Clear radius", -1.0, 8.0, 0.25, "Small", "Big"]
const MIST := [["Spot size", 0.5, 7.0, 0.05, "Small", "Big"],
	["Spot thickness", 0.15, 1.0, 0.05, "Thin", "Thick"]]
const NEW_MIST := Vector2(2.5, 0.7)

var editor: Node
var land := -1
## Earlier states of this land's view, each [change, mist].
var _undo: Array[Array] = []
## The chosen bank of mist, or -1, and whether it is being dragged.
var spot := -1
var _moving_spot := false
var _mist_box: VBoxContainer
var _mist_values: Array[Label] = []
var _mist_sliders: Array[HSlider] = []
var _around_label: Label
var _around: HSlider
var _radius_label: Label
var _radius: HSlider
var _card: PanelContainer
var _values: Array[Label] = []
var _sliders: Array[HSlider] = []
var _grid: GridContainer
var _dragging := false
var _before: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_card = editor._card(self, Control.PRESET_BOTTOM_LEFT, Control.GROW_DIRECTION_END,
		Control.GROW_DIRECTION_BEGIN)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 280
	_card.add_child(column)
	for i in SLIDERS.size():
		var value := Label.new()
		column.add_child(value)
		_values.append(value)
		_sliders.append(_slider(column, SLIDERS[i], set_part.bind(3 if i == 0 else 2), true))
	column.add_child(HSeparator.new())
	_around_label = Label.new()
	column.add_child(_around_label)
	_around = _slider(column, AROUND, set_surround)
	_radius_label = Label.new()
	column.add_child(_radius_label)
	_radius = _slider(column, RADIUS, set_radius)
	_wide(editor._button(column, "Add a mist spot", add_mist, "mist"))
	_mist_box = VBoxContainer.new()
	column.add_child(_mist_box)
	for i in MIST.size():
		var value := Label.new()
		_mist_box.add_child(value)
		_mist_values.append(value)
		_mist_sliders.append(_slider(_mist_box, MIST[i], set_mist_part.bind(2 + i), true))
	_wide(editor._button(_mist_box, "Remove this spot", remove_mist, "trash"))
	column.add_child(HSeparator.new())
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for b: Button in [editor._button(buttons, "Undo", undo, "undo"),
			editor._button(buttons, "Automatic", automatic, "reset")]:
		_wide(b)
	# One button a land, laid out as the board is.
	var card: PanelContainer = editor._card(self, Control.PRESET_BOTTOM_RIGHT,
		Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_grid = GridContainer.new()
	_grid.columns = 3
	card.add_child(_grid)
	for l in 9:
		var button: Button = editor._button(_grid, editor._name(l), open.bind(l))
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 13)
	visibility_changed.connect(_show)
	draw.connect(_paint)


## A slider between two words. The words take the same room on every row, so
## all the sliders line up.
func _slider(parent: Control, what: Array, action: Callable, undoable := false) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var slider := HSlider.new()
	for end in 2:
		var word := Label.new()
		word.text = what[4 + end]
		word.custom_minimum_size.x = 64
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if end == 0 \
			else HORIZONTAL_ALIGNMENT_RIGHT
		word.modulate.a = 0.6
		row.add_child(word)
	slider.min_value = what[1]
	slider.max_value = what[2]
	slider.step = what[3]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	if undoable:
		slider.drag_started.connect(_remember)
	slider.value_changed.connect(action)
	slider.drag_ended.connect(func(_changed: bool) -> void: editor._save())
	row.add_child(slider)
	row.move_child(slider, 1)
	return slider


## Buttons as wide as their place, picture and words together at the left.
static func _wide(button: Button) -> void:
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT


## Looks at a land the way the game will.
func open(l: int) -> void:
	if land != l:
		_undo.clear()
		spot = -1
	land = l
	_look()
	editor.rig.camera.make_current()
	_show()
	editor._say()


func change() -> Vector4:
	return editor.rig.routes.for_view(editor.phone, land).view_of(land)


func _look() -> void:
	editor.rig.view_land(land, true)
	editor.world.show_mist(spots(), true)
	_show_around()


func spots() -> PackedVector4Array:
	return editor.rig.routes.mist_of(land)


func _show() -> void:
	_card.visible = land >= 0
	queue_redraw()
	for l in _grid.get_child_count():
		(_grid.get_child(l) as Button).set_pressed_no_signal(l == land)
	if land < 0:
		return
	var thick: float = editor.rig.routes.surround
	_around.set_value_no_signal(thick)
	_around_label.text = "Mist around every land: %s" % ("none" if thick <= 0.0
		else "%d%%" % roundi(thick * 100.0))
	var clear: float = editor.rig.routes.surround_radius
	_radius.set_value_no_signal(clear)
	_radius_label.text = "Mist starts %.1f m past the land" % clear
	var mist := spots()
	_mist_box.visible = spot >= 0 and spot < mist.size()
	_card.reset_size()
	if _mist_box.visible:
		for i in MIST.size():
			var value := mist[spot][2 + i]
			_mist_sliders[i].set_value_no_signal(value)
			_mist_values[i].text = "%s: %s" % [MIST[i][0],
				"%.1f m" % value if i == 0 else "%d%%" % roundi(value * 100.0)]
	var now := change()
	_sliders[0].set_value_no_signal(now.w)
	_sliders[1].set_value_no_signal(now.z)
	_values[0].text = "Tilt: %s" % ("automatic" if is_zero_approx(now.w) else
		"%d° %s" % [roundi(absf(now.w)), "steeper" if now.w > 0.0 else "flatter"])
	_values[1].text = "Distance: %s" % ("automatic" if is_equal_approx(now.z, 1.0)
		else "%d%%" % roundi(now.z * 100.0))


## Sets one part of the change: east (0), south (1), distance (2) or tilt (3).
func set_part(value: float, which: int) -> void:
	if land < 0:
		return
	var now := change()
	now[which] = value
	_apply_change(now)


func _apply_change(now: Vector4) -> void:
	now.x = clampf(now.x, -REACH, REACH)
	now.y = clampf(now.y, -REACH, REACH)
	now.z = clampf(now.z, SLIDERS[1][1], SLIDERS[1][2])
	editor.book().set_view(land, now)
	_look()
	_show()


func _state() -> Array:
	return [change(), spots()]


func _remember() -> void:
	_undo.append(_state())


func undo() -> void:
	if _undo.is_empty() or land < 0:
		return
	var was: Array = _undo.pop_back()
	_write_mist(was[1])
	_apply_change(was[0])
	editor._save()


func _write_mist(mist: PackedVector4Array) -> void:
	editor.rig.routes.set_mist(land, mist)
	editor.world.show_mist(mist, true)
	_show()


## How thick the mist round the land in play is, the same for every land.
func set_surround(value: float) -> void:
	if land < 0:
		return
	editor.rig.routes.surround = value
	_show_around()
	_show()


## How far from the land the mist round it starts, the same for every land.
func set_radius(value: float) -> void:
	if land < 0:
		return
	editor.rig.routes.surround_radius = value
	_show_around()
	_show()


func _show_around() -> void:
	var routes: XoriaFlightRoutes = editor.rig.routes
	editor.world.show_mist_around(land, routes.surround, routes.surround_radius, true)


## A new bank of mist in the middle of what the camera sees.
func add_mist() -> void:
	if land < 0:
		return
	_remember()
	var mist := spots()
	var at := ground_under(on_window(editor.rig.camera.get_viewport().get_visible_rect().size * 0.5))
	mist.append(Vector4(at.x, at.y, NEW_MIST.x, NEW_MIST.y))
	spot = mist.size() - 1
	_write_mist(mist)
	editor._save()


func remove_mist() -> void:
	var mist := spots()
	if spot < 0 or spot >= mist.size():
		return
	_remember()
	mist.remove_at(spot)
	spot = -1
	_write_mist(mist)
	editor._save()


## Sets the chosen bank's size (2) or thickness (3).
func set_mist_part(value: float, which: int) -> void:
	var mist := spots()
	if spot < 0 or spot >= mist.size():
		return
	var now := mist[spot]
	now[which] = value
	mist[spot] = now
	_write_mist(mist)


## A place on the rig's screen, in the window (the other way from on_rig_screen).
func on_window(at: Vector2) -> Vector2:
	var there: Vector2 = editor.on_rig_screen(Vector2.ZERO)
	var one: Vector2 = editor.on_rig_screen(Vector2.ONE)
	return (at - there) / (one - there)


## Where bank i's middle shows in the window: the ring taken hold of.
func spot_on_screen(i: int) -> Vector2:
	var s := spots()[i]
	var ground: float = editor.world.terrain.height_at(s.x, s.y)
	var at: Vector3 = editor.world.board.global_transform * Vector3(s.x, ground, s.y)
	return on_window(editor.rig.camera.unproject_position(at))


func _spot_at(at: Vector2) -> int:
	for i in spots().size():
		if spot_on_screen(i).distance_to(at) < editor.GRAB:
			return i
	return -1


func _paint() -> void:
	if land < 0:
		return
	for i in spots().size():
		var at := spot_on_screen(i)
		draw_circle(at, 12.0, Color(0, 0, 0, 0.7))
		draw_arc(at, 9.0, 0.0, TAU, 24, editor.ACCENT if i == spot else Color.WHITE, 3.0, true)


func automatic() -> void:
	if land < 0:
		return
	_remember()
	_apply_change(XoriaFlightRoutes.PLAIN_VIEW)
	editor._save()


## Where on the ground the game's camera sees `at`.
func ground_under(at: Vector2, height: float = 0.0) -> Vector2:
	var board: Transform3D = editor.world.board.global_transform.affine_inverse()
	var camera: Camera3D = editor.rig.camera
	at = editor.on_rig_screen(at)
	var origin: Vector3 = board * camera.project_ray_origin(at)
	var dir: Vector3 = board.basis * camera.project_ray_normal(at)
	var p := origin + dir * ((height - origin.y) / minf(dir.y, -0.01))
	return Vector2(p.x, p.z)


## Puts the chosen bank of mist where the pointer is, over the ground.
func drag_mist(at: Vector2) -> void:
	var mist := spots()
	if spot < 0 or spot >= mist.size():
		return
	var p := ground_under(at, editor.world.terrain.height_at(mist[spot].x, mist[spot].y))
	mist[spot] = Vector4(p.x, p.y, mist[spot].z, mist[spot].w)
	_write_mist(mist)


## Drags the ground along with the pointer.
func move(from: Vector2, to: Vector2) -> void:
	if land < 0:
		return
	var by := ground_under(from) - ground_under(to)
	var now := change()
	now.x += by.x
	now.y += by.y
	_apply_change(now)


func _gui_input(event: InputEvent) -> void:
	if land < 0:
		# Still on the map: a click picks the land.
		var click := event as InputEventMouseButton
		if click and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
			var under: Vector2 = editor.to_ground(click.position)
			var at: int = editor.G.land_at_point(Vector3(under.x, 0.0, under.y))
			if at >= 0:
				open(at)
		return
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if button and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_dragging = true
			_before = _state()
			var hit := _spot_at(button.position)
			_moving_spot = hit >= 0
			if _moving_spot:
				spot = hit
				_show()
		elif _dragging:
			_dragging = false
			_moving_spot = false
			if _state() != _before:
				_undo.append(_before)
				editor._save()
	elif button and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_remember()
		set_part(change().z * (0.95 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.05), 2)
		editor._save()
	elif motion and _dragging and _moving_spot:
		drag_mist(motion.position)
	elif motion and _dragging:
		move(motion.position - motion.relative, motion.position)
	elif event is InputEventMagnifyGesture:
		set_part(change().z / event.factor, 2)
		editor._save()
