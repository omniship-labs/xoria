extends GutTest
## Every mark and its effects are drawn once behind the launch screen, so the
## first one placed on a land does not stutter (issue #71).

const R = preload("res://core/rules.gd")


func _launched() -> Node:
	XoriaMarkRehearsal.kept.clear()
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_mark_rehearsal.cfg"
	add_child_autofree(main)
	await wait_until(func() -> bool: return main.boot_cover == null, 10)
	return main


func _nodes(main: Node) -> int:
	return main.world.effects.get_child_count() \
		+ main.world.lands.find_children("*", "", true, false).size()


func test_every_mark_is_in_memory_before_the_title() -> void:
	await _launched()
	for land in 9:
		assert_true(XoriaLandArt.marks_ready(land), "land %d" % land)


func test_nothing_of_it_is_left_in_the_world() -> void:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	add_child_autofree(main)
	XoriaMarkRehearsal.kept.clear()
	await wait_until(func() -> bool: return main.boot_cover == null, 10)
	await wait_process_frames(2)
	var before := _nodes(main)
	var rehearsal := XoriaMarkRehearsal.new()
	rehearsal.start(main.world, main.rig.camera)
	assert_gt(_nodes(main), before)
	rehearsal.free()
	await wait_process_frames(2)
	assert_eq(_nodes(main), before)


## The whole world is drawn for it, small things and far ones too, and goes back
## to how it was.
func test_the_lands_are_drawn_in_full_and_put_back() -> void:
	var main := await _launched()
	var parts: Array[Node] = main.world.find_children("*", "GeometryInstance3D", true, false)
	var state := func() -> Array: return parts.map(func(g: GeometryInstance3D) -> Array:
		return [g.visibility_range_end, g.extra_cull_margin, (g as GPUParticles3D).emitting if XoriaLandWeather.is_weather(g) else true])
	var before: Array = state.call()
	var scale := get_viewport().scaling_3d_scale
	assert_true(before.any(func(s: Array) -> bool: return s[0] > 0.0), "some props are ranged")
	assert_true(before.any(func(s: Array) -> bool: return not s[2]), "some weather waits")
	var rehearsal := XoriaMarkRehearsal.new()
	rehearsal.start(main.world, main.rig.camera)
	for s: Array in state.call():
		if s[0] != 0.0 or s[1] != XoriaMarkRehearsal.ANYWHERE or not s[2]:
			fail_test("left out: %s" % [s])
			break
	rehearsal.free()
	assert_eq(state.call(), before)
	assert_eq(get_viewport().scaling_3d_scale, scale)


## Particles seen in one frame are first moved in the next, so one is too few.
func test_particles_get_to_move() -> void:
	assert_gt(XoriaMarkRehearsal.FRAMES, 1)


## The looks a driver has prepared go with the last material that uses them,
## so each kind a placed mark needs has to be among those kept.
func test_what_a_mark_needs_is_kept() -> void:
	var main := await _launched()
	assert_true(XoriaMarkRehearsal.is_done())
	var kept := {}
	for material in XoriaMarkRehearsal.kept:
		kept[_kind(material)] = true
	for land in 9:
		var mark: Node3D = main.play_view.marks.place(R.move_of(land, 4), R.CROSS, true)
		XoriaMarks.ring_of_light(mark)
		var thrown: Array[Node] = main.world.rehearse_reactions(land, Vector3.ZERO)
		var nodes := mark.find_children("*", "GeometryInstance3D", true, false)
		nodes.append_array(thrown)
		for node: Node in nodes:
			for material in XoriaMarkRehearsal.materials_of(node):
				assert_true(kept.has(_kind(material)), "land %d, %s" % [land, node.name])
		for node in thrown:
			node.free()


## The part of a material that decides its shader.
static func _kind(material: Material) -> Array:
	var out := [material.get_class()]
	if material is ShaderMaterial:
		return out + [material.shader]
	for p in material.get_property_list():
		if p.type in [TYPE_BOOL, TYPE_INT] and p.usage & PROPERTY_USAGE_STORAGE and p.name != "render_priority":
			out.append([p.name, material.get(p.name)])
		elif p.type == TYPE_OBJECT and p.usage & PROPERTY_USAGE_STORAGE and p.name.contains("texture"):
			out.append([p.name, material.get(p.name) != null])
	return out


func test_the_lights_of_a_won_land_are_rehearsed() -> void:
	var lights := XoriaLandResults.rehearse_lights()
	assert_eq(lights.size(), 3)
	assert_true(lights.any(func(l: MeshInstance3D) -> bool:
		return (l.material_override as StandardMaterial3D).no_depth_test), "the line that wins the game")
	for light in lights:
		light.free()
