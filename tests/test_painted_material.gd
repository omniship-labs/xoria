extends GutTest
## The shared painted material and its light: a light ramp with cool shadows
## on every land (Technical design, The painted look).

const WORLD := preload("res://game/world/world.tscn")
const PAINTED := preload("res://assets/art/painted.gdshader")
const LIGHT_INCLUDE := "res://assets/art/painted_light.gdshaderinc"
## The lands' lit shaders: each takes the painted light. Water, mist, falls
## and the signals have their own look and stay as they are.
const LIT_SHADERS := ["bush_grow", "ground_wind", "heath_ground", "hut_door", "jungle_sway",
	"land_sway", "painted", "rope_swing", "snow_ground", "stone_runes"]


func _plain(colour := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.vertex_color_use_as_albedo = true
	m.resource_name = "plain"
	return m


func _box(material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.material = material
	var arrays := mesh.get_mesh_arrays()
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	array_mesh.surface_set_material(0, material)
	var mi := MeshInstance3D.new()
	mi.mesh = array_mesh
	return mi


func test_a_plain_lit_material_becomes_the_painted_one() -> void:
	var plain := _plain(Color(0.5, 0.4, 0.3))
	plain.albedo_texture = PlaceholderTexture2D.new()
	plain.uv1_scale = Vector3(2, 3, 1)
	var painted := XoriaPaintedMaterial.painted(plain) as ShaderMaterial
	assert_not_null(painted)
	assert_eq(painted.shader, PAINTED)
	assert_eq(painted.resource_name, "plain", "keeps its name for the land scripts")
	assert_true(painted.get_shader_parameter("textured"))
	assert_eq(painted.get_shader_parameter("albedo"), plain.albedo_texture)
	assert_eq(painted.get_shader_parameter("albedo_colour"), Color(0.5, 0.4, 0.3))
	assert_true(painted.get_shader_parameter("vertex_colour"))
	assert_eq(painted.get_shader_parameter("uv_scale"), Vector3(2, 3, 1))


func test_one_plain_material_gives_one_painted_one() -> void:
	var plain := _plain()
	assert_same(XoriaPaintedMaterial.painted(plain), XoriaPaintedMaterial.painted(plain),
		"meshes that shared a material still share one")


func test_a_cut_out_material_keeps_its_cut() -> void:
	var plain := _plain()
	plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	plain.alpha_scissor_threshold = 0.4
	var painted := XoriaPaintedMaterial.painted(plain) as ShaderMaterial
	assert_almost_eq(float(painted.get_shader_parameter("cut")), 0.4, 0.001)


func test_materials_it_cannot_draw_stay_as_they_are() -> void:
	var glowing := _plain()
	glowing.emission_enabled = true
	var see_through := _plain()
	see_through.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var unshaded := _plain()
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var two_sided := _plain()
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := _plain()
	metal.metallic = 1.0
	for m: Material in [glowing, see_through, unshaded, two_sided, metal]:
		assert_same(XoriaPaintedMaterial.painted(m), m)
	var shader := ShaderMaterial.new()
	assert_same(XoriaPaintedMaterial.painted(shader), shader)
	assert_null(XoriaPaintedMaterial.painted(null))


func test_apply_swaps_surfaces_and_overrides_under_a_node() -> void:
	var root := Node3D.new()
	var on_mesh := _box(_plain())
	var overridden := _box(_plain())
	var override := _plain()
	overridden.set_surface_override_material(0, override)
	var glowing := _plain()
	glowing.emission_enabled = true
	var kept := _box(glowing)
	var whole := _box(null)
	whole.material_override = _plain()
	root.add_child(on_mesh)
	root.add_child(overridden)
	root.add_child(kept)
	root.add_child(whole)
	XoriaPaintedMaterial.apply(root)
	assert_true(on_mesh.mesh.surface_get_material(0) is ShaderMaterial)
	assert_true(overridden.get_surface_override_material(0) is ShaderMaterial)
	assert_true(whole.material_override is ShaderMaterial)
	assert_same(kept.mesh.surface_get_material(0), glowing)
	root.free()


func test_the_painted_material_fades_by_dither_like_the_plants() -> void:
	assert_true(XoriaWorld._shader_fades(PAINTED),
		"a prop in the way fades through the painted material's own fade")


func test_every_lit_land_shader_takes_the_painted_light() -> void:
	for name: String in LIT_SHADERS:
		var shader := load("res://assets/art/%s.gdshader" % name) as Shader
		assert_string_contains(shader.code, LIGHT_INCLUDE, "%s takes the painted light" % name)


func test_every_look_has_a_cool_shade() -> void:
	for look: Dictionary in [XoriaWorld.MORNING, XoriaWorld.NIGHT, XoriaWorld.GOLDEN]:
		var shade: Color = look.shade
		assert_gt(shade.b, shade.r, "the shadows lean blue")
		assert_gt(shade.a, 0.0)
		assert_lt(shade.a, 0.8, "a fill, not a second light")
	assert_lt(XoriaWorld.NIGHT.shade.a, XoriaWorld.MORNING.shade.a,
		"fainter at night, when the moon is already blue")


func test_the_sky_look_blends_the_shade() -> void:
	var day := XoriaWorld.blend(XoriaWorld.GOLDEN, XoriaWorld.MORNING, 0.5)
	assert_almost_eq((day.shade as Color).a,
		(XoriaWorld.GOLDEN.shade.a + XoriaWorld.MORNING.shade.a) * 0.5, 0.001)


func test_no_land_keeps_a_plain_material_the_painted_one_can_draw() -> void:
	var world: XoriaWorld = WORLD.instantiate()
	add_child_autofree(world)
	await wait_process_frames(2)
	var painted := 0
	for land in 9:
		var node := world.lands.get_node_or_null("Land%d" % land)
		if node == null:
			continue
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				assert_false(XoriaPaintedMaterial.can_paint(m),
					"%s on %s is painted" % [m.resource_name if m else "none", mi.name])
				var sm := m as ShaderMaterial
				if sm and sm.shader == PAINTED:
					painted += 1
	assert_gt(painted, 0, "the lands' logs, stones and walls take the painted material")
