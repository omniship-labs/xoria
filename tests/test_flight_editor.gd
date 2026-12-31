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


## A point on the line, on screen, s of the way through the flight's time.
func on_line(t: float) -> Vector2:
	var p: Vector3 = flight_between(3, 5).points[roundi(t * XoriaFlightPath.STEPS)]
	return editor.to_screen(Vector2(p.x, p.z), p.y)


## Metres a second at s of the way, on a flight of `seconds`.
func pace_at(s: float) -> float:
	var rig: XoriaCameraRig = editor.rig
	var path := flight_between(3, 5)
	var t := path.time_at(s)
	return (path.along_at(t + 0.01) - path.along_at(t - 0.01)) * path.length \
		/ rig.flight_length(rig.land_pose(3), rig.land_pose(5))


## How far the camera's heading is from facing `spot` at time t (degrees).
func off_target(path: XoriaFlightPath, t: float, spot: Vector2) -> float:
	var xf := path.frame(t)
	var to := spot - Vector2(xf.origin.x, xf.origin.z)
	var ahead := -xf.basis.z
	return absf(rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(to)))


func heading(path: XoriaFlightPath, t: float) -> Vector3:
	var ahead := -path.frame(t).basis.z
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


func test_a_slow_stretch_is_slow_between_its_points_only() -> void:
	one_dot()
	var rig: XoriaCameraRig = editor.rig
	var seconds := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	var dot := flight_between(3, 5).dot_places[0]
	var before := pace_at(dot * 0.5)
	var after := pace_at((dot + 1.0) * 0.5)
	click(on_line(0.75))
	assert_eq([editor.leg, editor.selected], [1, -1], "a click on the line picks the stretch")
	assert_eq(editor.dots.size(), 1, "and adds no point")
	editor.set_setting(0.4, 2)
	assert_gt(rig.flight_length(rig.land_pose(3), rig.land_pose(5)), seconds + 0.3)
	dot = flight_between(3, 5).dot_places[0]
	assert_lt(pace_at((dot + 1.0) * 0.5), after * 0.65)
	assert_almost_eq(pace_at(dot * 0.5), before, before * 0.15, "the other stretch keeps its pace")
	assert_almost_eq(flight_between(3, 5).along_at(1.0), 1.0, 0.001)
	assert_almost_eq(rig.routes.leg(5, 3)[0].x, 0.4, 0.001, "the way back keeps it")
	editor.reset_setting(2)
	assert_almost_eq(rig.flight_length(rig.land_pose(3), rig.land_pose(5)), seconds, 0.01)


func test_bending_a_stretch_keeps_its_settings_on_both_halves() -> void:
	one_dot()
	editor.selected = -1
	editor.leg = 1
	editor.set_setting(2.0, 2)
	pull(on_line(0.75), on_line(0.75) + Vector2(0, -40))
	assert_eq(editor.dots.size(), 2)
	assert_eq([editor.stretches[1].x, editor.stretches[2].x], [2.0, 2.0])
	editor.delete_dot(1)
	assert_eq(editor.stretches.size(), 2)


func test_the_camera_looks_at_the_target_from_a_point() -> void:
	one_dot()
	var start := heading(flight_between(3, 5), 0.0)
	var end := heading(flight_between(3, 5), 1.0)
	var spot := Vector2(-8.0, -6.0)
	pull(editor.aim_on_screen(), editor.to_screen(spot, editor.world.terrain.height_at(spot.x, spot.y)))
	assert_almost_eq(editor.looks[0], spot, Vector2.ONE * 0.6)
	var path := flight_between(3, 5)
	assert_lt(off_target(path, path.time_at(path.dot_places[0]), editor.looks[0]), 3.0)
	assert_almost_eq(heading(path, 0.0), start, Vector3.ONE * 0.01, "still starts on the play view")
	assert_almost_eq(heading(path, 1.0), end, Vector3.ONE * 0.01, "and ends on it")
	assert_eq(editor.rig.routes.aim(5, 3)[0], editor.looks[0], "the way back keeps it")
	editor.undo()
	assert_eq(editor.rig.routes.aim(3, 5)[0], XoriaFlightRoutes.NO_AIM)


