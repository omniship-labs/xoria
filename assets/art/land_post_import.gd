@tool
extends EditorScenePostImport
## Puts a whole land in the wind: pines, ferns, bushes and the grass along the
## ways sway with the same gusts, and loose needles blow across.

const SWAY := preload("res://assets/art/land_sway.gdshader")
const GROUND := preload("res://assets/art/ground_wind.gdshader")
const WIND_DIR := Vector3(0.928, 0.0, 0.371)  # the same as in wind.gdshaderinc


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			var flat := mesh.surface_get_material(i)
			if flat.resource_name in ["ground", "path"]:
				mesh.surface_set_material(i, _rippling(flat))
		var pine := _has(mesh, "tufts")
		if not pine and not _has(mesh, "fern") and not _has(mesh, "needles"):
			continue
		for i in mesh.get_surface_count():
			var swaying := _swaying(mesh.surface_get_material(i))
			if not pine:  # low plants: less travel, over their own height
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sway", 0.09)
				swaying.set_shader_parameter("sheen", 0.3)
			mesh.surface_set_material(i, swaying)
	for extra in [_loose_needles(), _grass()]:
		scene.add_child(extra)
		extra.owner = scene
	return scene


func _has(mesh: Mesh, material: String) -> bool:
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name.begins_with(material):
			return true
	return false


func _swaying(from: BaseMaterial3D) -> ShaderMaterial:
	var to := ShaderMaterial.new()
	to.resource_name = from.resource_name
	to.shader = SWAY
	to.set_shader_parameter("textured", from.albedo_texture != null)
	to.set_shader_parameter("albedo", from.albedo_texture)
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		to.set_shader_parameter("cut", 0.5)
		to.set_shader_parameter("flutter", 0.025)
	return to


func _rippling(from: BaseMaterial3D) -> ShaderMaterial:
	var to := ShaderMaterial.new()
	to.resource_name = from.resource_name
	to.shader = GROUND
	to.set_shader_parameter("albedo", from.albedo_texture)
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		to.set_shader_parameter("cut", 0.5)
	return to


func _loose_needles() -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Upwind side only, slow and short-lived, so needles settle inside the
	# land instead of blowing into the next one.
	blow.emission_box_extents = Vector3(3.5, 2.0, 4.5)
	blow.direction = WIND_DIR
	blow.spread = 8.0
	blow.initial_velocity_min = 0.8
	blow.initial_velocity_max = 1.6
	blow.gravity = Vector3(0.0, -0.12, 0.0)
	blow.angle_min = -180.0
	blow.angle_max = 180.0
	blow.angular_velocity_min = -120.0
	blow.angular_velocity_max = 120.0

	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.albedo_color = Color(0.86, 0.6, 0.3)
	var needle := QuadMesh.new()
	needle.size = Vector2(0.14, 0.035)
	needle.material = look

	var particles := GPUParticles3D.new()
	particles.name = "loose_needles"
	particles.position = Vector3(-2.5, 2.4, -1.2)
	particles.amount = 70
	particles.lifetime = 3.0
	particles.preprocess = 3.0
	particles.process_material = blow
	particles.draw_pass_1 = needle
	particles.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 9, 12))
	return particles


## Grass on the ways between the fields (the fields stay clear for the marks).
func _grass() -> MeshInstance3D:
	# One baked mesh: the headless importer does not keep MultiMesh positions.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: float in [-6.0, -2.0, 2.0, 6.0]:
		for i in 180:
			var along := -5.9 + 11.8 * (i + rng.randf()) / 180.0
			var across := clampf(line + rng.randf_range(-0.55, 0.55), -5.9, 5.9)
			# even tufts grow on the north-south way, odd ones on the east-west way
			var foot := Vector3(across, 0.0, along) if i % 2 == 0 else Vector3(along, 0.0, across)
			var size := rng.randf_range(0.7, 1.3)
			var spin := rng.randf() * TAU
			for blade in 4:
				var turn := spin + blade * TAU / 4.0 + rng.randf_range(-0.4, 0.4)
				var out := Vector3(cos(turn), 0.0, sin(turn))
				var side := Vector3(-out.z, 0.0, out.x) * 0.03
				var tip := out * 0.13 + Vector3(0.0, rng.randf_range(0.3, 0.46), 0.0)
				for corner in [[out * 0.02 - side, 0.0], [out * 0.02 + side, 0.0], [tip, 1.0]]:
					st.set_normal(Vector3.UP)
					st.set_color(Color(0.07, 0.17, 0.02).lerp(Color(0.5, 0.62, 0.14), corner[1]))
					st.add_vertex(foot + corner[0] * size)
	var look := ShaderMaterial.new()
	look.shader = SWAY
	look.set_shader_parameter("textured", false)
	look.set_shader_parameter("together", false)
	look.set_shader_parameter("top", 0.45)
	look.set_shader_parameter("sway", 0.2)
	look.set_shader_parameter("sheen", 0.6)
	var mesh := st.commit()
	mesh.surface_set_material(0, look)
	var grass := MeshInstance3D.new()
	grass.name = "grass"
	grass.mesh = mesh
	return grass
