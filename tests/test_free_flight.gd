extends GutTest
## Free drone flight (issue #47): the floor, the ceiling, the outer edge and
## rising softly over what stands on the land.

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")


static func box_faces(center: Vector3, half: Vector3) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var mesh := BoxMesh.new()
	mesh.size = half * 2.0
	for p in mesh.get_faces():
		faces.append(p + center)
	return faces


func fly(f: XoriaFreeFlight, seconds: float, move: Vector3, dt: float = 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds:
		f.step(dt, move)
		t += dt


func test_forward_flies_the_way_it_faces_and_stays_level() -> void:
	var f := XoriaFreeFlight.new()
	f.position = Vector3(0, 5, 10)
	f.pitch = deg_to_rad(-40.0)
	fly(f, 1.0, Vector3(0, 0, 1))
	assert_lt(f.position.z, 10.0 - 2.0, "flew north")
	assert_almost_eq(f.position.x, 0.0, 0.001)
	assert_almost_eq(f.position.y, 5.0, 0.001, "looking down does not dive")
	f.turn(Vector2(PI * 0.5, 0.0))
	var x := f.position.x
	fly(f, 2.0, Vector3(0, 0, 1))
	assert_gt(f.position.x, x + 2.0, "turned right, now flies east")


func test_eases_into_and_out_of_speed() -> void:
	var f := XoriaFreeFlight.new()
	f.position = Vector3(0, 5, 0)
	f.step(1.0 / 60.0, Vector3(0, 0, 1))
	assert_lt(f.velocity.length(), f.speed() * 0.2, "no jump to full speed")
	fly(f, 2.0, Vector3(0, 0, 1))
	assert_almost_eq(f.velocity.length(), f.speed(), f.speed() * 0.05, "reaches it")
	fly(f, 2.0, Vector3.ZERO)
	assert_lt(f.velocity.length(), 0.05, "glides to a stop")


func test_never_sinks_below_the_floor_and_never_lands() -> void:
	var f := XoriaFreeFlight.new()
	f.position = Vector3(2, 3, 2)
	fly(f, 5.0, Vector3(0, -1, 0))
	assert_almost_eq(f.position.y, XoriaFreeFlight.FLOOR, 0.01, "glides at its lowest height")
	assert_gt(f.position.y, 0.0)


func test_rises_softly_over_a_roof_before_reaching_it() -> void:
	var t := XoriaTerrainHeights.new()
	# A 3 m hut on the way.
	t.add_faces(box_faces(Vector3(0, 1.5, -6), Vector3(1.5, 1.5, 1.5)), Transform3D.IDENTITY)
	var f := XoriaFreeFlight.new()
	f.terrain = t
	f.position = Vector3(0, XoriaFreeFlight.FLOOR, 4)
	var last_y := f.position.y
	var biggest_jump := 0.0
	var lowest_over_roof := INF
	for i in 60 * 6:
		f.step(1.0 / 60.0, Vector3(0, 0, 1))
		biggest_jump = maxf(biggest_jump, f.position.y - last_y)
		last_y = f.position.y
		if absf(f.position.z + 6.0) < 1.5:
			lowest_over_roof = minf(lowest_over_roof, f.position.y)
	assert_gt(lowest_over_roof, 3.0, "over the roof, never through it")
	assert_lt(biggest_jump, 0.25, "a glide, not a hop")
	assert_lt(f.position.z, -10.0, "kept going past it")


func test_rises_in_time_even_at_top_speed() -> void:
	var t := XoriaTerrainHeights.new()
	t.add_faces(box_faces(Vector3(0, 2.0, -6), Vector3(1.0, 2.0, 1.0)), Transform3D.IDENTITY)
	var f := XoriaFreeFlight.new()
	f.terrain = t
	f.speed_index = XoriaFreeFlight.SPEEDS.size() - 1
	f.position = Vector3(0, XoriaFreeFlight.FLOOR, 16)
	var biggest_jump := 0.0
	var last_y := f.position.y
	for i in 60 * 3:
		f.step(1.0 / 60.0, Vector3(0, 0, 1))
		biggest_jump = maxf(biggest_jump, f.position.y - last_y)
		last_y = f.position.y
	assert_lt(biggest_jump, 0.6, "still a glide when fast")


## Decision (24 Dec): the drone is smaller than the people (1 m tall): it flies
## below their eyes, and between things rather than over them.
func test_flies_low_through_a_gap_between_houses() -> void:
	assert_lt(XoriaFreeFlight.FLOOR, 0.5, "under half a person's height")
	var t := XoriaTerrainHeights.new()
	# Two 3 m houses with a 2 m lane between them.
	for side: float in [-1.0, 1.0]:
		t.add_faces(box_faces(Vector3(side * 2.4, 1.5, -6), Vector3(1.3, 1.5, 1.5)), Transform3D.IDENTITY)
	var f := XoriaFreeFlight.new()
	f.terrain = t
	f.position = Vector3(0, XoriaFreeFlight.FLOOR, 0)
	var highest := 0.0
	for i in 60 * 6:
		f.step(1.0 / 60.0, Vector3(0, 0, 1))
		highest = maxf(highest, f.position.y)
	assert_lt(f.position.z, -9.0, "through to the other side")
	assert_lt(highest, 0.6, "down the lane, not over the roofs")


func test_hovering_beside_a_house_does_not_lift_it() -> void:
	var t := XoriaTerrainHeights.new()
	t.add_faces(box_faces(Vector3(0, 1.5, -2), Vector3(1.0, 1.5, 1.0)), Transform3D.IDENTITY)
	var f := XoriaFreeFlight.new()
	f.terrain = t
	f.position = Vector3(0, XoriaFreeFlight.FLOOR, 0.3)
	fly(f, 3.0, Vector3.ZERO)
	assert_almost_eq(f.position.y, XoriaFreeFlight.FLOOR, 0.01)


func test_slower_close_to_the_ground() -> void:
	var f := XoriaFreeFlight.new()
	f.position = Vector3(0, XoriaFreeFlight.FLOOR, 10)
	fly(f, 2.0, Vector3(0, 0, 1))
	assert_almost_eq(f.velocity.length(), f.speed() * XoriaFreeFlight.LOW_SPEED, 0.1)


func test_slows_and_stops_softly_at_the_ceiling() -> void:
	var f := XoriaFreeFlight.new()
	f.ceiling = 40.0
	f.speed_index = XoriaFreeFlight.SPEEDS.size() - 1
	f.position = Vector3(0, 20, 0)
	fly(f, 10.0, Vector3(0, 1, 0))
	assert_lte(f.position.y, 40.0)
	assert_gt(f.position.y, 40.0 - XoriaFreeFlight.SOFT_BAND)
	assert_lt(f.velocity.y, 0.5, "slowed to a stop, no bounce")


func test_slows_and_stops_softly_at_the_edge() -> void:
	var f := XoriaFreeFlight.new()
	f.edge = 26.0
	f.speed_index = XoriaFreeFlight.SPEEDS.size() - 1
	f.position = Vector3(0, 5, 0)
	fly(f, 10.0, Vector3(0, 0, 1))
	assert_gte(f.position.z, -26.0)
	assert_lt(f.position.z, -26.0 + XoriaFreeFlight.SOFT_BAND)
	assert_lt(absf(f.velocity.z), 0.5)
	# It can always turn and fly back.
	fly(f, 2.0, Vector3(0, 0, -1))
	assert_gt(f.position.z, -26.0 + 2.0)


func test_look_up_and_down_has_limits() -> void:
	var f := XoriaFreeFlight.new()
	f.turn(Vector2(0, 10.0))
	assert_almost_eq(rad_to_deg(f.pitch), XoriaFreeFlight.LOOK_UP, 0.01)
	f.turn(Vector2(0, -20.0))
	assert_almost_eq(rad_to_deg(f.pitch), XoriaFreeFlight.LOOK_DOWN, 0.01)


func test_speed_steps_stay_in_the_list() -> void:
	var f := XoriaFreeFlight.new()
	f.change_speed(99)
	assert_eq(f.speed(), XoriaFreeFlight.SPEEDS[-1])
	f.change_speed(-99)
	assert_eq(f.speed(), XoriaFreeFlight.SPEEDS[0])


func test_starts_where_the_camera_was() -> void:
	var f := XoriaFreeFlight.new()
	var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-30.0), deg_to_rad(45.0), 0.0)),
		Vector3(3, 12, 20))
	f.start_at(xf)
	assert_almost_eq(f.position, Vector3(3, 12, 20), Vector3.ONE * 0.001)
	assert_almost_eq(rad_to_deg(f.pitch), -30.0, 0.01)
	assert_almost_eq(rad_to_deg(f.yaw), 45.0, 0.01)
	assert_true(f.basis().is_equal_approx(xf.basis), "same view, no jump")


