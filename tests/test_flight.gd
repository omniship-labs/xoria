extends GutTest
## Drone flight between turns (issue #16): a skipped flight lands on the same
## view as a finished one, and flights off never leaves the camera between lands.

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")

var world: XoriaWorld
var rig: XoriaCameraRig


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	rig.routes = XoriaFlightRoutes.new() # these test the drone's own way
	add_child_autofree(rig)
	rig.set_process(false) # the test drives the flight


func xf_close(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.001 \
		and a.basis.x.distance_to(b.basis.x) < 0.001 \
		and a.basis.y.distance_to(b.basis.y) < 0.001 \
		and a.basis.z.distance_to(b.basis.z) < 0.001


func finished_view(land: int) -> Transform3D:
	rig.view_world(true)
	rig.view_land(land)
	assert_true(rig.is_flying())
	var steps := 0
	while rig.is_flying() and steps < 1000:
		rig.advance_flight(1.0 / 60.0)
		steps += 1
	assert_false(rig.is_flying())
	return rig.camera.global_transform


func skipped_view(land: int) -> Transform3D:
	rig.view_world(true)
	rig.view_land(land)
	rig.advance_flight(0.4)
	rig.skip_flight()
	assert_true(rig.is_flying(), "a skip eases in, it doesn't jump")
	for i in 30:
		rig.advance_flight(1.0 / 60.0)
	assert_false(rig.is_flying(), "and stops within about 0.3 s")
	return rig.camera.global_transform


func test_skipped_flight_lands_on_the_finished_view() -> void:
	for land in 9:
		assert_true(xf_close(finished_view(land), skipped_view(land)), "land %d" % land)


func test_skipping_a_level_flight_lands_on_the_finished_view() -> void:
	rig.view_land(0, true)
	rig.view_land(8)
	while rig.is_flying():
		rig.advance_flight(1.0 / 60.0)
	var done := rig.camera.global_transform
	rig.view_land(0, true)
	rig.view_land(8)
	rig.advance_flight(rig._flight_len * 0.5)
	rig.skip_flight()
	for i in 30:
		rig.advance_flight(1.0 / 60.0)
	assert_false(rig.is_flying())
	assert_true(xf_close(done, rig.camera.global_transform))


func test_flight_dips_down_and_flies_level_at_eye_height() -> void:
	rig.view_land(0, true)
	var start := rig.camera.global_position
	rig.view_land(8)
	assert_true(rig.is_flying())
	rig.advance_flight(rig._flight_len * 0.5)
	var mid := rig.camera.global_position
	var forward := -rig.camera.global_transform.basis.z
	var ground := world.terrain.highest_near(mid.x, mid.z, rig.drone_radius)
	assert_lt(mid.y - ground, rig.eye_height + 2.0, "low over the land mid-flight")
	assert_lt(mid.y, start.y, "below the play height")
	assert_true(mid.x > -12 and mid.x < 12, "and between the lands")
	assert_lt(forward.y, 0.0, "looking down at the lands")
	# Decision (23 Dec): like a bird, facing the way it flies.
	var level := Vector3(forward.x, 0.0, forward.z).normalized()
	assert_gt(level.x, 0.5, "facing the next land")
	assert_gt(level.z, 0.0, "which lies to the south")


func test_level_flight_never_below_the_floor_looking_up_or_rolling() -> void:
	for pair in [[0, 8], [3, 4], [2, 6], [7, 1], [1, 7], [4, 1]]:
		var path := XoriaFlightPath.build(rig.land_pose(pair[0]), rig.land_pose(pair[1]),
			PackedVector3Array(), null, rig.eye_height)
		for i in 101:
			var xf := path.frame(i / 100.0)
			assert_true(xf.origin.y >= 0.5, "above the floor %s" % str(pair))
			if i >= 45 and i <= 55:
				if pair == [0, 8]:
					assert_almost_eq(xf.origin.y, rig.eye_height, 0.25, "at eye height mid-flight")
				else:
					# A short hop doesn't dive all the way down.
					assert_lt(xf.origin.y, path.points[0].y - 2.0, "well down mid-flight %s" % str(pair))
			assert_true(-xf.basis.z.y <= 0.0, "never looks past level %s" % str(pair))
			assert_almost_eq(xf.basis.x.y, 0.0, 0.001, "never rolls %s" % str(pair))


## Decision (16 Dec): a calm flight. Over every flight between lands the drone
## slows down near the ground (24 Dec) and flies there at an even speed, never jolts up, down or sideways,
## and turns its view smoothly; it never doubles back on itself.
func test_every_flight_is_calm() -> void:
	var dt := 1.0 / 60.0
	for a in 9:
		for b in 9:
			if a == b:
				continue
			rig.view_land(a, true)
			rig.view_land(b)
			var xfs: Array[Transform3D] = [rig.camera.global_transform]
			var times: Array[float] = [0.0]
			while rig.is_flying():
				rig.advance_flight(dt)
				xfs.append(rig.camera.global_transform)
				times.append(rig._flight_t)
			var way := xfs[xfs.size() - 1].origin - xfs[0].origin
			way.y = 0.0
			var low_speed := INF
			var high_speed := 0.0
			var top_speed := 0.0
			var worst_acc := 0.0
			var worst_turn_acc := 0.0
			var backwards := false
			for i in range(2, xfs.size()):
				var v1 := (xfs[i].origin - xfs[i - 1].origin) / dt
				var v0 := (xfs[i - 1].origin - xfs[i - 2].origin) / dt
				worst_acc = maxf(worst_acc, (v1 - v0).length() / dt)
				var r1 := xfs[i - 1].basis.get_rotation_quaternion().angle_to(
					xfs[i].basis.get_rotation_quaternion())
				var r0 := xfs[i - 2].basis.get_rotation_quaternion().angle_to(
					xfs[i - 1].basis.get_rotation_quaternion())
				worst_turn_acc = maxf(worst_turn_acc, absf(r1 - r0) / (dt * dt))
				var over_ground := Vector2(v1.x, v1.z).length()
				top_speed = maxf(top_speed, over_ground)
				if times[i] > 0.4 and times[i] < 0.6:
					low_speed = minf(low_speed, over_ground)
					high_speed = maxf(high_speed, over_ground)
				if Vector3(v1.x, 0.0, v1.z).dot(way) < -0.01:
					backwards = true
			var pair := "%d to %d" % [a, b]
			assert_lt(high_speed / low_speed, 1.25, "an even speed, %s" % pair)
			assert_lt(high_speed, top_speed, "slower near the ground, %s" % pair)
			assert_lt(worst_acc, 80.0, "no jolts, %s" % pair)
			assert_lt(worst_turn_acc, 20.0, "smooth turns, %s" % pair)
			assert_false(backwards, "never doubles back, %s" % pair)


## Decision (12 Dec): no choppy landing at the end of a flight. The last frames must
## glide into the play view: each step no bigger than the one before, and the
## last flight frame within a hair of the final pose, with no snap after it.
func test_arrival_glides_into_the_play_view() -> void:
	for pair in [[3, 4], [0, 8], [4, 4 - 3]]:
		rig.view_land(pair[0], true)
		rig.view_land(pair[1])
		var xfs: Array[Transform3D] = []
		while rig.is_flying():
			rig.advance_flight(1.0 / 60.0)
			xfs.append(rig.camera.global_transform)
		var n := xfs.size()
		assert_gt(n, 30)
		var last_move := INF
		var last_turn := INF
		for i in range(n - 12, n):
			var move := xfs[i].origin.distance_to(xfs[i - 1].origin)
			var turn := xfs[i].basis.get_rotation_quaternion().angle_to(
				xfs[i - 1].basis.get_rotation_quaternion())
			assert_true(move <= last_move + 0.002, "slowing down, %s frame %d" % [str(pair), i])
			assert_true(turn <= last_turn + 0.002, "turning ever slower, %s frame %d" % [str(pair), i])
			last_move = move
			last_turn = turn
		assert_lt(last_move, 0.01, "no snap on arrival %s" % str(pair))
		assert_lt(last_turn, 0.005, "no turn snap on arrival %s" % str(pair))


## Decision (23 Dec): like a bird, the drone faces the way it flies. Once under
## way the view looks along the ground track on every flight, never gliding
## sideways or backwards, and it ends facing north again.
func test_the_view_faces_the_way_it_flies() -> void:
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
			# Flights to the bottom row run out over the south edge, where facing
			# the way would show only the void, so those may turn less; flights
			# back down the board turn north again sooner.
			if b >= 6:
				continue
			var south := b / 3 > a / 3
			for i in range(36 if south else 40, 45 if south else 61):
				var xf := path.frame(i / 100.0)
				var moved := path.frame(i / 100.0 + 0.005).origin - path.frame(i / 100.0 - 0.005).origin
				var way := Vector2(moved.x, moved.z).normalized()
				var ahead := Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized()
				assert_lt(rad_to_deg(absf(way.angle_to(ahead))), 30.0,
					"facing forward, %d to %d at %d/100" % [a, b, i])
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
			for t: float in [0.0, 1.0]:
				assert_almost_eq(path.frame(t).basis.x, Vector3.RIGHT, Vector3.ONE * 0.001,
					"north up at the play views, %d to %d" % [a, b])


## Decision (23 Dec): the glide feels like a bird's. On the low part it flies
## level with the ground, looking nearly level, the horizon in the picture.
func check_looks_ahead(pair: Array) -> void:
	var path := rig.flight_path(rig.land_pose(pair[0]), rig.land_pose(pair[1]))
	var down := rad_to_deg(asin(path.frame(0.5).basis.z.y))
	# Back down the board it looks further down, at the lands rather than the
	# empty sky past the edge.
	var most := 48.0 if pair[1] / 3 > pair[0] / 3 or pair[1] >= 6 else 25.0
	assert_between(down, 0.0, most, "looking nearly level, %s" % str(pair))
	assert_lt(path.frame(0.5).origin.y, 8.5, "low over the lands, %s" % str(pair))


func test_the_view_looks_ahead_on_the_way() -> void:
	for a in 9:
		for b in 9:
			if a != b:
				check_looks_ahead([a, b])


## The gaze goes with the height: it only lifts while the drone sinks and
## only sinks while it climbs, so a high drone never stares at empty sky.
func test_the_gaze_lifts_only_as_the_drone_sinks() -> void:
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
			for i in 41:
				var t := i / 40.0
				var down := rad_to_deg(asin(path.frame(t).basis.z.y))
				var view := lerpf(-rig.land_pose(a)["pitch"], -rig.land_pose(b)["pitch"],
					XoriaFlightPath._smoother(t))
				var dip := XoriaFlightPath.dip_at(t)
				var least := lerpf(view, -rig.flight_look, dip)
				assert_between(down, least - 0.05,
					lerpf(view, -rig.flight_steepest, dip) + 0.05, "%d to %d at %d/40" % [a, b, i])


## On a phone held upright the play views stand far higher. The glide still
## comes well down, stays clear of the land and never jolts.
func test_a_phone_glide_comes_down_too() -> void:
	var size := get_tree().root.size
	get_tree().root.size = Vector2i(390, 844)
	for pair in [[0, 1], [4, 7], [2, 5], [8, 0], [6, 7]]:
		rig.view_land(pair[0], true)
		var from := rig.camera.global_position
		rig.view_land(pair[1])
		assert_gt(from.y, 20.0, "a phone's play view stands high")
		var low := INF
		var last := from
		var last_v := Vector3.ZERO
		var worst := 0.0
		while rig.is_flying():
			rig.advance_flight(1.0 / 60.0)
			var p := rig.camera.global_position
			var v := (p - last) * 60.0
			worst = maxf(worst, (v - last_v).length() * 60.0)
			last_v = v
			last = p
			low = minf(low, p.y)
			assert_gt(p.y - world.terrain.highest_near(p.x, p.z, rig.drone_radius),
				rig.drone_clearance, "clear of the land %s" % str(pair))
		assert_lt(low, from.y * 0.6, "well down on the way %s" % str(pair))
		assert_lt(worst, 90.0, "no jolts %s" % str(pair))
	get_tree().root.size = size


## Cliff falls' play view stands far higher than its neighbours' on a wide
## screen. A flight to or from it is a glide like any other, not a quick zoom.
func test_lands_at_very_different_heights_still_glide() -> void:
	rig.view_land(5, true)
	rig.view_land(2)
	assert_true(rig._level, "a glide between lands")
	assert_gt(rig._flight_len, rig.flight_seconds * 0.95, "as long as any other")


## The low part follows the land: just over a hill, and back down after it.
func test_the_glide_follows_the_land() -> void:
	var t := XoriaTerrainHeights.new()
	var hill := BoxMesh.new()
	hill.size = Vector3(3.0, 3.0, 60.0)
	t.add_faces(hill.get_faces(), Transform3D(Basis(), Vector3(0.0, 1.5, 0.0)))
	var path := XoriaFlightPath.build(rig.land_pose(3), rig.land_pose(5), PackedVector3Array(), t,
		rig.eye_height, rig.drone_clearance, rig.drone_radius, rig.terrain_climb, 5.0)
	var over := path.frame(0.5).origin
	assert_almost_eq(over.x, 0.0, 1.5, "over the hill half way")
	assert_between(over.y, 3.0 + rig.drone_clearance - 0.01, 3.0 + rig.eye_height + 0.5, "just over it")
	var before := INF
	var after := INF
	for i in 101:
		var p := path.frame(i / 100.0).origin
		if p.x < -3.0:
			before = minf(before, p.y)
		elif p.x > 3.0:
			after = minf(after, p.y)
	assert_lt(before, over.y - 0.8, "lower before it")
	assert_lt(after, over.y - 0.8, "and lower again after it")


## How far it turns can be set on the rig in the Inspector.
func test_the_turn_is_an_inspector_setting() -> void:
	rig.flight_turn = 0.0
	var path := rig.flight_path(rig.land_pose(3), rig.land_pose(5))
	var ahead := -path.frame(0.5).basis.z
	assert_almost_eq(ahead.x, 0.0, 0.001, "no turn: facing straight up the board")


## How much of the picture is empty sky past the board's edge at time t.
func empty_share(path: XoriaFlightPath, t: float) -> float:
	var xf := path.frame(t)
	var turn := xf.basis.get_euler()
	var tan_v := tan(deg_to_rad(rig.vfov) * 0.5)
	return XoriaFlightPath._empty_share(XoriaFlightPath._skyline(xf.origin, turn.y, tan_v,
		rig.aspect(), world.terrain), turn.x, tan_v)


## Decision (24 Dec): a flight back down the board shows the lands, not the void
## past the south edge.
func test_flights_down_the_board_keep_the_lands_in_view() -> void:
	var was := get_tree().root.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(390, 844)]:
		get_tree().root.size = size
		await get_tree().process_frame
		for a in 6:
			for b in range(a / 3 * 3 + 3, 9):
				var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
				for i in range(5, 20):
					var t := i / 20.0
					var facing := absf(path.frame(t).basis.get_euler().y)
					# Facing north the mountains stand in that sky.
					if facing > PI * 0.6:
						assert_lt(empty_share(path, t), 0.65,
							"%d to %d at %d/20, %s" % [a, b, i, str(size)])
	get_tree().root.size = was


