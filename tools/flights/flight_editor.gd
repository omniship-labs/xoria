extends Node
## The flight editor: draw the drone's route from one land to another on a map
## of the lands, then watch it fly. Run this scene from the Godot editor
## (open flight_editor.tscn, then Run Current Scene). Changes are saved at once
## to game/camera/flight_routes.tres, which the game flies.

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
const G := preload("res://game/world/board_geometry.gd")
const M := preload("res://game/camera/camera_math.gd")

## How near the pointer must be to a dot or the line to take hold of it (px).
const GRAB := 18.0
## Metres of board the map shows from top to bottom, with room for the text.
const MAP_SPAN := 46.0
## The render layer of the path in 3D, which the drone's-eye picture leaves out.
const PATH_LAYER := 1 << 10
## The automatic way is shown as dots this close to it (metres).
const DOT_FIT := 0.7

var world: XoriaWorld
var rig: XoriaCameraRig
var map: Camera3D
## The 3D view: the path in the air, seen from a camera that turns round it.
var orbit: Camera3D
var in_3d := false
var _round := 0.0
var _down := 35.0
var _away := 30.0
var _middle := Vector3.ZERO
var _line: MeshInstance3D
var _balls: Array[MeshInstance3D] = []
var _view_button: Button
## Where the routes are saved; tests point it elsewhere.
var save_path := XoriaFlightRoutes.PATH

var from := -1
var to := -1
var dots := PackedVector2Array()
var drag := -1
## The dot whose height, tilt and speed the sliders change, or -1.
var selected := -1
## Height, tilt and speed for each dot (see XoriaFlightRoutes.tweaks).
var tune := PackedVector3Array()
var flying := false
var _track := PackedVector2Array()
## Earlier states of this flight, each [points, settings].
var _undo: Array[Array] = []
var _before: Array = []
var _dot_box: VBoxContainer
var _dot_title: Label
var _sliders: Array[HSlider] = []
var _values: Array[Label] = []
var _preview: SubViewportContainer
var _eye: Camera3D

## Name, lowest, highest and step of each slider, in the order of a tune.
const SETTINGS := [["Height", 0.5, 15.0, 0.1], ["Tilt", -70.0, 30.0, 1.0], ["Speed", 0.3, 3.0, 0.1]]

var _draw: Control
var _hint: Label
var _bar: HBoxContainer


func _ready() -> void:
	world = WORLD.instantiate()
	add_child(world)
	world.set_night(false)
	rig = RIG.instantiate()
	rig.world = world
	rig.arrived.connect(_on_arrived)
	add_child(rig)
	map = Camera3D.new()
	map.projection = Camera3D.PROJECTION_ORTHOGONAL
	map.size = MAP_SPAN
	map.far = 300.0
	add_child(map)
	map.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 90, 0))
	orbit = Camera3D.new()
	orbit.far = 800.0
	add_child(orbit)
	_line = MeshInstance3D.new()
	_line.mesh = ImmediateMesh.new()
	_line.layers = PATH_LAYER
	world.board.add_child(_line)
	_build_ui()
	_show_map()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	layer.add_child(_draw)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_hint = Label.new()
	_hint.custom_minimum_size.x = 260
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)
	_bar = HBoxContainer.new()
	column.add_child(_bar)
	for item: Array in [["Fly", fly], ["Undo", undo], ["Automatic", automatic], ["Lands", restart]]:
		var button := Button.new()
		button.text = item[0]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(item[1])
		_bar.add_child(button)
	_view_button = Button.new()
	_view_button.focus_mode = Control.FOCUS_NONE
	_view_button.pressed.connect(func() -> void: set_3d(not in_3d))
	_bar.add_child(_view_button)
	_build_dot_box(column)
	_build_preview(layer)


