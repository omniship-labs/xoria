extends GutTest
## The water moves with what moves in it (XoriaWaterWaves). The waves themselves
## are worked out on the graphics chip, so here is what pushes them.

const WORLD := preload("res://game/world/world.tscn")
const RIG := preload("res://game/camera/camera_rig.tscn")
const DELTA := 1.0 / 60.0

var _waves: XoriaWaterWaves
var _rig: XoriaCameraRig


func before_each() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	_rig = RIG.instantiate()
	_rig.world = world
	add_child_autofree(_rig)
	_rig.set_process(false)
	var villagers := XoriaVillagers.new()
	villagers.memory_path = "user://test_waves.json"
	villagers.world = world
	world.board.add_child(villagers)
	villagers.populate(0)
	_waves = XoriaWaterWaves.new()
	_waves.world = world
	_waves.rig = _rig
	_waves.villagers = villagers
	add_child_autofree(_waves)
	_waves.set_process(false)


## A spot on the village green's river, and one on the sea.
func _wet(land: int) -> Vector3:
	var map := _waves.villagers.walk
	for cell in map.waters.size():
		var p := map.middle(cell)
		if map.waters[cell] != 0 and XoriaWalkMap.land_at(p) == land:
			return Vector3(p.x, _waves.surface_at(p), p.y)
	return Vector3.INF


func _look_from(at: Vector3) -> void:
	_rig.camera.look_at_from_position(at, at + Vector3(0.5, -1, 0.5))


func test_the_drone_ruffles_water_it_flies_low_over_and_only_that() -> void:
	for land in [4, 5]:
		var wet := _wet(land)
		_look_from(wet + Vector3.UP * 0.6)
		_waves.advance(DELTA)
		assert_gt(_waves.pushes.size(), 0, "low over land %d's water" % land)
		_look_from(wet + Vector3.UP * 5.0)
		_waves.advance(DELTA)
		assert_eq(_waves.pushes.size(), 0, "too high to blow on it")
	_look_from(Vector3(0, 0.6, 0))
	_waves.advance(DELTA)
	assert_true(is_nan(_waves.surface_at(Vector2.ZERO)), "no water in the middle field")
	assert_eq(_waves.pushes.size(), 0, "nothing to push over dry ground")


func test_a_swimmer_leaves_a_wake_and_one_far_under_none() -> void:
	var wet := _wet(5)
	_look_from(wet + Vector3.UP * 5.0)
	_waves.advance(DELTA)
	_waves._body("one", wet, 0.15, 0.1, 0.4)
	assert_eq(_waves.pushes.size(), 0, "no splash from only being there")
	_waves._body("one", wet + Vector3(0.05, 0, 0), 0.15, 0.1, 0.4)
	assert_eq(_waves.pushes.size(), 2)
	assert_lt(_waves.pushes[0].w, 0.0, "the water falls back in behind it")
	assert_gt(_waves.pushes[1].w, 0.0, "and is pushed up where it is now")
	assert_almost_eq(_waves.pushes[0].w + _waves.pushes[1].w, 0.0, 0.05, "none is made or lost")
	_waves.pushes.clear()
	_waves._body("deep", wet + Vector3.DOWN * 2.0, 0.15, 0.1, 0.4)
	_waves._body("deep", wet + Vector3(0.05, -2.0, 0), 0.15, 0.1, 0.4)
	assert_eq(_waves.pushes.size(), 0)


func test_it_rests_when_nothing_stirs_or_the_camera_is_high() -> void:
	var wet := _wet(4)
	_look_from(wet + Vector3.UP * 0.6)
	_waves.advance(DELTA)
	assert_gt(_waves.stirring, 0.0)
	_look_from(wet + Vector3.UP * 30.0)
	_waves.advance(DELTA)
	assert_eq(_waves.stirring, 0.0, "the whole board's view costs nothing")
	_look_from(wet + Vector3.UP * 0.6)
	_waves.reduced_motion = true
	_waves.advance(DELTA)
	assert_eq(_waves.stirring, 0.0, "still water with reduced motion")


func test_the_square_moves_in_whole_cells_and_stays_ahead() -> void:
	var eye := Transform3D(Basis(), Vector3(3.013, 1.0, 2.0))
	var corner := XoriaWaterWaves.corner_for(eye)
	var middle := (Vector2(corner) + Vector2.ONE * XoriaWaterWaves.CELLS * 0.5) * XoriaWaterWaves.CELL
	assert_almost_eq(middle.x, 3.013, XoriaWaterWaves.CELL)
	assert_lt(middle.y, 2.0, "ahead of it, to the north")
	assert_gt(middle.y, 2.0 - XoriaWaterWaves.SIDE * 0.5, "with room behind the camera too")


func test_every_water_shows_the_waves_and_reads_no_depth() -> void:
	for file in ["still_water", "sea_water", "surf"]:
		var code := (load("res://assets/art/%s.gdshader" % file) as Shader).code
		assert_true(code.contains("water_waves.gdshaderinc"), file)
		assert_false(code.contains("hint_depth_texture"), file)
	_look_from(_wet(4) + Vector3.UP * 0.6)
	_waves.advance(DELTA)
	var river := (_waves.world.lands.get_node("Land4").find_child("water", true, false) as MeshInstance3D)
	assert_not_null((river.get_active_material(0) as ShaderMaterial).get_shader_parameter("waves_picture"))
	assert_gt(_waves._falls.size(), 1, "falls that land in water beat on it")


## The finest wave, every other cell up and down, is the first to run away when
## a step is too long. It must die down even on a device that can't keep up.
func test_the_finest_waves_die_down_at_the_longest_step() -> void:
	var look := load("res://game/world/water_waves.gdshader") as Shader
	var pace := look.code.get_slice("uniform float pace = ", 1).to_float()
	assert_gt(pace, 0.5)
	var pull := 8.0 * pace * pace / (XoriaWaterWaves.CELL * XoriaWaterWaves.CELL)
	var height := 0.01
	var rising := 0.0
	var dt := XoriaWaterWaves.LONGEST
	for i in 400:
		rising = (rising - pull * height * dt - 8.0 * 0.02 * rising) * exp(-0.7 * dt)
		height += rising * dt
	assert_lt(absf(height), 0.001)