## Decision (24 Dec): the drone is smaller than the people, so on a flight it
## finds its way between houses, trees and rocks rather than over them.
func test_the_drone_flies_between_things() -> void:
	var over_way := 0.0
	var over_straight := 0.0
	for a in 9:
		for b in 9:
			if a == b:
				continue
			var path := rig.flight_path(rig.land_pose(a), rig.land_pose(b))
			var from := path.points[0]
			var to := path.points[path.points.size() - 1]
			for i in range(30, 71):
				var at := path.frame(i / 100.0).origin
				var straight := from.lerp(to, XoriaFlightPath.travel(i / 100.0))
				over_way += world.terrain.height_at(at.x, at.z)
				over_straight += world.terrain.height_at(straight.x, straight.z)
	assert_lt(over_way, over_straight * 0.75, "over lower ground than the straight way")


## The camera's look can be tuned on the rig in the Inspector.
func test_the_look_down_is_an_inspector_setting() -> void:
	var from := rig.land_pose(1)
	var to := rig.land_pose(4)
	var normal := rig.flight_path(from, to).frame(0.4).basis.z.y
	rig.flight_sky = 1.0
	assert_almost_eq(rad_to_deg(asin(rig.flight_path(from, to).frame(0.4).basis.z.y)),
		-rig.flight_look, 1.0, "no limit on the sky: looking as level as set")
	rig.flight_sky = 0.0
	assert_gt(rig.flight_path(from, to).frame(0.4).basis.z.y, normal, "less sky looks further down")