func _build_dot_box(column: VBoxContainer) -> void:
	_dot_box = VBoxContainer.new()
	column.add_child(_dot_box)
	_dot_title = Label.new()
	_dot_box.add_child(_dot_title)
	for i in SETTINGS.size():
		var value := Label.new()
		_dot_box.add_child(value)
		_values.append(value)
		var slider := HSlider.new()
		slider.min_value = SETTINGS[i][1]
		slider.max_value = SETTINGS[i][2]
		slider.step = SETTINGS[i][3]
		slider.custom_minimum_size = Vector2(260, 24)
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.drag_started.connect(_remember)
		slider.value_changed.connect(set_setting.bind(i))
		slider.drag_ended.connect(func(_changed: bool) -> void: _save())
		_dot_box.add_child(slider)
		_sliders.append(slider)
	var reset := Button.new()
	reset.text = "Reset this dot"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(reset_dot)
	_dot_box.add_child(reset)


## What the drone sees at the chosen dot.
func _build_preview(layer: CanvasLayer) -> void:
	_preview = SubViewportContainer.new()
	_preview.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_preview.offset_left = -412
	_preview.offset_top = -237
	_preview.offset_right = -12
	_preview.offset_bottom = -12
	_preview.stretch = true
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_preview)
	var view := SubViewport.new()
	_preview.add_child(view)
	_eye = Camera3D.new()
	_eye.near = 0.1
	_eye.far = 800.0
	_eye.cull_mask &= ~PATH_LAYER
	view.add_child(_eye)


func _show_dot() -> void:
	var shown := selected >= 0 and selected < dots.size() and to >= 0 and not flying
	_dot_box.visible = shown
	_preview.visible = shown
	if not shown:
		return
	var path := rig.flight_path(rig.land_pose(from), rig.land_pose(to))
	var places := path.dot_places
	# Not drawn yet: the dot's place is the nearest on the drone's own way.
	var s := places[selected] if selected < places.size() \
		else float(_nearest(dots[selected])) / maxi(_track.size() - 1, 1)
	var t := path.time_at(s)
	var xf := path.frame(t)
	var board := world.board.global_transform
	_eye.fov = rig.vfov
	_eye.global_transform = Transform3D(board.basis.orthonormalized() * xf.basis, board * xf.origin)
	_dot_title.text = "Dot %d of %d" % [selected + 1, dots.size()]
	var now := [xf.origin.y - world.terrain.height_at(xf.origin.x, xf.origin.z),
		-rad_to_deg(asin(clampf(xf.basis.z.y, -1.0, 1.0))), 1.0]
	var units := ["%.1f m above the ground", "%d degrees", "%.1f x"]
	for i in SETTINGS.size():
		var own: bool = tune[selected][i] <= XoriaFlightRoutes.AUTO if i < 2 \
			else is_equal_approx(tune[selected][i], 1.0)
		var value: float = now[i] if own else tune[selected][i]
		_sliders[i].set_value_no_signal(value)
		_values[i].text = "%s: %s%s" % [SETTINGS[i][0], units[i] % value, " (automatic)" if own else ""]


## Sets height (0), tilt (1) or speed (2) at the chosen dot.
func set_setting(value: float, which: int) -> void:
	if selected < 0:
		return
	var t := tune[selected]
	t[which] = value
	tune[selected] = t
	_apply_tune()


func reset_dot() -> void:
	if selected < 0:
		return
	_remember()
	tune[selected] = Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0)
	_apply_tune()
	_save()


func _apply_tune() -> void:
	rig.routes.set_route(from, to, dots, tune)
	_rebuild()
	_say()


func _state() -> Array:
	var k := XoriaFlightRoutes.key(from, to)
	return [rig.routes.routes.get(k, PackedVector2Array()).duplicate(),
		rig.routes.tweaks.get(k, PackedVector3Array()).duplicate()]


func _remember() -> void:
	_undo.append(_state())


## Switches between the map and the 3D view.
func set_3d(on: bool) -> void:
	in_3d = on and to >= 0
	if in_3d:
		var a := G.land_center(from)
		var b := G.land_center(to)
		_middle = (a + b) * 0.5 + Vector3.UP * 2.0
		_away = a.distance_to(b) * 0.7 + 18.0
		_round = 0.0
		_down = 35.0
		_aim_orbit()
	_show_map()