func test_the_rig_hands_the_camera_to_the_drone_and_back() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	rig.view_land(4, true)
	var before := rig.camera.global_transform
	rig.start_free()
	assert_true(rig.is_free())
	assert_true(rig.camera.global_transform.origin.is_equal_approx(before.origin), "starts in place")
	assert_true(rig.camera.global_transform.basis.is_equal_approx(before.basis), "looking the same way")
	assert_gt(rig.free.ceiling, 30.0, "high enough to see the whole board")
	rig.free_move = Vector3(0, 0, 1)
	for i in 60:
		rig.advance_free(1.0 / 60.0)
	assert_false(rig.camera.global_transform.origin.is_equal_approx(before.origin), "flies")
	rig.view_title()
	assert_false(rig.is_free(), "back to the title view")
	# From far outside (the title's long lens), the drone starts inside its limits.
	rig.start_free()
	var p := rig.free.position
	assert_lte(absf(p.x), rig.free.edge)
	assert_lte(absf(p.z), rig.free.edge)
	assert_lte(p.y, rig.free.ceiling)


# --- Past the rim and down beside the cliffs ----------------------------------

## A drone over the real island, at a spot this far out in a direction
## (degrees from east, turning south), facing the middle.
func beside(angle: float, out: float, height: float) -> XoriaFreeFlight:
	var f := XoriaFreeFlight.new()
	f.rim = load(XoriaRimShape.BAKED) as XoriaRimShape
	var t := XoriaTerrainHeights.new()
	t.load_baked(XoriaWorld.BAKED_TERRAIN)
	f.terrain = t
	f.edge = 42.0
	var a := deg_to_rad(angle)
	f.position = Vector3(cos(a) * out, height, sin(a) * out)
	f.yaw = atan2(f.position.x, f.position.z)
	return f