func test_a_stretch_turns_early_late_or_the_other_way() -> void:
	one_dot()
	editor.aim_at(Vector2(-10.0, 6.0))
	editor.selected = -1
	editor.leg = 0
	var dot := flight_between(3, 5).dot_places[0]
	var t := flight_between(3, 5).time_at(dot) * 0.5
	var at_point := flight_between(3, 5).time_at(dot)
	editor.set_turning(XoriaFlightRoutes.TURN_EARLY)
	var early := heading(flight_between(3, 5), t)
	assert_almost_eq(early, heading(flight_between(3, 5), at_point), Vector3.ONE * 0.05,
		"turned by half way")
	editor.set_turning(XoriaFlightRoutes.TURN_LATE)
	assert_almost_eq(heading(flight_between(3, 5), t), heading(flight_between(3, 5), 0.0),
		Vector3.ONE * 0.05, "not yet turning half way")
	editor.set_turning(XoriaFlightRoutes.TURN_STEADY)
	var short := heading(flight_between(3, 5), t)
	editor.turn_other_way()
	var path := flight_between(3, 5)
	assert_gt(rad_to_deg(heading(path, t).angle_to(short)), 90.0, "goes round the other side")
	assert_lt(off_target(path, at_point, Vector2(-10.0, 6.0)), 3.0, "and arrives facing the same")
	assert_almost_eq(heading(path, 1.0), Vector3.FORWARD, Vector3.ONE * 0.01)


func test_a_stretch_can_be_flown_in_reverse() -> void:
	editor.rig.routes.set_route(3, 5, PackedVector2Array([Vector2(-6.0, 6.0), Vector2(6.0, 6.0)]))
	editor.pick(3, 5)
	editor.leg = 1
	var path := flight_between(3, 5)
	var mid := path.time_at((path.dot_places[0] + path.dot_places[1]) * 0.5)
	var ahead := heading(path, mid)
	editor.fly_in_reverse()
	path = flight_between(3, 5)
	assert_almost_eq(heading(path, mid), -ahead, Vector3.ONE * 0.05, "faces back")
	assert_almost_eq(heading(path, 0.0), Vector3.FORWARD, Vector3.ONE * 0.01)
	assert_almost_eq(heading(path, 1.0), Vector3.FORWARD, Vector3.ONE * 0.01)
	editor.turn_other_way()
	assert_eq(int(editor.stretches[1].z), 3, "both at once")
	editor.turn_other_way()
	editor.fly_in_reverse()
	assert_almost_eq(heading(flight_between(3, 5), mid), ahead, Vector3.ONE * 0.01)


## How far round in all the camera turns over a flight (degrees).
func turned(path: XoriaFlightPath) -> float:
	var sum := 0.0
	for i in XoriaFlightPath.STEPS:
		sum += rad_to_deg(heading(path, float(i) / XoriaFlightPath.STEPS).angle_to(
			heading(path, float(i + 1) / XoriaFlightPath.STEPS)))
	return sum


func reverse_all() -> void:
	for k in editor.stretches.size():
		editor.leg = k
		editor.fly_in_reverse()


func test_backing_south_never_turns_round() -> void:
	editor.pick(1, 7)
	var forward := turned(flight_between(1, 7))
	reverse_all()
	var path := flight_between(1, 7)
	assert_lt(turned(path), 30.0, "it was %d flying forward" % forward)
	for i in 11:
		assert_gt(heading(path, i / 10.0).dot(Vector3.FORWARD), 0.95, "faces north all the way")


## A turn round is only ever a half turn, where the drone goes into or out of
## reverse: never a spin.
func test_reverse_never_spins() -> void:
	for pair: Array in [[1, 7], [3, 5], [0, 8]]:
		editor.restart()
		editor.pick(pair[0], pair[1])
		var forward := turned(flight_between(pair[0], pair[1]))
		for k in editor.stretches.size():
			editor.leg = k
			editor.fly_in_reverse()
			var changes := 2 if k > 0 and k < editor.stretches.size() - 1 else 1
			assert_lt(turned(flight_between(pair[0], pair[1])), forward + 190.0 * changes,
				"%s with stretch %d in reverse" % [pair, k])
			editor.fly_in_reverse()
		reverse_all()
		assert_lt(turned(flight_between(pair[0], pair[1])), forward + 30.0, "%s all in reverse" % [pair])


func test_the_timeline_shows_the_flight_at_its_real_speed() -> void:
	one_dot()
	var rig: XoriaCameraRig = editor.rig
	var seconds := rig.flight_length(rig.land_pose(3), rig.land_pose(5))
	editor.scrub(0.5)
	assert_true(editor._picture.visible)
	var board: Transform3D = editor.world.board.global_transform
	assert_almost_eq(editor._eye.global_position,
		board * flight_between(3, 5).frame(0.5).origin, Vector3.ONE * 0.01)
	editor.scrub(0.0)
	editor.toggle_play()
	editor._process(1.0)
	assert_almost_eq(editor.at_time, 1.0 / seconds, 0.001)
	editor._process(100.0)
	assert_false(editor.playing, "stops at the end")


