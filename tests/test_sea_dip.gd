extends GutTest
## The first flight of a game that crosses the pirate cove dips under the water
## for a moment (XoriaFlightDive, XoriaSeaRoom, XoriaUnderWater).

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
const FRAME := 1.0 / 60.0

var world: XoriaWorld
var rig: XoriaCameraRig
var _was := Vector2i.ZERO


func before_each() -> void:
	_was = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)


func after_each() -> void:
	get_tree().root.size = _was


func _dive(from: int, to: int) -> XoriaFlightPath:
	return rig.flight_path(rig.land_pose(from), rig.land_pose(to), world.sea)


## Solid, water aside: how far the drone is from it under the surface.
func _gap(at: Vector3) -> float:
	var here := world.sea.at(at.x, at.z)
	return minf(at.y - here.x, here.y - at.y)


func test_flights_across_the_bay_can_dip_and_stay_clear() -> void:
	var dives := 0
	var seconds_under := INF
	for from in 9:
		for to in 9:
			if from == to:
				continue
			var path := _dive(from, to)
			if path == null:
				continue
			dives += 1
			var seconds := rig.flight_length(rig.land_pose(from), rig.land_pose(to)) + XoriaFlightDive.SECONDS
			seconds_under = minf(seconds_under, (path.under.y - path.under.x) * seconds)
			var worst := INF
			var rough := 0.0
			var turning := 0.0
			var frames := roundi(seconds * 60.0)
			var xfs: Array[Transform3D] = []
			for i in frames + 1:
				xfs.append(path.frame(float(i) / frames))
				var at := xfs[i].origin
				if at.y < XoriaSeaRoom.SURFACE:
					worst = minf(worst, _gap(at))
				if i > 1:
					rough = maxf(rough, (at - 2.0 * xfs[i - 1].origin + xfs[i - 2].origin).length() * 3600.0)
					var one := xfs[i - 2].basis.get_rotation_quaternion().angle_to(xfs[i - 1].basis.get_rotation_quaternion())
					var two := xfs[i - 1].basis.get_rotation_quaternion().angle_to(xfs[i].basis.get_rotation_quaternion())
					turning = maxf(turning, absf(two - one) * 3600.0)
			# What the sea's room holds has the drone's own size kept free already.
			assert_gt(worst, -0.05, "%d to %d keeps off the rafts and the floor" % [from, to])
			assert_lt(rough, 80.0, "%d to %d has no jolt" % [from, to])
			assert_lt(turning, 20.0, "%d to %d turns smoothly" % [from, to])
	assert_gt(dives, 8, "flights that can dip")
	assert_gt(seconds_under, 1.4, "long enough to see something")


func test_it_dips_on_every_shape_of_screen() -> void:
	for size: Vector2i in [Vector2i(390, 844), Vector2i(1024, 768), Vector2i(768, 1024)]:
		get_tree().root.size = size
		assert_not_null(_dive(0, 2), "on %s" % size)


func test_it_starts_and_ends_on_the_play_views() -> void:
	var path := _dive(1, 5)
	assert_not_null(path)
	var usual := rig.flight_path(rig.land_pose(1), rig.land_pose(5))
	for t: float in [0.0, 1.0]:
		assert_lt(path.frame(t).origin.distance_to(usual.frame(t).origin), 0.001)
		assert_lt(path.frame(t).basis.get_rotation_quaternion().angle_to(usual.frame(t).basis.get_rotation_quaternion()), 0.01)
	assert_eq(usual.under, Vector2.ZERO)


func test_flights_elsewhere_never_dip() -> void:
	for pair: Array in [[0, 3], [3, 6], [4, 7], [0, 1]]:
		assert_null(_dive(pair[0], pair[1]))


func test_only_the_first_flight_of_a_game_that_can() -> void:
	watch_signals(rig)
	rig.view_land(0, true)
	rig.dip_next = true
	rig.view_land(3)
	assert_false(rig.is_dipping(), "nowhere near the sea")
	rig.advance_flight(100.0)
	rig.view_land(1, true)
	rig.view_land(5)
	assert_true(rig.is_dipping())
	assert_false(rig.dip_next)
	assert_signal_emit_count(rig, "dives", 1)
	rig.advance_flight(100.0)
	rig.view_land(1, true)
	rig.view_land(5)
	assert_false(rig.is_dipping(), "the second one doesn't")


