extends GutTest
## The drone never flies through a villager or an animal (issue #570), between
## lands or in Explore: it rises over whoever stands in its way or walks into
## it, smoothly, and still lands on its play view.

const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")
const FRAME := 1.0 / 60.0
## The hardest the drone may be pushed up or down for them, in metres per
## second squared: about as hard as the land's own rises push it.
const SOFTEST := 30.0

var world: XoriaWorld
var rig: XoriaCameraRig
var villagers: XoriaVillagers
var animals: XoriaAnimals
var lowest_at := 0.5


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	rig.routes = XoriaFlightRoutes.new()
	add_child_autofree(rig)
	rig.set_process(false)
	villagers = XoriaVillagers.new()
	villagers.world = world
	villagers.memory_path = "user://test_drone_passers.json"
	world.board.add_child(villagers)
	villagers.set_process(false)
	villagers.populate()
	animals = XoriaAnimals.new()
	animals.world = world
	animals.villagers = villagers
	world.board.add_child(animals)
	animals.set_process(false)
	animals.populate()
	rig.passers.villagers = villagers
	rig.passers.animals = animals


func drone() -> Vector3:
	return world.board.global_transform.affine_inverse() * rig.camera.global_position


## Leaves only this villager in the picture.
func alone(who: int) -> void:
	for i in villagers.figures.size():
		villagers.figures[i].visible = i == who
	for fig in animals.figures:
		fig.visible = false


func stand(who: int, at: Vector3) -> void:
	villagers._shown[who] = at


## The ground the drone flies over, also where it is under a tree or a bridge.
func ground_under(at: Vector3) -> float:
	return world.room.at(at.x, at.z, at.y).x - XoriaDroneRoom.APART


## Where the flight from land 3 to land 5 is lowest over the ground, and when.
func lowest_spot() -> Vector3:
	var path := rig.flight_path(rig.land_pose(3), rig.land_pose(5))
	var least := INF
	var spot := Vector3.ZERO
	for i in range(80, 161):
		var at := path.frame(i / 240.0).origin
		var up := at.y - ground_under(at)
		if up < least:
			least = up
			spot = at
			lowest_at = i / 240.0
	return spot


## How far the drone is from the nearest of them: under 0 is inside someone.
func gap() -> float:
	var at := drone()
	var least := INF
	var bodies: Array[XoriaPassers.Body] = []
	for i in villagers.figures.size():
		if villagers.figures[i].visible:
			bodies.append(villagers.body(i))
	for i in animals.figures.size():
		if animals.figures[i].visible and not animals.figures[i].is_flock:
			bodies.append(animals.body(i))
	for b in bodies:
		var aside := Vector2(at.x - b.feet.x, at.z - b.feet.z).length() - b.wide - XoriaFreeFlight.BODY
		least = minf(least, maxf(aside, maxf(at.y - b.top, b.feet.y - at.y)))
	return least


func test_looking_out_for_everyone_is_cheap() -> void:
	var start := Time.get_ticks_usec()
	for k in 200:
		rig.passers.lift(Vector3(-8.0 + k * 0.08, 0.8, 0.0), Vector3(5, 0, 0))
	var each := (Time.get_ticks_usec() - start) / 200.0
	gut.p("%.0f microseconds a frame" % each)
	assert_lt(each, 2000.0)


func test_nobody_near_changes_nothing() -> void:
	alone(0)
	stand(0, Vector3(3, 0, 3))
	assert_eq(rig.passers.lift(Vector3(-8, 0.8, -8)), 0.0)
	assert_eq(rig.passers.lift(Vector3(3, 9, 3)), 0.0, "high over them")


func test_the_drone_rises_over_someone_in_the_way_of_a_flight() -> void:
	alone(0)
	var spot := lowest_spot()
	var feet := Vector3(spot.x, ground_under(spot), spot.z)
	stand(0, feet)
	assert_gt(villagers.body(0).top, spot.y, "the plain way goes through them")
	rig.view_land(3, true)
	rig.view_land(5)
	var least := INF
	var before := PackedFloat32Array()
	while rig.is_flying():
		rig.advance_flight(FRAME)
		least = minf(least, gap())
		before.append(rig._lifted)
	assert_gt(least, 0.3, "clear of them")
	assert_eq(before[0], 0.0)
	assert_lt(hardest(before), SOFTEST, "no jolt")
	var pose := rig.land_pose(5)
	assert_almost_eq(drone(), XoriaFlightPath.M.pose_position(pose["target"], pose["distance"], pose["pitch"]),
		Vector3.ONE * 0.001, "and lands on its play view")


