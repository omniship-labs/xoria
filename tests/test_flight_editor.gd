extends GutTest
## Drawn flight routes: the flight editor saves them and the drone flies them.

const EDITOR := preload("res://tools/flights/flight_editor.tscn")
const SAVE := "user://test_flight_routes.tres"
const G := preload("res://game/world/board_geometry.gd")
const M := preload("res://game/camera/camera_math.gd")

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


func click(at: Vector2) -> void:
	editor.press(at)
	editor.release()


## Drags from one place on screen to another.
func pull(from: Vector2, to: Vector2) -> void:
	editor.press(from)
	editor.drag_to(to, to - from)
	editor.release()


## Drags the first point over the ground to `spot`, at the height it flies.
func pull_dot(spot: Vector2) -> void:
	pull(editor.dot_on_screen(0), editor.to_screen(spot, editor._in_air(0).y))


func flight_between(a: int, b: int) -> XoriaFlightPath:
	var rig: XoriaCameraRig = editor.rig
	return rig.flight_path(rig.land_pose(a), rig.land_pose(b))


func track_of(a: int, b: int) -> PackedVector2Array:
	return flight_between(a, b)._track_points


func nearest(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for q in line:
		best = minf(best, q.distance_to(p))
	return best


## Picks 3 to 5 with one point drawn in the middle, chosen.
func one_dot() -> void:
	editor.rig.routes.set_route(3, 5, PackedVector2Array([Vector2(0.0, 6.0)]))
	editor.pick(3, 5)
	click(editor.dot_on_screen(0))


func at_dot() -> Transform3D:
	var path := flight_between(3, 5)
	return path.frame(path.time_at(path.dot_places[0]))


func test_picking_two_lands_shows_the_way() -> void:
	click(land_spot(3))
	click(land_spot(5))
	assert_eq([editor.from, editor.to], [3, 5])
	assert_gt(editor.dots.size(), 0, "points to take hold of")
	assert_true(editor.rig.routes.routes.is_empty(), "nothing saved until changed")


func test_a_dragged_route_is_saved_and_flown() -> void:
	editor.pick(3, 5)
	var spot := Vector2(0.0, -8.0)
	pull_dot(spot)
	assert_lt(nearest(track_of(3, 5), spot), 0.3, "the drone passes the dragged point")
	assert_lt(nearest(track_of(5, 3), spot), 0.3, "and on the way back")
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_almost_eq(saved.route(3, 5)[0], spot, Vector2.ONE * 0.2)


func test_a_longer_route_takes_longer() -> void:
	var rig: XoriaCameraRig = editor.rig
	var before := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	rig.routes.set_route(3, 5, PackedVector2Array([Vector2(0.0, -14.0)]))
	assert_gt(rig.flight_length(rig.land_pose(3), rig.land_pose(5)), before + 1.0)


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
	var path := flight_between(3, 5)
	var t := path.time_at(path.dot_places[0])
	var pace := (path.along_at(t + 0.01) - path.along_at(t - 0.01)) * path.length / seconds
	editor.set_setting(0.4, 2)
	var slow_seconds := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	assert_gt(slow_seconds, seconds + 0.5)
	path = flight_between(3, 5)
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


func mouse(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = at
	return click


func move(at: Vector2, by: Vector2) -> InputEventMouseMotion:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.relative = by
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	return motion


func test_the_view_turns_and_the_path_still_drags() -> void:
	editor.pick(3, 5)
	var corner := Vector2(30, 300)
	pull(corner, corner + Vector2(120, -60))
	assert_ne(editor._round, 0.0, "dragging the sky turns")
	assert_lt(editor._down, 90.0, "and tilts")
	editor.set_3d(true)
	editor.turn_view(70.0, 0.0)
	var spot := Vector2(0.0, -8.0)
	pull_dot(spot)
	assert_lt(nearest(track_of(3, 5), spot), 0.3)


func test_the_handle_raises_the_chosen_point() -> void:
	one_dot()
	editor.set_3d(true)
	var before := at_dot().origin.y
	pull(editor.handle_on_screen(), editor.handle_on_screen() + Vector2(0, -80))
	assert_gt(at_dot().origin.y, before + 1.0)
	editor.undo()
	assert_almost_eq(at_dot().origin.y, before, 0.01)


func test_dragging_the_picture_tilts_the_camera() -> void:
	one_dot()
	editor._tilt_input(mouse(Vector2(10, 10), true))
	editor._tilt_input(move(Vector2(10, -40), Vector2(0, -50)))
	editor._tilt_input(mouse(Vector2(10, -40), false))
	var xf := at_dot()
	assert_lt(-rad_to_deg(asin(xf.basis.z.y)), -15.0, "looks further down")


func test_a_playing_view_is_moved_saved_and_flown_to() -> void:
	var rig: XoriaCameraRig = editor.rig
	var own := rig.land_pose(3)
	editor.show_views(true)
	editor.views.open(3)
	assert_true(rig.camera.current)
	var size: Vector2 = editor.get_viewport().get_visible_rect().size
	editor.views.move(size * 0.5, size * 0.5 + Vector2(120, 0))
	editor.views.set_part(1.3, 2)
	editor.views.set_part(10.0, 3)
	var pose := rig.land_pose(3)
	assert_lt(pose["target"].x, own["target"].x - 0.5, "dragging right pulls the land right")
	assert_almost_eq(pose["distance"], own["distance"] * 1.3, 0.01)
	assert_almost_eq(pose["pitch"], own["pitch"] - 10.0, 0.01)
	assert_eq(rig.flight_path(rig.land_pose(5), pose).points[XoriaFlightPath.STEPS],
		M.pose_position(pose["target"], pose["distance"], pose["pitch"]),
		"the flight ends there")
	editor.views.automatic()
	assert_eq(rig.land_pose(3), own)
	editor.views.undo()
	assert_eq(rig.land_pose(3), pose)
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_eq(saved.view_of(3), rig.routes.view_of(3))
	editor.show_views(false)
	assert_true(editor.view.current)


func test_phones_have_their_own_paths_and_views() -> void:
	var wide: XoriaCameraRig = editor.rig
	editor.pick(3, 5)
	pull_dot(Vector2(0.0, -8.0))
	var wide_track := track_of(3, 5).duplicate()
	editor.set_phone(true)
	var rig: XoriaCameraRig = editor.rig
	assert_ne(rig, wide)
	assert_lt(rig.aspect(), 1.0, "looks through an upright screen")
	assert_lt(nearest(track_of(3, 5), Vector2(0.0, -8.0)), 0.3, "follows the computer's path at first")
	pull_dot(Vector2(0.0, 2.0))
	assert_lt(nearest(track_of(3, 5), Vector2(0.0, 2.0)), 0.3)
	var shared: XoriaFlightRoutes = rig.routes
	assert_eq(wide.flight_path(wide.land_pose(3), wide.land_pose(5))._track_points, wide_track,
		"the computer's path stays")
	var wide_pose := wide.land_pose(3)
	var pose := rig.land_pose(3)
	editor.show_views(true)
	editor.views.open(3)
	editor.views.set_part(1.3, 2)
	assert_almost_eq(rig.land_pose(3)["distance"], pose["distance"] * 1.3, 0.01)
	assert_eq(wide.land_pose(3), wide_pose, "the computer's view stays")
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_true(saved.phone.views.is_empty(), "saved when the slider is let go")
	editor._save()
	saved = ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert_true(saved.phone.views.has(3))
	assert_true(saved.phone.has_route(3, 5))
	assert_eq(shared.views.size(), 0)
	editor.show_views(false)
	editor.set_phone(false)
	assert_eq(editor.rig, wide)