## How far the drone is inside the rock or the ground, in metres (0: clear).
func inside(f: XoriaFreeFlight) -> float:
	var p := f.position
	var r := Vector2(p.x, p.z).length()
	if p.y < 0.0:
		return maxf(0.0, f.rim.rock_at(p.x, p.z, p.y) - r)
	if f.past_rim(p.x, p.z, 0.0):
		return 0.0
	return maxf(0.0, f.floor_at(p.x, p.z) - XoriaFreeFlight.FLOOR - p.y)


func test_flies_out_past_the_rim_and_down_beside_the_cliffs() -> void:
	for angle in range(0, 360, 15):
		var f := beside(angle, 20.0, 12.0)
		f.yaw += PI
		fly(f, 4.0, Vector3(0, 0, 1))
		assert_true(f.past_rim(f.position.x, f.position.z), "out over the edge at %d" % angle)
		fly(f, 12.0, Vector3(0, -1, 0))
		assert_lt(f.position.y, XoriaRimShape.LOWEST + XoriaFreeFlight.SOFT_BAND, "down at %d" % angle)
		assert_gte(f.position.y, XoriaRimShape.LOWEST)
		assert_lt(absf(f.velocity.y), 0.6, "eases to a stop there")


func test_stops_softly_in_front_of_the_rock() -> void:
	for angle in range(0, 360, 10):
		for height: float in [-3.5, -7.0, -13.0]:
			var f := beside(angle, 40.0, height)
			f.speed_index = 3
			var worst := 0.0
			var last := f.position
			var jump := 0.0
			for i in 60 * 6:
				f.step(1.0 / 60.0, Vector3(0, 0, 1))
				worst = maxf(worst, inside(f))
				jump = maxf(jump, f.position.distance_to(last))
				last = f.position
			assert_almost_eq(worst, 0.0, 0.001, "never in the rock at %d, %.1f" % [angle, height])
			assert_lt(f.rock_gap(f.position), XoriaFreeFlight.ROCK_BAND, "right up to it at %d" % angle)
			assert_lt(f.velocity.length(), 1.0, "at rest")
			assert_lt(jump, f.speed() / 60.0 + 0.15, "no jumps at %d, %.1f" % [angle, height])