func test_backing_away_from_the_edge_is_an_inspector_setting() -> void:
	var from := rig.land_pose(4)
	var to := rig.land_pose(7)
	# With no trees on the rim there is only the void past the south edge.
	rig.world = null
	assert_lt(-rig.flight_path(from, to).frame(0.4).basis.z.z, 0.0, "keeps facing the lands")
	rig.flight_turn_sky = 1.0
	assert_gt(-rig.flight_path(from, to).frame(0.4).basis.z.z, 0.0, "always faces the way it flies")
	rig.world = world


func test_the_level_route_is_one_interface() -> void:
	var from := rig.land_pose(3)
	var to := rig.land_pose(5)
	assert_eq(rig.flight_route(from, to).size(), 0, "straight today, view to view")
	# A land's own route: the drone follows a smooth curve through it.
	var via := Vector3(0.0, rig.eye_height, 24.0)
	var path := XoriaFlightPath.build(from, to, PackedVector3Array([via]), null, rig.eye_height)
	var nearest := INF
	for p in path.points:
		nearest = minf(nearest, Vector2(p.x, p.z).distance_to(Vector2(via.x, via.z)))
	assert_lt(nearest, 0.2, "through the waypoint")


func test_corner_to_corner_takes_longer_than_neighbours() -> void:
	var near := rig.flight_length(rig.land_pose(3), rig.land_pose(4))
	var far := rig.flight_length(rig.land_pose(0), rig.land_pose(8))
	# Turning a quarter to face the way and back takes about a second more, turning
	# round to fly south two.
	assert_almost_eq(near, rig.flight_seconds + 1.1, 0.1)
	assert_gt(far, near * 1.2)
	assert_lt(far, near * 1.5)
	var north := rig.flight_length(rig.land_pose(4), rig.land_pose(1))
	assert_almost_eq(north, rig.flight_seconds, 0.1, "no turn to make")


