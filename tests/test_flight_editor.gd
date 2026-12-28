extends GutTest
## Drawn flight routes: the flight editor saves them and the drone flies them.

const EDITOR := preload("res://tools/flights/flight_editor.tscn")
const SAVE := "user://test_flight_routes.tres"
const G := preload("res://game/world/board_geometry.gd")

var editor: Node


func before_each() -> void:
	editor = EDITOR.instantiate()
	editor.save_path = SAVE
	add_child_autofree(editor)
	editor.rig.routes = XoriaFlightRoutes.new()
	editor.restart()


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func land_spot(land: int) -> Vector2:
	var c := G.land_center(land)
	return editor.to_screen(Vector2(c.x, c.z))


func track_of(a: int, b: int) -> PackedVector2Array:
	var rig: XoriaCameraRig = editor.rig
	return rig.flight_path(rig.land_pose(a), rig.land_pose(b))._track_points


func nearest(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for q in line:
		best = minf(best, q.distance_to(p))
	return best


func test_picking_two_lands_shows_the_way() -> void:
	editor.press(land_spot(3))
	editor.press(land_spot(5))
	assert_eq([editor.from, editor.to], [3, 5])
	assert_gt(editor.dots.size(), 0, "dots to take hold of")
	assert_true(editor.rig.routes.routes.is_empty(), "nothing saved until changed")


func test_a_dragged_route_is_saved_and_flown() -> void:
	editor.pick(3, 5)
	var spot := Vector2(0.0, -8.0)
	var i := 0
	editor.press(editor.to_screen(editor.dots[i]))
	editor.drag_to(editor.to_screen(spot))
	editor.release()
	assert_lt(nearest(track_of(3, 5), spot), 0.3, "the drone passes the dragged dot")
	assert_lt(nearest(track_of(5, 3), spot), 0.3, "and on the way back")
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_almost_eq(saved.route(3, 5)[i], spot, Vector2.ONE * 0.2)


func test_a_longer_route_takes_longer() -> void:
	var rig: XoriaCameraRig = editor.rig
	var before := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	rig.routes.set_route(3, 5, PackedVector2Array([Vector2(0.0, -14.0)]))
	assert_gt(rig.flight_length(rig.land_pose(3), rig.land_pose(5)), before + 1.0)


## Picks 3 to 5 with one dot drawn in the middle, chosen.
func one_dot() -> void:
	editor.rig.routes.set_route(3, 5, PackedVector2Array([Vector2(0.0, 6.0)]))
	editor.pick(3, 5)
	editor.press(editor.to_screen(editor.dots[0]))
	editor.release()


func flight() -> XoriaFlightPath:
	var rig: XoriaCameraRig = editor.rig
	return rig.flight_path(rig.land_pose(3), rig.land_pose(5))


func at_dot() -> Transform3D:
	var path := flight()
	return path.frame(path.time_at(path.dot_places[0]))


func test_a_dot_sets_height_and_tilt() -> void:
	one_dot()
	editor.set_setting(9.0, 0)
	editor.set_setting(-40.0, 1)
	var xf := at_dot()
	var ground: float = editor.world.terrain.height_at(xf.origin.x, xf.origin.z)
	assert_almost_eq(xf.origin.y - ground, 9.0, 0.3)
	assert_almost_eq(-rad_to_deg(asin(xf.basis.z.y)), -40.0, 1.5)
	var back: PackedVector3Array = editor.rig.routes.tweak(5, 3)
	assert_eq(back[0].x, 9.0, "the way back keeps it")


func test_a_slow_dot_makes_a_longer_flight_and_a_slower_drone_there() -> void:
	one_dot()
	var rig: XoriaCameraRig = editor.rig
	var seconds := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	var path := flight()
	var t := path.time_at(path.dot_places[0])
	var pace := (path.along_at(t + 0.01) - path.along_at(t - 0.01)) * path.length / seconds
	editor.set_setting(0.4, 2)
	var slow_seconds := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	assert_gt(slow_seconds, seconds + 0.5)
	path = flight()
	t = path.time_at(path.dot_places[0])
	var slow := (path.along_at(t + 0.01) - path.along_at(t - 0.01)) * path.length / slow_seconds
	assert_lt(slow, pace * 0.65)
	assert_almost_eq(path.along_at(1.0), 1.0, 0.001)


func test_reset_and_undo_give_the_dot_back_to_the_drone() -> void:
	one_dot()
	var own := at_dot()
	editor.set_setting(9.0, 0)
	editor.reset_dot()
	assert_eq(at_dot(), own)
	editor.undo()
	assert_gt(at_dot().origin.y, own.origin.y + 1.0)


func test_the_3d_view_shows_the_path_and_picks_a_dot() -> void:
	editor.pick(3, 5)
	editor.set_3d(true)
	assert_true(editor.orbit.current)
	var path := flight_between(3, 5)
	var mid: int = editor.dots.size() / 2
	var at: Vector3 = editor.world.board.global_transform * editor._dot_in_air(path, mid)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = editor.orbit.unproject_position(at)
	editor._unhandled_input(click)
	assert_eq(editor.selected, mid)
	editor.turn_view(90.0, 0.0)
	assert_almost_eq(editor.orbit.global_position.x, editor._middle.x + editor._away * cos(deg_to_rad(35.0)), 0.1)
	editor.set_3d(false)
	assert_true(editor.map.current)


func flight_between(a: int, b: int) -> XoriaFlightPath:
	var rig: XoriaCameraRig = editor.rig
	return rig.flight_path(rig.land_pose(a), rig.land_pose(b))


func test_undo_and_automatic_bring_back_the_drones_own_way() -> void:
	editor.pick(3, 5)
	var own := track_of(3, 5)
	editor.press(editor.to_screen(editor.dots[0]))
	editor.drag_to(editor.to_screen(Vector2(0.0, -8.0)))
	editor.release()
	editor.undo()
	assert_eq(track_of(3, 5), own)
	editor.press(editor.to_screen(editor.dots[0]))
	editor.drag_to(editor.to_screen(Vector2(0.0, -8.0)))
	editor.release()
	editor.automatic()
	assert_eq(track_of(3, 5), own)
