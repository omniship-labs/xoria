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

var editor: Node
var land := -1
var _undo: Array[Vector4] = []
var _card: PanelContainer
var _values: Array[Label] = []
var _sliders: Array[HSlider] = []
var _grid: GridContainer
var _dragging := false
var _before := Vector4.ZERO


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
		var row := HBoxContainer.new()
		column.add_child(row)
		var low := Label.new()
		low.text = SLIDERS[i][4]
		low.modulate.a = 0.6
		row.add_child(low)
		var slider := HSlider.new()
		slider.min_value = SLIDERS[i][1]
		slider.max_value = SLIDERS[i][2]
		slider.step = SLIDERS[i][3]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.drag_started.connect(_remember)
		slider.value_changed.connect(set_part.bind(3 if i == 0 else 2))
		slider.drag_ended.connect(func(_changed: bool) -> void: editor._save())
		row.add_child(slider)
		_sliders.append(slider)
		var high := Label.new()
		high.text = SLIDERS[i][5]
		high.modulate.a = 0.6
		row.add_child(high)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	editor._button(buttons, "Undo", undo, "undo")
	editor._button(buttons, "Automatic", automatic, "reset")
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


## Looks at a land the way the game will.
func open(l: int) -> void:
	if land != l:
		_undo.clear()
	land = l
	_look()
	editor.rig.camera.make_current()
	_show()
	editor._say()


func change() -> Vector4:
	return editor.rig.routes.for_view(editor.phone, land).view_of(land)


func _look() -> void:
	editor.rig.view_land(land, true)


func _show() -> void:
	_card.visible = land >= 0
	for l in _grid.get_child_count():
		(_grid.get_child(l) as Button).set_pressed_no_signal(l == land)
	if land < 0:
		return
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


func _remember() -> void:
	_undo.append(change())


func undo() -> void:
	if _undo.is_empty() or land < 0:
		return
	_apply_change(_undo.pop_back())
	editor._save()


func automatic() -> void:
	if land < 0:
		return
	_remember()
	_apply_change(XoriaFlightRoutes.PLAIN_VIEW)
	editor._save()


## Where on the ground the game's camera sees `at`.
func ground_under(at: Vector2) -> Vector2:
	var board: Transform3D = editor.world.board.global_transform.affine_inverse()
	var camera: Camera3D = editor.rig.camera
	at = editor.on_rig_screen(at)
	var origin: Vector3 = board * camera.project_ray_origin(at)
	var dir: Vector3 = board.basis * camera.project_ray_normal(at)
	var p := origin + dir * (-origin.y / minf(dir.y, -0.01))
	return Vector2(p.x, p.z)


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
			_before = change()
		elif _dragging:
			_dragging = false
			if change() != _before:
				_undo.append(_before)
				editor._save()
	elif button and button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_remember()
		set_part(change().z * (0.95 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.05), 2)
		editor._save()
	elif motion and _dragging:
		move(motion.position - motion.relative, motion.position)
	elif event is InputEventMagnifyGesture:
		set_part(change().z / event.factor, 2)
		editor._save()
