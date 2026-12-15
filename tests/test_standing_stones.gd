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
