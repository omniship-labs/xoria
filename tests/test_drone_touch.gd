extends GutTest
## The drone touches the world as it flies low (issue #24). The bending itself
## is done on the graphics chip, so here is what it is told, and all the rest.

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
const FRAME := 1.0 / 60.0

var world: XoriaWorld
var rig: XoriaCameraRig
var animals: XoriaAnimals
var villagers: XoriaVillagers
var waves: XoriaWaterWaves
var touch: XoriaDroneTouch


func before_each() -> void:
	world = WORLD.instantiate()
	add_child_autofree(world)
	rig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	villagers = XoriaVillagers.new()
	villagers.memory_path = "user://test_touch.json"
	villagers.world = world
	world.board.add_child(villagers)
	villagers.populate(0)
	villagers.set_process(false)
	animals = XoriaAnimals.new()
	animals.world = world
	animals.villagers = villagers
	world.board.add_child(animals)
	animals.populate()
	animals.set_process(false)
	waves = XoriaWaterWaves.new()
	waves.world = world
	waves.rig = rig
	waves.villagers = villagers
	add_child_autofree(waves)
	waves.set_process(false)
	touch = XoriaDroneTouch.new()
	touch.world = world
	touch.rig = rig
	touch.waves = waves
	touch.animals = animals
	world.board.add_child(touch)
	touch.set_process(false)
	rig.start_free()


## Carries the drone from one spot to another at a pace (metres a second).
func rush(from: Vector3, to: Vector3, pace: float) -> void:
	var steps := maxi(1, ceili(from.distance_to(to) / pace / FRAME))
	for i in steps + 1:
		rig.camera.global_position = world.board.global_transform * from.lerp(to, float(i) / steps)
		touch.advance(FRAME)


func test_it_touches_things_low_down_only() -> void:
	rush(Vector3(-9, 0.6, -6), Vector3(-9, 0.6, -7), 2.0)
	assert_gt(touch.strength, 0.9, "low over the pine wood")
	rush(Vector3(-9, 14, -7), Vector3(-9, 14, -8), 2.0)
	assert_eq(touch.strength, 0.0, "high over it")


func test_the_play_view_touches_nothing() -> void:
	for land in 9:
		rig.view_land(land, true)
		touch.advance(FRAME)
		assert_eq(touch.strength, 0.0, "land %d" % land)


func test_it_blows_up_dust_over_land_and_spray_over_water() -> void:
	rush(Vector3(-9, 0.5, -6), Vector3(-9, 0.5, -7), 2.0)
	assert_true(touch._dust.emitting, "dust over land")
	assert_false(touch._spray.emitting)
	var wet := Vector2.INF
	var map := villagers.walk
	for cell in map.waters.size():
		var p := map.middle(cell)
		if map.waters[cell] != 0 and XoriaWalkMap.land_at(p) == 5 and not is_nan(waves.surface_at(p + Vector2(0.6, 0), 1)):
			wet = p
			break
	rush(Vector3(wet.x - 0.5, 0.5, wet.y), Vector3(wet.x + 0.1, 0.5, wet.y), 2.0)
	assert_true(touch._spray.emitting, "spray over the sea")
	assert_false(touch._dust.emitting)
	rush(Vector3(wet.x, 0.5, wet.y), Vector3(wet.x + 0.01, 0.5, wet.y), 0.02)
	assert_false(touch._spray.emitting, "none while it hovers")


func test_reduced_motion_keeps_the_bending_and_drops_the_rest() -> void:
	touch.reduced_motion = true
	rush(Vector3(-9, 0.5, -6), Vector3(-9, 0.5, -7), 2.0)
	assert_gt(touch.strength, 0.9)
	assert_false(touch._dust.emitting)
	var raft := world.fields.rest_pose(5 * 9).origin
	rush(raft + Vector3(-1, 0.6, 0), raft + Vector3(1, 0.6, 0), 4.0)
	assert_true(touch._tipping.is_empty(), "and the rafts only ride the swell")


func test_a_raft_tips_as_it_is_skimmed_and_settles_again() -> void:
	var mv := 5 * 9 + 4
	var raft := world.fields.rest_pose(mv).origin
	var plain := world.fields.pose(mv)
	var most := 0.0
	rush(raft + Vector3(-1.6, 0.6, 0.3), raft + Vector3(0.0, 0.6, 0.3), 4.0)
	most = world.fields.tips[mv].length()
	for i in 600:
		rig.camera.global_position = world.board.global_transform * Vector3(0, 30, 0)
		touch.advance(FRAME)
		most = maxf(most, world.fields.tips[mv].length())
		assert_almost_eq(world.fields.pose(mv).origin.distance_to(plain.origin), 0.0, 0.001, "about its middle")
	assert_between(most, 0.01, XoriaDroneTouch.TIPS + 0.001)
	assert_eq(world.fields.tips[mv], Vector2.ZERO)
	assert_true(world.fields.pose(mv).is_equal_approx(plain), "as it was")


func test_a_rushing_drone_startles_shy_animals_and_a_hovering_one_does_not() -> void:
	var who := -1
	for i in animals.brains.size():
		if animals._at_ease(i) and animals.brains[i].kind.get("temper") == XoriaAnimalKinds.Temper.SHY \
				and not animals._swims(animals.brains[i]):
			who = i
			break
	assert_gt(who, -1)
	var b := animals.brains[who]
	var spot := Vector3(b.position.x, world.terrain.height_at(b.position.x, b.position.y) + 0.6, b.position.y)
	rush(spot, spot + Vector3(0.05, 0, 0), 0.1)
	assert_false(touch._calm.has(who), "it only hovers")
	rush(spot + Vector3(-1.5, 0, 0), spot, 5.0)
	assert_true(touch._calm.has(who), "it rushes by")
	assert_true(b.hurry > 0.0 or b.act == XoriaAnimalGait.Act.START, "and the animal runs")


func test_it_costs_little() -> void:
	var start := Time.get_ticks_usec()
	rush(Vector3(-10, 0.6, 2), Vector3(10, 0.6, 2), 4.0)
	var each := (Time.get_ticks_usec() - start) / 300.0
	gut.p("%.0f microseconds a frame" % each)
	assert_lt(each, 1500.0)
