@tool
extends EditorScenePostImport
## Puts a land in the wind: pines, ferns and bushes sway with the same gusts,
## and loose needles blow across.

const SWAY := preload("res://assets/art/land_sway.gdshader")
const WIND_DIR := Vector3(0.928, 0.0, 0.371)  # the same as in wind.gdshaderinc


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		var pine := _has(mesh, "tufts")
		if not pine and not _has(mesh, "fern") and not _has(mesh, "needles"):
			continue
		for i in mesh.get_surface_count():
			var swaying := _swaying(mesh.surface_get_material(i))
			if not pine:  # low plants: less travel, over their own height
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sway", 0.07)
			mesh.surface_set_material(i, swaying)
	var needles := _loose_needles()
	scene.add_child(needles)
	needles.owner = scene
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


func _loose_needles() -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(6.0, 2.0, 6.0)
	blow.direction = WIND_DIR
	blow.spread = 8.0
	blow.initial_velocity_min = 1.4
	blow.initial_velocity_max = 3.0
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
	particles.position = Vector3(0.0, 2.4, 0.0)
	particles.amount = 90
	particles.lifetime = 5.0
	particles.preprocess = 5.0
	particles.process_material = blow
	particles.draw_pass_1 = needle
	particles.visibility_aabb = AABB(Vector3(-14, -4, -14), Vector3(28, 9, 28))
	return particles
