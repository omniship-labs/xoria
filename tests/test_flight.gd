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
	assert_lt(mid.y, 4.0, "low over the ground mid-flight")
	assert_lt(mid.y, start.y, "below the play height")
	assert_true(mid.x > -12 and mid.x < 12, "and between the lands")
	assert_lt(absf(forward.y), 0.15, "looking about level, at the view")
	assert_gt(forward.dot(Vector3(1, 0, 1).normalized()), 0.9, "facing the next land")


func test_level_flight_never_below_the_floor_or_looking_up() -> void:
	for pair in [[0, 8], [3, 4], [2, 6], [7, 1]]:
		var from: Dictionary = rig.land_pose(pair[0])
		var to: Dictionary = rig.land_pose(pair[1])
		for i in 101:
			var f := XoriaCameraRig.flight_frame(from, to, rig.eye_height, i / 100.0)
			assert_true(f["position"].y >= 0.5, "above the floor")
			if i >= 30 and i <= 70:
				assert_true(f["position"].y >= rig.eye_height - 0.05, "at eye height mid-flight")
				assert_true(f["position"].y <= rig.eye_height + 1.0, "not above it either")
			assert_true(f["pitch"] <= 0.0, "never looks past level")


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


func test_the_level_route_is_one_interface() -> void:
	var route := rig.flight_route(rig.land_pose(3), rig.land_pose(5))
	assert_eq(route.size(), 2, "straight today: in and out of the level part")
	for p in route:
		assert_almost_eq(p.y, rig.eye_height, 0.001)


func test_corner_to_corner_takes_longer_than_neighbours() -> void:
	var near := rig.flight_length(rig.land_pose(3), rig.land_pose(4))
	var far := rig.flight_length(rig.land_pose(0), rig.land_pose(8))
	assert_almost_eq(near, rig.flight_seconds, 0.05)
	assert_gt(far, near * 1.25)
	assert_lt(far, near * 1.5)


func test_play_anywhere_rises_straight_up() -> void:
	rig.view_land(4, true)
	var start := rig.camera.global_position
	rig.view_world()
	rig.advance_flight(rig._flight_len * 0.5)
	var mid := rig.camera.global_position
	assert_almost_eq(mid.x, start.x, 0.01)
	assert_gt(mid.y, start.y)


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