func test_play_anywhere_rises_straight_up() -> void:
	rig.view_land(4, true)
	var start := rig.camera.global_position
	rig.view_world()
	rig.advance_flight(rig._flight_len * 0.5)
	var mid := rig.camera.global_position
	assert_almost_eq(mid.x, start.x, 0.05)
	assert_gt(mid.y, start.y)


## Decision (17 Dec): on the way to the whole world (Game over) the camera
## keeps looking at the board, so the lands shrink away in the middle of the
## view instead of the mountains filling it.
func test_rise_to_the_world_keeps_looking_at_the_board() -> void:
	for l in 9:
		rig.view_land(l, true)
		rig.view_world()
		var half := XoriaCameraRig.G.BOARD_SIZE * 0.5 + 1.0
		var last_height := -INF
		while rig.is_flying():
			rig.advance_flight(1.0 / 30.0)
			var xf := rig.camera.global_transform
			var ahead := -xf.basis.z
			assert_lt(ahead.y, -0.3, "looking down, land %d" % l)
			var hit := xf.origin + ahead * (-xf.origin.y / ahead.y)
			assert_lt(absf(hit.x), half, "at the board, land %d" % l)
			assert_lt(absf(hit.z), half, "at the board, land %d" % l)
			assert_true(xf.origin.y >= last_height - 0.001, "only rising, land %d" % l)
			last_height = xf.origin.y


