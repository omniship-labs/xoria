extends GutTest
## The launch prepares the world's shaders a few at a time, so iOS never finds
## the app standing still when it asks it to close (game/shader_prep.gd).

var now := 0
var done := false


func _prep() -> XoriaShaderPrep:
	now = 0
	done = false
	var prep := XoriaShaderPrep.new()
	prep.clock = func() -> int: return now
	prep.threads_done = func() -> bool: return done
	return prep


## A world of boxes that each look different, then two that look like the first.
func _world(looks: int) -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	for i in looks + 2:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.material_override = StandardMaterial3D.new() if i < looks \
			else (world.get_child(0) as MeshInstance3D).material_override
		box.layers = 1 + (i % 2)
		world.add_child(box)
	return world


func _shown(world: Node3D) -> int:
	return world.get_children().filter(func(n: VisualInstance3D) -> bool: return n.layers != 0).size()


func test_nothing_shows_until_the_threads_are_done() -> void:
	var prep := _prep()
	var world := _world(6)
	prep.hide_all(world)
	for i in 5:
		assert_true(prep.step())
	assert_eq(_shown(world), 0)
	done = true
	prep.step()
	prep.step()
	assert_eq(_shown(world), XoriaShaderPrep.FIRST)
	prep.show_all()


func test_threads_that_never_finish_do_not_hold_the_launch_for_ever() -> void:
	var prep := _prep()
	var world := _world(1)
	prep.hide_all(world)
	now = XoriaShaderPrep.LONGEST_WAIT
	prep.step()
	assert_false(prep.step())
	assert_eq(_shown(world), 1)
	prep.show_all()


func test_slow_frames_show_less_and_quick_ones_more() -> void:
	var prep := _prep()
	var world := _world(40)
	prep.hide_all(world)
	done = true
	prep.step()
	prep.step()
	assert_eq(_shown(world), 4)
	now += XoriaShaderPrep.QUICK - 1
	prep.step()
	assert_eq(_shown(world), 12, "8 more")
	for more in [4, 2, 1, 1]:
		var before := _shown(world)
		now += XoriaShaderPrep.SLOW + 1
		prep.step()
		assert_eq(_shown(world) - before, more)
	prep.show_all()


func test_each_look_is_shown_once_and_everything_comes_back() -> void:
	var prep := _prep()
	var world := _world(3)
	var before := world.get_children().map(func(n: VisualInstance3D) -> int: return n.layers)
	prep.hide_all(world)
	done = true
	prep.step()
	assert_false(prep.step())
	assert_eq(_shown(world), 3, "the two that look the same can wait")
	prep.show_all()
	assert_eq(world.get_children().map(func(n: VisualInstance3D) -> int: return n.layers), before)


func test_what_goes_away_meanwhile_is_left_alone() -> void:
	var prep := _prep()
	var world := _world(3)
	prep.hide_all(world)
	world.get_child(0).free()
	done = true
	prep.step()
	prep.step()
	prep.show_all()
	assert_eq(_shown(world), 4)


func test_the_real_threads_get_to_the_end_of_their_work() -> void:
	var prep := XoriaShaderPrep.new()
	prep.hide_all(_world(1))
	assert_true(await wait_until(func() -> bool: return not prep.step(), 5))
	prep.show_all()


## The launch hands the night's particles their shaders one a frame; a world
## made any other way has them at once.
func test_night_particles_wait_for_the_launch() -> void:
	var world: XoriaWorld = (load("res://game/world/world.tscn") as PackedScene).instantiate()
	world.stir_later = true
	add_child_autofree(world)
	var sparkles := world.find_children("spark*", "GPUParticles3D", true, false)
	sparkles = sparkles.filter(func(p: Node) -> bool: return p.get_parent() is XoriaLandNight)
	assert_gt(sparkles.size(), 1)
	var still := func() -> int:
		return sparkles.filter(func(p: GPUParticles3D) -> bool: return p.process_material == null).size()
	assert_eq(still.call(), sparkles.size())
	assert_true(world.stir_next())
	assert_eq(still.call(), sparkles.size() - 1)
	while world.stir_next():
		pass
	assert_eq(still.call(), 0)
