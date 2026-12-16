extends GutTest
## Each land's own night lights: lanterns and fireflies that come on at night.


class FakeWorld extends Node3D:
	var night := false


func test_lands_with_a_look_get_lights_and_others_none() -> void:
	assert_not_null(XoriaLandNight.make("pine_wood"))
	assert_null(XoriaLandNight.make("standing_stones"), "has a night of its own")
	assert_null(XoriaLandNight.make("no_such_land"))


func test_every_look_names_a_real_land() -> void:
	var keys: Array = XoriaLandArt.LANDS.values()
	for key in XoriaLandNight.LOOKS:
		assert_has(keys, key)


func test_lights_stay_on_the_land() -> void:
	for key in XoriaLandNight.LOOKS:
		for l in XoriaLandNight.LOOKS[key].get("lanterns", []):
			var p: Vector3 = l[0]
			assert_true(absf(p.x) <= 6.0 and absf(p.z) <= 6.0, "%s lantern at %s" % [key, p])


func test_lights_follow_the_night_and_fade() -> void:
	var world := FakeWorld.new()
	world.night = true
	add_child_autofree(world)
	var lights := XoriaLandNight.make("pine_wood")
	world.add_child(lights)
	assert_eq(lights.lit, 1.0, "a land made at night starts lit")
	var lamp := lights.find_children("*", "OmniLight3D", true, false)[0] as OmniLight3D
	assert_gt(lamp.light_energy, 1.0)
	world.night = false
	lights._age = 2.0
	lights._process(1.0)
	assert_between(lights.lit, 0.1, 0.9, "dawn fades the lights out over a few seconds")
	lights._process(10.0)
	assert_eq(lights.lit, 0.0)
	assert_false(lamp.visible, "off by day")
	var flies := lights.get_node("sparkles_0") as GPUParticles3D
	assert_false(flies.emitting, "no fireflies by day")