func test_rises_round_an_overhang_and_back_over_the_edge() -> void:
	for angle in range(0, 360, 10):
		var f := beside(angle, 40.0, -14.0)
		fly(f, 8.0, Vector3(0, 0, 1))
		var worst := 0.0
		var jump := 0.0
		var last := f.position
		for i in 60 * 14:
			# Straight up beside the rock, then in over the land.
			f.step(1.0 / 60.0, Vector3(0, 1, 0) if f.position.y < 1.0 else Vector3(0, 0, 1))
			worst = maxf(worst, inside(f))
			jump = maxf(jump, f.position.distance_to(last))
			last = f.position
		assert_almost_eq(worst, 0.0, 0.001, "never in the rock at %d" % angle)
		assert_lt(jump, 0.35, "a glide at %d" % angle)
		assert_gt(f.position.y, 0.3)
		assert_lt(Vector2(f.position.x, f.position.z).length(), 26.0, "back over the land at %d" % angle)


func test_flying_at_the_rim_from_just_below_lifts_over_it() -> void:
	for angle in range(0, 360, 30):
		var f := beside(angle, 36.0, -1.2)
		fly(f, 10.0, Vector3(0, 0, 1))
		assert_gt(f.position.y, 0.3, "up at %d" % angle)
		assert_lt(Vector2(f.position.x, f.position.z).length(), 29.0, "over the edge at %d" % angle)


## A drag, a pinch or a twist moves the drone at once; even a long one must
## not carry it through the rock.
func test_a_long_drag_beside_the_cliffs_stays_outside() -> void:
	for angle in range(0, 360, 15):
		var f := beside(angle, 34.0, -6.0)
		f.move_to(-f.position + Vector3.DOWN * 10.0)
		assert_almost_eq(inside(f), 0.0, 0.001, "at %d" % angle)
		assert_lt(f.position.y, 0.0, "still below, at %d" % angle)
		assert_gt(f.distance_to_island(-f.basis().z, 40.0), 0.0)


func test_drifting_during_a_turn_never_leaves_the_board() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	rig.view_land(4, true)
	rig.drift_zoom(1.0)
	assert_true(rig.drifting)
	assert_null(rig.free.rim, "only Explore goes past the rim")
	rig.start_free()
	assert_not_null(rig.free.rim)
	# Beside the cliffs the gestures work on the rock in front of the drone.
	rig.free.position = Vector3(0, -6, 40)
	rig.free.yaw = 0.0
	rig.free.pitch = 0.0
	var d := rig.free_ground_distance(Vector3(0, 0, -1))
	assert_between(d, 9.0, 25.0, "how far the rock is")
	rig.free_zoom_at(2.0)
	assert_lt(rig.free.position.z, 36.0, "closer to it")
	assert_almost_eq(rig.free.position.y, -6.0, 0.5)