func _aim_orbit() -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(_round)) * Basis(Vector3.RIGHT, deg_to_rad(-_down))
	var board := world.board.global_transform
	orbit.global_transform = Transform3D(board.basis.orthonormalized() * turn,
		board * (_middle + turn.z * _away))


## Turns the 3D view round the path (degrees) and moves it nearer or further.
func turn_view(round_by: float, down_by: float, nearer: float = 1.0) -> void:
	_round = wrapf(_round + round_by, -180.0, 180.0)
	_down = clampf(_down + down_by, 5.0, 85.0)
	_away = clampf(_away * nearer, 6.0, 90.0)
	_aim_orbit()
	_draw.queue_redraw()


## Draws the path in the air for the 3D view: a ribbon, a post down to the
## ground every so often to show the height, and a ball at each dot.
func _show_line() -> void:
	var mesh := _line.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var shown := in_3d and not flying and to >= 0
	_line.visible = shown
	for ball in _balls:
		ball.visible = false
	if not shown:
		return
	var path := rig.flight_path(rig.land_pose(from), rig.land_pose(to))
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _paint_of(Color(1, 0.85, 0.2)))
	for i in range(1, path.points.size()):
		_bar_between(mesh, path.points[i - 1], path.points[i], 0.2)
	for i in range(0, path.points.size(), 12):
		var p := path.points[i]
		_bar_between(mesh, p, Vector3(p.x, world.terrain.height_at(p.x, p.z), p.z), 0.05)
	mesh.surface_end()
	for i in dots.size():
		while _balls.size() <= i:
			var ball := MeshInstance3D.new()
			ball.layers = PATH_LAYER
			ball.mesh = SphereMesh.new()
			(ball.mesh as SphereMesh).radius = 0.6
			(ball.mesh as SphereMesh).height = 1.2
			world.board.add_child(ball)
			_balls.append(ball)
		_balls[i].material_override = _paint_of(Color(1, 0.4, 0.1) if i == selected else Color.WHITE)
		_balls[i].position = _dot_in_air(path, i)
		_balls[i].visible = true


func _dot_in_air(path: XoriaFlightPath, i: int) -> Vector3:
	var s := path.dot_places[i] if i < path.dot_places.size() \
		else float(_nearest(dots[i])) / maxi(_track.size() - 1, 1)
	return path.frame(path.time_at(s)).origin


## A plain bright colour that shows through nothing and needs no light.
static func _paint_of(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = colour
	# Seen through trees and hills, so the whole path reads.
	material.no_depth_test = true
	material.disable_fog = true
	material.render_priority = 10
	return material


## A thin square bar from a to b.
static func _bar_between(mesh: ImmediateMesh, a: Vector3, b: Vector3, thick: float) -> void:
	var along := (b - a).normalized()
	if along.is_zero_approx():
		return
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized() * thick
	var up := side.cross(along).normalized() * thick
	var ring := [side, up, -side, -up]
	for k in 4:
		var one: Vector3 = ring[k]
		var two: Vector3 = ring[(k + 1) % 4]
		for v: Vector3 in [a + one, b + one, b + two, a + one, b + two, a + two]:
			mesh.surface_add_vertex(v)


func _say() -> void:
	_show_line()
	_show_dot()
	_bar.visible = to >= 0 and not flying
	_view_button.text = "Map" if in_3d else "3D view"
	if flying:
		_hint.text = "Flying. Click to come back to the map."
	elif from < 0:
		_hint.text = "Click the land the drone leaves from."
	elif to < 0:
		_hint.text = "Now click the land it flies to."
	elif in_3d:
		_hint.text = "Drag to turn, scroll or pinch to come nearer.\nClick a dot for height, tilt and speed. Move dots on the map."
	else:
		var mine := rig.routes.routes.has(XoriaFlightRoutes.key(from, to))
		var back := rig.routes.routes.has(XoriaFlightRoutes.key(to, from))
		var whose := "your route (saved)" if mine else \
			("your route back, reversed" if back else "the drone's own way")
		_hint.text = "This is %s.\nDrag the line or a dot to move it. Click a dot for height, tilt and speed.\nRight-click a dot to remove it.\n" \
			% whose + "The line starts and ends where each land is viewed from."
	_draw.queue_redraw()


func restart() -> void:
	from = -1
	to = -1
	selected = -1
	in_3d = false
	map.make_current()
	dots.clear()
	_track.clear()
	_undo.clear()
	_say()


## Shows the route from one land to another, ready to change.
func pick(a: int, b: int) -> void:
	from = a
	to = b
	selected = -1
	_undo.clear()
	_load()


func _load() -> void:
	dots = rig.routes.route(from, to)
	tune = rig.routes.tweak(from, to)
	_rebuild()
	if dots.is_empty():
		dots = _simplify(_track, DOT_FIT)
		for i in dots.size():
			tune.append(Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0))
	selected = mini(selected, dots.size() - 1)
	_say()


