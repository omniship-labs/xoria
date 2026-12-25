@tool
extends "res://assets/art/land_post_import.gd"
## The blossom hills in the same wind as the other lands: the sakura crowns
## sway like the pines, the moss on the hills ripples, and a gentle breeze
## carries sakura petals across the garden (decision, 15 Dec). No pine needles
## and no grass tufts here. The petals start upwind, drift low and settle before
## the borders, so they stay inside the land. The stream and the pond ripple, and
## koi swim in them (decision, 24 Dec).

const STILL := preload("res://assets/art/still_water.gdshader")
const KOI := preload("res://assets/art/blossom_hills_koi.gd")
const REACTOR := preload("res://assets/art/blossom_hills_reactor.gd")
const PETAL_PINKS := [Color(0.96, 0.78, 0.83), Color(0.98, 0.86, 0.89), Color(0.93, 0.7, 0.77)]


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			var flat := mesh.surface_get_material(i)
			if flat and flat.resource_name == "ground":
				mesh.surface_set_material(i, _rippling(flat))
			elif flat and flat.resource_name.begins_with("water"):
				var rippling := ShaderMaterial.new()
				rippling.resource_name = flat.resource_name
				rippling.shader = STILL
				rippling.set_shader_parameter("ripples", 0.25)  # a quiet garden stream
				mesh.surface_set_material(i, rippling)
		if not _has(mesh, "tufts"):
			continue
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i).resource_name.begins_with("tufts"):
				mesh.surface_set_material(i, _swaying(mesh.surface_get_material(i)))
	var koi := KOI.make()
	scene.add_child(koi)
	koi.owner = scene
	# Petals scatter and the gravel is raked into rings when a mark lands (#203).
	var reactor := Node3D.new()
	reactor.name = "mark_reactor"
	reactor.set_script(REACTOR)
	reactor.add_to_group(&"xoria_mark_reactor", true)
	scene.add_child(reactor)
	reactor.owner = scene
	for k in PETAL_PINKS.size():
		var petals := _petals(PETAL_PINKS[k], k)
		scene.add_child(petals)
		petals.owner = scene
	return scene


## Petals blown across the land: small pink flakes that tumble, sink slowly
## and fade out before the far border.
func _petals(colour: Color, k: int) -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(3.0, 1.2, 5.0)
	blow.direction = WIND_DIR
	blow.spread = 14.0
	blow.initial_velocity_min = 0.5
	blow.initial_velocity_max = 1.1
	blow.gravity = Vector3(0.0, -0.18, 0.0)
	blow.turbulence_enabled = true
	blow.turbulence_noise_strength = 0.6
	blow.turbulence_noise_scale = 2.5
	blow.angle_min = -180.0
	blow.angle_max = 180.0
	blow.angular_velocity_min = -160.0
	blow.angular_velocity_max = 160.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	blow.color_ramp = ramp

	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.albedo_color = colour
	var petal := QuadMesh.new()
	petal.size = Vector2(0.05, 0.035)
	petal.material = look

	var particles := GPUParticles3D.new()
	particles.name = "petals_%d" % k
	# upwind (the wind blows toward +x and +z in Godot), low over the garden
	particles.position = Vector3(-3.0 + k * 0.8, 1.6, -1.0 + k * 0.6)
	particles.amount = 60
	particles.lifetime = 4.5
	particles.preprocess = 4.5
	particles.randomness = 0.5
	particles.process_material = blow
	particles.draw_pass_1 = petal
	particles.visibility_aabb = AABB(Vector3(-7, -3, -7), Vector3(14, 7, 14))
	return particles