## The strongest push in a row of heights, one a frame.
func hardest(heights: PackedFloat32Array) -> float:
	var most := 0.0
	for i in range(2, heights.size()):
		most = maxf(most, absf(heights[i] - 2.0 * heights[i - 1] + heights[i - 2]) / (FRAME * FRAME))
	return most


func test_the_drone_rises_over_someone_who_walks_into_a_flight() -> void:
	alone(0)
	var spot := lowest_spot()
	var feet := Vector3(spot.x, ground_under(spot), spot.z)
	rig.view_land(3, true)
	rig.view_land(5)
	var least := INF
	var lifts := PackedFloat32Array()
	while rig.is_flying():
		# They cross its way from the south at a run, and meet it in the middle.
		stand(0, feet + Vector3(0, 0, (lowest_at - rig._flight_t) * rig._flight_len * 1.6))
		rig.advance_flight(FRAME)
		least = minf(least, gap())
		lifts.append(rig._lifted)
	assert_gt(least, 0.3)
	assert_gt(Array(lifts).max(), 0.3, "it had to rise")
	assert_lt(hardest(lifts), SOFTEST)


func test_explore_rises_over_people_at_every_speed() -> void:
	alone(0)
	stand(0, Vector3(0.0, world.terrain.height_at(0.0, 20.0), 20.0))
	for speed in XoriaFreeFlight.SPEEDS.size():
		rig.start_free()
		rig.free.position = Vector3(0, 0.5, 30)
		rig.free.yaw = 0.0
		rig.free.pitch = 0.0
		rig.free.velocity = Vector3.ZERO
		rig.free.speed_index = speed
		rig.free_move = Vector3(0, 0, 1)
		var least := INF
		var lifts := PackedFloat32Array()
		for k in 1200:
			rig.advance_free(FRAME)
			least = minf(least, gap())
			lifts.append(rig._lifted)
			if rig.free.position.z < 12.0:
				break
		assert_lt(rig.free.position.z, 19.0, "it got past")
		assert_gt(least, 0.25, "speed %d" % speed)
		assert_lt(hardest(lifts), SOFTEST * 1.5, "speed %d" % speed)


func test_explore_makes_room_for_someone_who_walks_up_to_a_hovering_drone() -> void:
	alone(0)
	rig.start_free()
	rig.free.position = Vector3(0, 0.5, 21)
	var least := INF
	var lifts := PackedFloat32Array()
	for k in 480:
		stand(0, Vector3(0, 0, 25.0 - k * FRAME))
		rig.advance_free(FRAME)
		least = minf(least, gap())
		lifts.append(rig._lifted)
	assert_gt(least, 0.25)
	assert_lt(hardest(lifts), SOFTEST)
	assert_eq(lifts[-1], 0.0, "and sinks back once they are gone")


func test_a_skip_and_a_new_flight_start_from_where_the_drone_is() -> void:
	alone(0)
	var spot := lowest_spot()
	stand(0, Vector3(spot.x, ground_under(spot), spot.z))
	rig.view_land(3, true)
	rig.view_land(5)
	while rig._flight_t < lowest_at:
		rig.advance_flight(FRAME)
	var was := drone()
	assert_gt(rig._lifted, 0.2)
	rig.skip_flight()
	rig.advance_flight(0.0001)
	assert_almost_eq(drone(), was, Vector3.ONE * 0.05, "a skip")
	rig.start_free()
	assert_almost_eq(drone(), was, Vector3.ONE * 0.1, "or taking over the drone")


## Everyone about their day, and the drone on its way through them.
func test_flights_through_the_living_lands_touch_nobody() -> void:
	for pair: Array in [[0, 1], [4, 7], [8, 3], [5, 6], [2, 4]]:
		rig.view_land(pair[0], true)
		rig.view_land(pair[1])
		var least := INF
		while rig.is_flying():
			villagers.advance(FRAME)
			animals.advance(FRAME)
			rig.advance_flight(FRAME)
			least = minf(least, gap())
		assert_gt(least, 0.15, "%d to %d" % pair)