func test_none_with_reduced_motion_or_without_flights() -> void:
	rig.view_land(1, true)
	rig.dip_next = true
	rig.reduced_motion = true
	rig.view_land(5)
	assert_false(rig.is_dipping())
	assert_eq(rig.depth(), 0.0)


func test_a_route_drawn_by_hand_is_flown_as_drawn() -> void:
	var drawn := XoriaFlightPath.build(rig.land_pose(1), rig.land_pose(5),
		PackedVector3Array([Vector3(5, 0, 3)]), world.terrain, 0.8, 0.35, 0.25, 5.0, 8.0,
		180.0, -7.0, 0.0, 0.15, -50.0, 0.8, 0.4, 50.0, 1.7, PackedVector3Array(),
		PackedVector2Array(), PackedVector3Array(), world.sea)
	assert_null(drawn)


func _under_water() -> XoriaUnderWater:
	var look := XoriaUnderWater.new()
	look.world = world
	look.rig = rig
	world.board.add_child(look)
	look.set_process(false)
	return look


func _fly(look: XoriaUnderWater, until: Callable) -> void:
	for i in 1200:
		rig.advance_flight(FRAME)
		look.advance(FRAME)
		if until.call():
			return
	fail_test("never got there")


func test_the_water_closes_over_it_and_opens_again() -> void:
	var look := _under_water()
	var env := world.atmosphere.env
	var haze := env.fog_light_color
	var effects := AudioServer.get_bus_effect_count(0)
	rig.view_land(1, true)
	look.advance(FRAME)
	assert_false(look.visible, "nothing to draw in play")
	rig.dip_next = true
	rig.view_land(5)
	_fly(look, func() -> bool: return rig.depth() > 0.4)
	assert_true(look.under)
	assert_true(look.visible)
	assert_ne(env.fog_light_color, haze)
	assert_lt(env.fog_depth_end, 20.0, "the water hides what is far")
	assert_eq(AudioServer.get_bus_effect_count(0), effects + 1, "muffled")
	_fly(look, func() -> bool: return not look.under)
	assert_eq(env.fog_light_color, haze, "the air's own colour again")
	_fly(look, func() -> bool: return not rig.is_flying())
	for i in 120:
		look.advance(FRAME)
	assert_eq(AudioServer.get_bus_effect_count(0), effects, "nothing left on the sound")


func test_a_skip_under_water_fades() -> void:
	var look := _under_water()
	rig.view_land(1, true)
	rig.dip_next = true
	rig.view_land(5)
	_fly(look, func() -> bool: return rig.depth() > 0.3)
	rig.skip_flight()
	assert_true(rig._fade != null and rig._fade.is_valid(), "no cut up through a raft")
	await rig.arrived
	look.advance(FRAME)
	assert_false(look.under)
	assert_eq(rig._pose_land, 5)
	await get_tree().process_frame  # out of the rig's own signal


func test_swimmers_make_way() -> void:
	var villagers := XoriaVillagers.new()
	villagers.memory_path = "user://test_dip.json"
	villagers.world = world
	world.board.add_child(villagers)
	villagers.populate(0)
	villagers.set_process(false)
	var animals := XoriaAnimals.new()
	animals.world = world
	animals.villagers = villagers
	world.board.add_child(animals)
	animals.populate()
	animals.set_process(false)
	rig.passers.animals = animals
	rig.dives.connect(animals.make_way)
	for pair: Array in [[1, 5], [0, 2]]:
		rig.view_land(pair[0], true)
		rig.dip_next = true
		rig.view_land(pair[1])
		if not rig.is_dipping():
			fail_test("%d to %d should dip" % pair)
			return
		var nearest := INF
		for frame in 900:
			if not rig.is_flying():
				break
			rig.advance_flight(FRAME)
			animals.advance(FRAME)
			if rig.depth() <= 0.0:
				continue
			var eye := rig._drone_at()
			for i in animals.figures.size():
				var fig := animals.figures[i]
				if fig.is_flock or animals.brains[i].land != 5 or fig.position.distance_to(eye) > 2.0:
					continue
				# Out of its body: the camera in the animal's own space.
				var box := fig.mesh.get_aabb()
				var local := fig.transform.affine_inverse() * eye
				nearest = minf(nearest, local.distance_to(local.clamp(box.position, box.end)))
		assert_gt(nearest, 0.1, "%d to %d stays out of the swimmers" % pair)