func test_a_bend_is_looked_into() -> void:
	for side: float in [-1.0, 1.0]:
		editor.rig.routes.set_route(3, 5, PackedVector2Array([Vector2(-6.0, 6.0),
			Vector2(0.0, 6.0 + side * 6.0), Vector2(6.0, 6.0)]))
		var path := flight_between(3, 5)
		var s := path.dot_places[1]
		var t := path.time_at(s)
		var a := path.points[roundi((t - 0.03) * XoriaFlightPath.STEPS)]
		var b := path.points[roundi(t * XoriaFlightPath.STEPS)]
		var c := path.points[roundi((t + 0.03) * XoriaFlightPath.STEPS)]
		var going := Vector2(c.x - a.x, c.z - a.z)
		var turns := Vector2(b.x - a.x, b.z - a.z).angle_to(Vector2(c.x - b.x, c.z - b.z))
		var ahead := -path.frame(t).basis.z
		var looks := going.angle_to(Vector2(ahead.x, ahead.z))
		assert_gt(looks * signf(turns), deg_to_rad(5.0), "looks into the bend")


func test_the_timeline_marks_the_points() -> void:
	one_dot()
	editor.selected = -1
	editor.choose_at_time(0)
	var path := flight_between(3, 5)
	assert_eq(editor.selected, 0)
	assert_almost_eq(editor.at_time, path.time_at(path.dot_places[0]), 0.001)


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


func test_mist_is_placed_saved_and_shown_in_its_playing_view() -> void:
	var rig: XoriaCameraRig = editor.rig
	editor.show_views(true)
	editor.views.open(3)
	var views: Control = editor.views
	views.add_mist()
	assert_eq(views.spots().size(), 1)
	var at: Vector2 = views.spot_on_screen(0)
	var size: Vector2 = editor.get_viewport().get_visible_rect().size
	assert_almost_eq(at, size * 0.5, size * 0.1, "lands in the middle of the view")
	var before: Vector4 = views.spots()[0]
	views.drag_mist(at + Vector2(120, 0))
	assert_gt(views.spots()[0].x, before.x + 0.3)
	views.set_mist_part(4.0, 2)
	assert_eq(views.spots()[0].z, 4.0)
	assert_eq(editor.world.mist_spots.spots, views.spots())
	assert_eq(rig.mist_spots(), views.spots(), "the game shows it on this land")
	rig.view_land(5, true)
	assert_eq(rig.mist_spots().size(), 0, "and not on another")
	rig.view_land(3, true)
	editor._save()
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_eq(saved.mist_of(3), views.spots())
	views.remove_mist()
	assert_eq(views.spots().size(), 0)
	views.undo()
	assert_eq(views.spots().size(), 1)


func test_mist_lies_round_the_land_in_play() -> void:
	var rig: XoriaCameraRig = editor.rig
	editor.show_views(true)
	editor.views.open(3)
	assert_eq([editor.world.mist_around.land, rig.surround_mist()], [3, rig.routes.surround])
	editor.views.set_surround(0.0)
	assert_eq(editor.world.mist_around.land, -1)
	assert_eq(editor.world.mist_around.get_child_count(), 0)
	editor.views.set_surround(0.8)
	editor.views.set_radius(3.0)
	assert_eq(editor.world.mist_around.radius, 3.0)
	editor._save()
	var saved := ResourceLoader.load(SAVE, "", ResourceLoader.CACHE_MODE_IGNORE) as XoriaFlightRoutes
	assert_almost_eq(saved.surround, 0.8, 0.001)
	editor.show_views(false)
	assert_eq(rig.surround_mist(), 0.0, "none over the editor's map")
	rig.camera.make_current()
	rig.view_world(true)
	assert_eq(rig.surround_mist(), 0.0, "nor over the whole world")


func test_the_mist_comes_in_where_a_flight_ends() -> void:
	var rig: XoriaCameraRig = editor.rig
	editor.pick(1, 7)
	editor.scrub(0.5)
	assert_eq(rig.surround_mist(), 0.0, "none on the way")
	editor.scrub(1.0)
	assert_eq(rig.surround_mist(), rig.routes.surround)
	assert_eq(editor.view.cull_mask & XoriaLandShade.MIST_LAYER, 0, "the map stays clear")
	editor.scrub(0.9)
	assert_eq(rig.surround_mist(), 0.0)
	editor.fly()
	assert_eq(rig.surround_mist(), 0.0, "none while flying")
	rig.skip_flight()
	rig.advance_flight(30.0)
	assert_eq(rig.surround_mist(), rig.routes.surround, "it comes in on arrival")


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