func _rebuild() -> void:
	_track = rig.flight_path(rig.land_pose(from), rig.land_pose(to))._track_points.duplicate()
	_draw.queue_redraw()


## Keeps the dots as this flight's route and saves.
func _keep() -> void:
	rig.routes.set_route(from, to, dots, tune)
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
	rig.routes.set_route(from, to, was[0], was[1])
	_save()
	_load()


## Forgets the drawn route: the drone finds its own way again.
func automatic() -> void:
	_remember()
	selected = -1
	rig.routes.set_route(from, to, PackedVector2Array())
	rig.routes.set_route(to, from, PackedVector2Array())
	_save()
	_load()


func fly() -> void:
	if to < 0:
		return
	flying = true
	rig.view_land(from, true)
	rig.camera.make_current()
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
	if in_3d:
		orbit.make_current()
	else:
		map.make_current()
	_say()


func to_screen(p: Vector2) -> Vector2:
	return map.unproject_position(Vector3(p.x, 0.0, p.y))


func to_ground(at: Vector2) -> Vector2:
	var p := map.project_ray_origin(at)
	return Vector2(p.x, p.z).clamp(Vector2.ONE * -23.0, Vector2.ONE * 23.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and flying:
		rig.skip_flight()
		_show_map()
	elif in_3d and not flying:
		_look_input(event)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(event.position)
		else:
			release()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT \
			and event.pressed:
		remove_at(event.position)
	elif event is InputEventMouseMotion and drag >= 0:
		drag_to(event.position)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_Z \
			and event.is_command_or_control_pressed():
		undo()


## In the 3D view: a drag turns, the wheel or a pinch comes nearer, and a
## click on a ball chooses that dot.
func _look_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if button and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		var path := rig.flight_path(rig.land_pose(from), rig.land_pose(to))
		var board := world.board.global_transform
		for i in dots.size():
			var at := board * _dot_in_air(path, i)
			if not orbit.is_position_behind(at) \
					and orbit.unproject_position(at).distance_to(button.position) < GRAB * 1.5:
				selected = i
				_say()
				return
	elif button and button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
		turn_view(0.0, 0.0, 0.9)
	elif button and button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		turn_view(0.0, 0.0, 1.1)
	elif motion and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn_view(-motion.relative.x * 0.35, motion.relative.y * 0.3)
	elif event is InputEventMagnifyGesture:
		turn_view(0.0, 0.0, 1.0 / event.factor)
	elif event is InputEventPanGesture:
		turn_view(event.delta.x * 3.0, event.delta.y * 3.0)


func press(at: Vector2) -> void:
	if to < 0:
		var land := G.land_at_point(Vector3(to_ground(at).x, 0.0, to_ground(at).y))
		if land < 0 or land == from:
			return
		if from < 0:
			from = land
			_say()
		else:
			pick(from, land)
		return
	_before = _state()
	drag = _dot_at(at)
	if drag < 0:
		var spot := _segment_at(at)
		if spot >= 0:
			dots.insert(spot, to_ground(at))
			tune.insert(spot, Vector3(XoriaFlightRoutes.AUTO, XoriaFlightRoutes.AUTO, 1.0))
			drag = spot
			selected = spot
			_keep()
	else:
		selected = drag
		_say()


func drag_to(at: Vector2) -> void:
	if drag < 0:
		return
	dots[drag] = to_ground(at)
	rig.routes.set_route(from, to, dots, tune)
	_rebuild()


func release() -> void:
	if drag < 0:
		return
	drag = -1
	if rig.routes.routes.has(XoriaFlightRoutes.key(from, to)):
		if _state() != _before:
			_undo.append(_before)
		_save()
	_say()


func remove_at(at: Vector2) -> void:
	var i := _dot_at(at)
	if to < 0 or i < 0 or dots.size() <= 1:
		return
	_remember()
	dots.remove_at(i)
	tune.remove_at(i)
	selected = -1
	_keep()


func _dot_at(at: Vector2) -> int:
	var best := -1
	var near := GRAB
	for i in dots.size():
		var d := to_screen(dots[i]).distance_to(at)
		if d < near:
			near = d
			best = i
	return best


## Where in the list of dots a new one goes for a press on the line, or -1.
func _segment_at(at: Vector2) -> int:
	var hit := -1
	var near := GRAB
	for i in range(1, _track.size()):
		var on := Geometry2D.get_closest_point_to_segment(at, to_screen(_track[i - 1]), to_screen(_track[i]))
		if on.distance_to(at) < near:
			near = on.distance_to(at)
			hit = i
	if hit < 0:
		return -1
	# Before the first dot that lies further along the line.
	for k in dots.size():
		if _nearest(dots[k]) >= hit:
			return k
	return dots.size()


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
	if flying or in_3d:
		return
	var font := _draw.get_theme_default_font()
	for land in 9:
		var c := G.land_center(land)
		var half := G.LAND_SIZE * 0.5
		var a := to_screen(Vector2(c.x - half, c.z - half))
		var b := to_screen(Vector2(c.x + half, c.z + half))
		var chosen := land == from or land == to
		_draw.draw_rect(Rect2(a, b - a), Color(1, 1, 1, 0.9 if chosen else 0.25), false,
			4.0 if chosen else 1.0)
		if chosen:
			_draw.draw_string_outline(font, a + Vector2(8, 24), "From" if land == from else "To",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color.BLACK)
			_draw.draw_string(font, a + Vector2(8, 24), "From" if land == from else "To",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	if _track.size() < 2:
		return
	var points := PackedVector2Array()
	for p in _track:
		points.append(to_screen(p))
	_draw.draw_polyline(points, Color(0, 0, 0, 0.7), 9.0, true)
	_draw.draw_polyline(points, Color(1, 0.85, 0.2), 5.0, true)
	# Arrowheads show which way it flies.
	for i in range(points.size() / 6, points.size() - 4, points.size() / 4):
		var ahead := (points[i + 3] - points[i]).normalized()
		var side := ahead.orthogonal()
		_draw.draw_colored_polygon(PackedVector2Array([points[i] + ahead * 14.0,
			points[i] + side * 10.0, points[i] - side * 10.0]), Color(1, 0.85, 0.2))
	# It starts and ends where each land is looked at from, south of it.
	for end: Array in [[points[0], from], [points[points.size() - 1], to]]:
		var c := G.land_center(end[1])
		_draw.draw_dashed_line(end[0], to_screen(Vector2(c.x, c.z)), Color(1, 1, 1, 0.8), 2.0, 8.0)
		_draw.draw_circle(end[0], 9.0, Color.BLACK)
		_draw.draw_circle(end[0], 6.0, Color(1, 0.85, 0.2))
	for p in dots:
		_draw.draw_circle(to_screen(p), 11.0, Color.BLACK)
		_draw.draw_circle(to_screen(p), 8.0, Color.WHITE)
	if selected >= 0 and selected < dots.size():
		_draw.draw_circle(to_screen(dots[selected]), 8.0, Color(1, 0.4, 0.1))
