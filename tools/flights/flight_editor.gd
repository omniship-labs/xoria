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
## The automatic way is shown as dots this close to it (metres).
const DOT_FIT := 0.7

var world: XoriaWorld
var rig: XoriaCameraRig
var map: Camera3D
## Where the routes are saved; tests point it elsewhere.
var save_path := XoriaFlightRoutes.PATH

var from := -1
var to := -1
var dots := PackedVector2Array()
var drag := -1
var flying := false
var _track := PackedVector2Array()
var _undo: Array[PackedVector2Array] = []
var _before := PackedVector2Array()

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
	for item: Array in [["Fly", fly], ["Undo", undo], ["Automatic", automatic], ["Other lands", restart]]:
		var button := Button.new()
		button.text = item[0]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(item[1])
		_bar.add_child(button)


func _say() -> void:
	_bar.visible = to >= 0 and not flying
	if flying:
		_hint.text = "Flying. Click to come back to the map."
	elif from < 0:
		_hint.text = "Click the land the drone leaves from."
	elif to < 0:
		_hint.text = "Now click the land it flies to."
	else:
		var mine := rig.routes.routes.has(XoriaFlightRoutes.key(from, to))
		var back := rig.routes.routes.has(XoriaFlightRoutes.key(to, from))
		var whose := "your route (saved)" if mine else \
			("your route back, reversed" if back else "the drone's own way")
		_hint.text = "This is %s.\nDrag the line or a dot to change it. Right-click a dot to remove it.\n" \
			% whose + "The line starts and ends where each land is viewed from."
	_draw.queue_redraw()


func restart() -> void:
	from = -1
	to = -1
	dots.clear()
	_track.clear()
	_undo.clear()
	_say()


## Shows the route from one land to another, ready to change.
func pick(a: int, b: int) -> void:
	from = a
	to = b
	_undo.clear()
	_load()


func _load() -> void:
	dots = rig.routes.route(from, to)
	_rebuild()
	if dots.is_empty():
		dots = _simplify(_track, DOT_FIT)
	_say()


func _rebuild() -> void:
	_track = rig.flight_path(rig.land_pose(from), rig.land_pose(to))._track_points.duplicate()
	_draw.queue_redraw()


## Keeps the dots as this flight's route and saves.
func _keep() -> void:
	rig.routes.set_route(from, to, dots)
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
	rig.routes.set_route(from, to, _undo.pop_back())
	_save()
	_load()


## Forgets the drawn route: the drone finds its own way again.
func automatic() -> void:
	_undo.append(rig.routes.routes.get(XoriaFlightRoutes.key(from, to), PackedVector2Array()))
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
	_before = rig.routes.routes.get(XoriaFlightRoutes.key(from, to), PackedVector2Array())
	drag = _dot_at(at)
	if drag < 0:
		var spot := _segment_at(at)
		if spot >= 0:
			dots.insert(spot, to_ground(at))
			drag = spot
			_keep()


func drag_to(at: Vector2) -> void:
	if drag < 0:
		return
	dots[drag] = to_ground(at)
	rig.routes.set_route(from, to, dots)
	_rebuild()


func release() -> void:
	if drag < 0:
		return
	drag = -1
	if rig.routes.routes.has(XoriaFlightRoutes.key(from, to)):
		if rig.routes.route(from, to) != _before:
			_undo.append(_before)
		_save()
	_say()


func remove_at(at: Vector2) -> void:
	var i := _dot_at(at)
	if to < 0 or i < 0 or dots.size() <= 1:
		return
	_undo.append(rig.routes.routes.get(XoriaFlightRoutes.key(from, to), PackedVector2Array()))
	dots.remove_at(i)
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
	if flying:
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
