extends GutTest
## Each land's weather runs only while the camera is down at that land, never
## in the zoomed-out view of the whole board.

const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")
const RIG := preload("res://game/camera/camera_rig.tscn")
const WORLD := preload("res://game/world/world.tscn")


func _rig() -> XoriaCameraRig:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	var rig: XoriaCameraRig = RIG.instantiate()
	rig.world = world
	add_child_autofree(rig)
	rig.set_process(false)
	return rig


func test_the_play_view_has_the_weather_of_its_land_only() -> void:
	var rig := _rig()
	for land in 9:
		rig.view_land(land, true)
		assert_eq(rig.weather_land(), land, "land %d" % land)


func test_the_whole_board_view_and_the_title_have_no_weather() -> void:
	var rig := _rig()
	rig.view_world(true)
	assert_eq(rig.weather_land(), -1, "whole board")
	rig.view_title()
	assert_eq(rig.weather_land(), -1, "title")


func test_the_world_starts_with_the_weather_still() -> void:
	var rig := _rig()
	rig._update_weather()
	for land in 9:
		for p in rig.world.weather.particles(land):
			assert_false(p.emitting, "%s waits for the camera" % p.name)
	rig.view_land(1, true)
	rig._update_weather()
	assert_eq(rig.world.weather.active, 1)


func test_the_drone_has_the_weather_of_the_land_it_is_low_over() -> void:
	var eye := G.land_center(2) + Vector3(0, 2.4, 3)
	assert_eq(XoriaLandWeather.land_near(eye, Vector3(0, 0, -1), 30.0), 2, "looking level")
	assert_eq(XoriaLandWeather.land_near(eye, Vector3(0, -0.4, -1).normalized(), 30.0), 2, "looking down")
	var high := Vector3(0, 60, 30)
	assert_eq(XoriaLandWeather.land_near(high, (Vector3.ZERO - high).normalized(), 20.0), -1, "up high")


func test_only_weather_particles_are_switched() -> void:
	var weather := XoriaLandWeather.new()
	var roots: Array[Node3D] = []
	for land in 9:
		if not XoriaLandArt.has(land):
			continue
		var root := XoriaLandArt.scene(land).instantiate() as Node3D
		add_child_autofree(root)
		roots.append(root)
		weather.add_land(land, root)
	var snow := weather.particles(1)
	var needles := weather.particles(0)
	assert_false(snow.is_empty(), "snowy ridge has snow")
	assert_false(needles.is_empty(), "pine wood has loose needles")
	assert_false(weather.particles(6).is_empty(), "blossom hills has petals")
	assert_false(weather.particles(3).is_empty(), "rust wastes has blowing dust")
	for p in snow + needles:
		assert_false(p.emitting, "%s waits for the camera" % p.name)
	weather.set_active(1)
	for p in snow:
		assert_true(p.emitting, "%s runs on snowy ridge" % p.name)
	for p in needles:
		assert_false(p.emitting, "%s stays still away from pine wood" % p.name)
	# Spray, mist, smoke and plumes are not weather.
	for root in roots:
		for p: GPUParticles3D in root.find_children("*", "GPUParticles3D", true, false):
			var name := String(p.name)
			if name.begins_with("spray") or name.contains("mist") or name.contains("smoke") \
					or name.begins_with("plume"):
				assert_false(XoriaLandWeather.is_weather(p), "%s is not weather" % name)
	weather.set_active(-1)
	for p in snow:
		assert_false(p.emitting, "%s stops when the camera leaves" % p.name)
