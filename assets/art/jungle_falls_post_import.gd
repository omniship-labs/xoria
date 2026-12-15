@tool
extends "res://assets/art/land_post_import.gd"
## Jungle falls in the same wind as the other lands: the crowns, palms, ferns
## and giant leaves sway and bend away from a landing mark, the Hidden Fall
## pours, the river and the pool ripple, spray rises where the fall lands, the
## vine bridges swing in the gusts, and a warm mist drifts low over the ruins
## in a lull. The mist starts upwind and moves slowly, so it stays in the land.

const JUNGLE_SWAY := preload("res://assets/art/jungle_sway.gdshader")
const FALLING := preload("res://assets/art/falling_water.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
const ROPE := preload("res://assets/art/rope_swing.gdshader")
const MIST := preload("res://assets/art/mist.gdshader")
const REACTOR := preload("res://assets/art/jungle_falls_reactor.gd")
## Where the fall lands in the pool, as jungle_falls_land.py places it (Godot axes).
const SPRAY := Vector3(4.95, 0.1, 2.9)


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			var from := mesh.surface_get_material(i) as BaseMaterial3D
			if from == null:
				continue
			var name := from.resource_name
			if name == "ground":
				mesh.surface_set_material(i, _rippling(from))
			elif name == "fall":
				var pouring := ShaderMaterial.new()
				pouring.resource_name = name
				pouring.shader = FALLING
				pouring.set_shader_parameter("albedo", from.albedo_texture)
				mesh.surface_set_material(i, pouring)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif name.begins_with("rope"):
				var swinging := ShaderMaterial.new()
				swinging.resource_name = name
				swinging.shader = ROPE
				mesh.surface_set_material(i, swinging)
			elif name.begins_with("water"):
				var rippling := ShaderMaterial.new()
				rippling.resource_name = name
				rippling.shader = STILL
				mesh.surface_set_material(i, rippling)
			elif name.begins_with("tufts") or name.begins_with("fern"):
				mesh.surface_set_material(i, _jungle_swaying(from, mesh, name.begins_with("fern")))
	var reactor := Node3D.new()
	reactor.name = "mark_reactor"
	reactor.set_script(REACTOR)
	reactor.add_to_group(&"xoria_mark_reactor", true)
	var extras: Array[Node3D] = [_spray(), _mist(), reactor]
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
	return scene


## Like the pines, but low plants move less over their own height, and all of
## them bend away from a landing mark.
func _jungle_swaying(from: BaseMaterial3D, mesh: Mesh, low: bool) -> ShaderMaterial:
	var to := ShaderMaterial.new()
	to.resource_name = from.resource_name
	to.shader = JUNGLE_SWAY
	to.set_shader_parameter("textured", from.albedo_texture != null)
	to.set_shader_parameter("albedo", from.albedo_texture)
	to.set_shader_parameter("cut", 0.5)
	if low:
		to.set_shader_parameter("together", false)
		to.set_shader_parameter("top", 0.8)
		to.set_shader_parameter("sway", 0.08)
		to.set_shader_parameter("sheen", 0.25)
	else:
		to.set_shader_parameter("top", maxf(mesh.get_aabb().size.y, 1.0))
		to.set_shader_parameter("flutter", 0.02)
	return to


## Fine spray rising where the fall lands, blown off downwind.
func _spray() -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(0.4, 0.1, 0.3)
	blow.direction = Vector3(0, 1, 0) + WIND_DIR * 0.4
	blow.spread = 35.0
	blow.initial_velocity_min = 0.4
	blow.initial_velocity_max = 1.0
	blow.gravity = WIND_DIR * 0.25 + Vector3(0, -0.05, 0)
	blow.scale_min = 0.5
	blow.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	blow.color_ramp = ramp

	var dot := GradientTexture2D.new()
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(1, 1, 1, 0.35)
	look.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	quad.material = look

	var spray := GPUParticles3D.new()
	spray.name = "spray"
	spray.position = SPRAY
	spray.amount = 45
	spray.lifetime = 2.2
	spray.preprocess = 2.2
	spray.process_material = blow
	spray.draw_pass_1 = quad
	spray.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	return spray


## Warm mist low over the ruins. Always drifting; mist.gdshader shows it only in a lull.
func _mist() -> GPUParticles3D:
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(3.5, 0.6, 4.0)
	drift.direction = WIND_DIR
	drift.spread = 20.0
	drift.initial_velocity_min = 0.12
	drift.initial_velocity_max = 0.3
	drift.gravity = Vector3.ZERO
	drift.scale_min = 0.8
	drift.scale_max = 1.4
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	drift.color_ramp = ramp
	var look := ShaderMaterial.new()
	look.shader = MIST
	look.set_shader_parameter("thickness", 0.26)
	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 2.0)
	quad.material = look
	var mist := GPUParticles3D.new()
	mist.name = "mist"
	mist.position = Vector3(-1.5, 2.2, 0.5)  # upwind of the middle, low among the platforms
	mist.amount = 22
	mist.lifetime = 14.0
	mist.preprocess = 14.0
	mist.process_material = drift
	mist.draw_pass_1 = quad
	mist.visibility_aabb = AABB(Vector3(-7, -3, -7), Vector3(14, 7, 14))
	return mist
