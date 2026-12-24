extends GutTest
## The sun casts shadows, except in a phone's browser, where building the
## shadow version of every material held the first frame back for seconds.

const WORLD := preload("res://game/world/world.tscn")


func _sun(shadows: bool) -> DirectionalLight3D:
	var world := WORLD.instantiate()
	world.sun_shadows = shadows
	add_child_autofree(world)
	return world.get_node("Sun") as DirectionalLight3D


func test_shadows_on_away_from_phone_browsers() -> void:
	var world := WORLD.instantiate()
	assert_true(world.sun_shadows, "this machine is no phone browser")
	world.free()
	assert_true(_sun(true).shadow_enabled)


func test_no_shadows_when_switched_off() -> void:
	assert_false(_sun(false).shadow_enabled)


func _casters(world: XoriaWorld) -> Dictionary:
	var out := {}
	for land in world.lands.get_children():
		for g: GeometryInstance3D in land.find_children("*", "GeometryInstance3D", true, false):
			if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				out["%s/%s" % [land.name, g.name]] = g
	return out


func test_a_phone_draws_fewer_shadows_but_keeps_the_tall_ones() -> void:
	var full: XoriaWorld = WORLD.instantiate()
	full.light_shadows = false
	add_child_autofree(full)
	var phone: XoriaWorld = WORLD.instantiate()
	phone.light_shadows = true
	phone.use_shadow_shapes = false  # tests/test_shadow_shapes.gd
	add_child_autofree(phone)
	assert_eq((full.get_node("Sun") as DirectionalLight3D).directional_shadow_mode,
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	assert_eq((phone.get_node("Sun") as DirectionalLight3D).directional_shadow_mode,
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	var all := _casters(full)
	var kept := _casters(phone)
	assert_lt(kept.size(), all.size())
	assert_true(kept.has("Land0/old_pine"), "a tall tree keeps its shadow")
	assert_true(all.has("Land4/vegetables"))
	assert_false(kept.has("Land4/vegetables"), "low crops lose theirs")
	for name: String in all:
		# Nodes the game names itself ("@...") differ from world to world.
		if not name.contains("@") and not kept.has(name) and all[name] is MeshInstance3D:
			var g: MeshInstance3D = all[name]
			assert_lt((g.global_transform * g.get_aabb()).size.y, XoriaPhoneTier.SHADOW_HEIGHT, name)


func test_a_phone_drops_the_shadows_high_over_the_board() -> void:
	assert_eq(XoriaPhoneTier.shadow_strength(27.5), 1.0, "over any one land")
	assert_eq(XoriaPhoneTier.shadow_strength(43.9), 0.0, "over the whole board")
	var world: XoriaWorld = WORLD.instantiate()
	world.light_shadows = true
	add_child_autofree(world)
	var sun := world.get_node("Sun") as DirectionalLight3D
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	for step: Array in [[20.0, true, 1.0], [36.5, true, 0.5], [80.0, false, 0.0], [20.0, true, 1.0]]:
		camera.position.y = step[0]
		world._process(0.0)
		assert_eq(sun.shadow_enabled, step[1], "at %d m" % step[0])
		assert_almost_eq(sun.shadow_opacity, step[2] as float, 0.001)
	sun.shadow_enabled = false
	world._process(0.0)
	assert_false(sun.shadow_enabled, "switched off by the performance check, it stays off")


func test_a_desktop_keeps_them_at_any_height() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	world.light_shadows = false
	add_child_autofree(world)
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	camera.position.y = 80.0
	world._process(0.0)
	assert_true((world.get_node("Sun") as DirectionalLight3D).shadow_enabled)
