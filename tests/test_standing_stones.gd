extends GutTest
## The standing stones follow the game's day and night (decision, 15 Dec):
## asleep by day, awake by night, with the change running a few seconds.

const WORLD := preload("res://game/world/world.tscn")
const NIGHT := preload("res://assets/art/standing_stones_night.gd")


func _land(world: XoriaWorld) -> Node3D:
	return world.lands.get_node("Land8") as Node3D


func _keeper(world: XoriaWorld) -> Node:
	return _land(world).find_child("day_and_night", true, false)


func _run(node: Node, seconds: float) -> void:
	var steps := int(seconds * 10.0)
	for i in steps:
		node._process(0.1)


func test_the_land_has_its_day_and_night_keeper() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var keeper := _keeper(world)
	assert_not_null(keeper)
	assert_true(keeper.is_in_group(&"xoria_mark_reactor"), "it answers a landing mark")


func test_by_day_the_stones_sleep_and_by_night_they_wake() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var keeper := _keeper(world)
	world.set_night(false)
	_run(keeper, 2.0)  # the first light is taken at once
	assert_almost_eq(keeper.wake, 0.0, 0.001, "day at once")
	world.set_night(true)
	_run(keeper, 3.0)
	assert_between(keeper.wake, 0.1, 0.9, "the change runs over a few seconds")
	_run(keeper, NIGHT.CHANGE_SECONDS)
	assert_almost_eq(keeper.wake, 1.0, 0.001, "night")
	var stone := _land(world).find_child("stone_0", true, false) as MeshInstance3D
	assert_almost_eq(float(stone.get_instance_shader_parameter("wake")), 1.0, 0.001, "its runes are awake")


func test_the_stones_wake_one_after_another() -> void:
	# Halfway through, an early stone is further along than a late one.
	assert_gt(NIGHT.stagger(0.5, 0.0), NIGHT.stagger(0.5, 0.9))
	assert_eq(NIGHT.stagger(0.0, 0.5), 0.0)
	assert_eq(NIGHT.stagger(1.0, 1.0), 1.0)


## Witchier nights (MJ, 24 Dec): the rune circle, sparks, wisps and the ring's mist.
func _night_world() -> XoriaWorld:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	world.set_night(false)
	_run(_keeper(world), 2.0)  # the first light is taken at once
	return world


func test_the_rune_circle_lights_last() -> void:
	var world := _night_world()
	var keeper := _keeper(world)
	var ring := _land(world).find_child("rune_ring", true, false) as MeshInstance3D
	var stone := _land(world).find_child("stone_0", true, false) as MeshInstance3D
	assert_not_null(ring, "the land has its rune circle")
	assert_almost_eq(float(ring.get_instance_shader_parameter("wake")), 0.0, 0.001, "dark by day")
	world.set_night(true)
	_run(keeper, NIGHT.CHANGE_SECONDS * 0.7)
	assert_lt(float(ring.get_instance_shader_parameter("wake")), float(stone.get_instance_shader_parameter("wake")),
			"it waits for the stones")
	_run(keeper, NIGHT.CHANGE_SECONDS)
	assert_almost_eq(float(ring.get_instance_shader_parameter("wake")), 1.0, 0.001, "lit at night")


func test_sparks_lift_off_the_stones_as_they_wake() -> void:
	var world := _night_world()
	var keeper := _keeper(world)
	assert_eq(_count_sparks(keeper), 0, "none by day")
	world.set_night(true)
	_run(keeper, NIGHT.CHANGE_SECONDS * 0.5)
	assert_gt(_count_sparks(keeper), 0, "sparks rise as the first stones wake")


func _count_sparks(keeper: Node) -> int:
	var n := 0
	for child in keeper.get_children():
		if String(child.name).begins_with("sparks"):
			n += 1
	return n


func test_wisps_and_the_ring_mist_come_out_at_night() -> void:
	var world := _night_world()
	var keeper := _keeper(world)
	var wisps := _land(world).find_child("wisps", true, false) as GPUParticles3D
	var mist := _land(world).find_child("ring_mist", true, false) as GPUParticles3D
	assert_not_null(wisps)
	assert_not_null(mist)
	assert_false(wisps.emitting, "no wisps by day")
	assert_false(mist.emitting, "no mist in the ring by day")
	world.set_night(true)
	_run(keeper, NIGHT.CHANGE_SECONDS + 1.0)
	assert_true(wisps.emitting, "wisps at night")
	assert_true(mist.emitting, "mist in the ring at night")
	world.set_night(false)
	_run(keeper, NIGHT.CHANGE_SECONDS + 1.0)
	assert_false(wisps.emitting, "gone again by day")


func test_the_sparks_free_themselves() -> void:
	var world := _night_world()
	var keeper := _keeper(world)
	world.set_night(true)
	_run(keeper, NIGHT.CHANGE_SECONDS + 1.0)
	var sparks: Array[Node] = []
	for child in keeper.get_children():
		if String(child.name).begins_with("sparks"):
			sparks.append(child)
	assert_gt(sparks.size(), 0)
	Engine.time_scale = 10.0
	await wait_until(func() -> bool:
		return not sparks.any(func(b: Variant) -> bool: return is_instance_valid(b)), 30)
	Engine.time_scale = 1.0
	assert_eq(sparks.filter(func(b: Variant) -> bool: return is_instance_valid(b)).size(), 0, "no sparks left behind")


func test_the_telescope_stays_away_by_day_whatever_the_land_detail_does() -> void:
	var world := _night_world()
	var scope := _land(world).find_child("telescope", true, false) as Node3D
	assert_false(scope.visible, "put away by day")
	world.detail.enabled = true
	world.detail.set_active(-1)
	world.detail.set_active(8)
	assert_false(scope.visible, "the land detail does not bring it out")