func test_flights_off_cuts_straight_to_the_land() -> void:
	rig.flights_enabled = false
	rig.view_land(0, true)
	for land in 9:
		rig.view_land(land)
		assert_false(rig.is_flying(), "never between lands")
		var expected: Dictionary = rig.land_pose(land)
		assert_almost_eq(rig.target, expected["target"], Vector3.ONE * 0.001)
	rig.view_world()
	assert_false(rig.is_flying())


func test_same_land_needs_no_flight() -> void:
	rig.view_land(4, true)
	rig.view_land(4)
	assert_false(rig.is_flying())


func test_a_fade_ends_on_the_view_asked_for() -> void:
	# The first fade after launch, with no flight before it: the flight's own
	# steps must not move the camera while it fades.
	rig.reduced_motion = true
	rig.view_land(1)
	for i in 4:
		rig.advance_flight(0.1)
	await wait_seconds(rig.fade_seconds * 2.0 + 0.3)
	assert_false(rig.is_flying())
	var seen: Vector3 = rig.camera.global_position
	rig.view_land(1, true)
	assert_almost_eq(seen, rig.camera.global_position, Vector3.ONE * 0.01)


func test_reduced_motion_fades_and_skip_ends_it() -> void:
	rig.reduced_motion = true
	rig.view_land(0, true)
	rig.view_land(8)
	assert_true(rig.is_flying(), "a fade is under way")
	rig.skip_flight()
	assert_false(rig.is_flying())
	assert_eq(rig.fade_rect.color.a, 0.0)
	var expected: Dictionary = rig.land_pose(8)
	assert_almost_eq(rig.target, expected["target"], Vector3.ONE * 0.001)
