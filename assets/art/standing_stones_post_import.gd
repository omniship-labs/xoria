@tool
extends EditorScenePostImport
## The standing stones: the heath ripples in the wind and shows the night in
## the stones' shadows by day, the runes on the stones and the rune circle in
## the turf wake at night, the heather and gorse grow up at dusk and sway, the
## tarn ripples, and at night fireflies and will-o'-the-wisps drift over the
## heath, a violet mist pools in the ring and a mist spills over the cliff into
## the clouds. standing_stones_night.gd runs the change from day to
## night and answers a landing mark.

const HEATH := preload("res://assets/art/heath_ground.gdshader")
const RUNES := preload("res://assets/art/stone_runes.gdshader")
const BUSH := preload("res://assets/art/bush_grow.gdshader")
const DOOR := preload("res://assets/art/hut_door.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
const SWAY := preload("res://assets/art/land_sway.gdshader")
const NIGHT := preload("res://assets/art/standing_stones_night.gd")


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
			var to: ShaderMaterial = null
			if name == "ground":
				to = _shader(name, HEATH)
				to.set_shader_parameter("albedo", from.albedo_texture)
			elif name == "runes":
				to = _shader(name, RUNES)
				to.set_shader_parameter("runes", from.albedo_texture)
			elif name.begins_with("bush"):
				to = _shader(name, BUSH)
				to.set_shader_parameter("albedo", from.albedo_texture)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif name.begins_with("door"):
				to = _shader(name, DOOR)
			elif name.begins_with("water"):
				to = _shader(name, STILL)
			elif name.begins_with("fern"):
				to = _shader(name, SWAY)
				to.set_shader_parameter("albedo", from.albedo_texture)
				to.set_shader_parameter("cut", 0.5)
				to.set_shader_parameter("together", false)
				to.set_shader_parameter("top", 0.3)
				to.set_shader_parameter("sway", 0.05)
				to.set_shader_parameter("sheen", 0.3)
			if to:
				mesh.surface_set_material(i, to)
	var night := Node3D.new()
	night.name = "day_and_night"
	night.set_script(NIGHT)
	night.add_to_group(&"xoria_mark_reactor", true)
	var extras: Array[Node3D] = [_fireflies(), _edge_mist("edge_mist_south", Vector3(0.0, 0.0, 6.15), Vector3(5.6, 0.1, 0.15),
			Vector3(0, 0, 1)), _edge_mist("edge_mist_east", Vector3(6.15, 0.0, 1.5), Vector3(0.15, 0.1, 4.2),
			Vector3(1, 0, 0)), _wisps(), _ring_mist(), night]
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
	return scene


func _shader(name: String, shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = name
	m.shader = shader
	return m


## Fireflies drifting low over the heath at night; the night script turns
## them on and off.
func _fireflies() -> GPUParticles3D:
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(5.5, 0.4, 5.5)
	drift.direction = Vector3.UP
	drift.spread = 90.0
	drift.initial_velocity_min = 0.05
	drift.initial_velocity_max = 0.2
	drift.gravity = Vector3.ZERO
	drift.turbulence_enabled = true
	drift.turbulence_noise_strength = 0.6
	drift.turbulence_noise_scale = 2.0
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0.0, 0.15, 0.3, 0.45, 0.6, 0.8, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2), Color(1, 1, 1, 1),
			Color(1, 1, 1, 0.3), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = blink
	drift.color_ramp = ramp
	var flies := NIGHT._glow_particles("fireflies", 0.06, NIGHT.FIREFLY)
	flies.position = Vector3(0, 0.6, 0)
	flies.amount = 70
	flies.lifetime = 6.0
	flies.preprocess = 6.0
	flies.process_material = drift
	flies.emitting = false
	return flies


## Will-o'-the-wisps at night: a few big soft lights drifting slowly between
## the stones and over the tarn, sickly green turning violet as they go.
func _wisps() -> GPUParticles3D:
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(5.2, 0.35, 5.2)
	drift.direction = Vector3(1, 0.2, 0)
	drift.spread = 180.0
	drift.initial_velocity_min = 0.08
	drift.initial_velocity_max = 0.22
	drift.gravity = Vector3.ZERO
	drift.turbulence_enabled = true
	drift.turbulence_noise_strength = 0.5
	drift.turbulence_noise_scale = 3.0
	drift.scale_min = 0.7
	drift.scale_max = 1.3
	var hue := Gradient.new()
	hue.offsets = PackedFloat32Array([0.0, 0.15, 0.45, 0.7, 0.9, 1.0])
	hue.colors = PackedColorArray([Color(0.55, 1.0, 0.6, 0.0), Color(0.55, 1.0, 0.6, 0.9), Color(0.7, 0.95, 0.75, 0.6),
			Color(0.75, 0.5, 1.0, 0.9), Color(0.75, 0.5, 1.0, 0.5), Color(0.75, 0.5, 1.0, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = hue
	drift.color_ramp = ramp
	var lights := NIGHT._glow_particles("wisps", 0.42, Color(1, 1, 1))
	lights.position = Vector3(0, 0.9, 0)
	lights.amount = 14
	lights.lifetime = 14.0
	lights.preprocess = 14.0
	lights.process_material = drift
	lights.emitting = false
	return lights


## A low violet mist pooling inside the ring at night, slowly turning.
func _ring_mist() -> GPUParticles3D:
	var curl := ParticleProcessMaterial.new()
	curl.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	curl.emission_box_extents = Vector3(4.6, 0.04, 4.6)
	curl.direction = Vector3(1, 0, 0)
	curl.spread = 180.0
	curl.initial_velocity_min = 0.03
	curl.initial_velocity_max = 0.1
	curl.gravity = Vector3.ZERO
	curl.turbulence_enabled = true
	curl.turbulence_noise_strength = 0.3
	curl.turbulence_noise_scale = 4.0
	curl.scale_min = 0.8
	curl.scale_max = 1.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	curl.color_ramp = ramp
	var puff := GradientTexture2D.new()
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD  # a soft violet glow, as the runes light it
	look.albedo_color = Color(0.5, 0.26, 0.8, 0.3)
	look.albedo_texture = puff
	look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(1.8, 0.6)
	quad.material = look
	var mist := GPUParticles3D.new()
	mist.name = "ring_mist"
	mist.position = Vector3(0, 0.35, 0)
	mist.amount = 40
	mist.lifetime = 12.0
	mist.preprocess = 12.0
	mist.process_material = curl
	mist.draw_pass_1 = quad
	mist.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 3, 12))
	mist.emitting = false
	return mist


## Mist pouring slowly over a stretch of the cliff's lip and down into the
## clouds at night, like a quiet waterfall (decision, 15 Dec).
func _edge_mist(name: String, at: Vector3, extents: Vector3, out: Vector3) -> GPUParticles3D:
	var pour := ParticleProcessMaterial.new()
	pour.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pour.emission_box_extents = extents
	pour.direction = out
	pour.spread = 10.0
	pour.initial_velocity_min = 0.15
	pour.initial_velocity_max = 0.3
	pour.gravity = Vector3(0, -0.35, 0)
	pour.damping_min = 0.05
	pour.damping_max = 0.1
	pour.scale_min = 0.7
	pour.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 1.6))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	pour.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pour.color_ramp = ramp
	var puff := GradientTexture2D.new()
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(0.82, 0.86, 0.96, 0.32)
	look.albedo_texture = puff
	look.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 0.9)
	quad.material = look
	var mist := GPUParticles3D.new()
	mist.name = name
	mist.position = at + Vector3(0, 0.15, 0)
	mist.amount = 40
	mist.lifetime = 9.0
	mist.preprocess = 9.0
	mist.process_material = pour
	mist.draw_pass_1 = quad
	mist.visibility_aabb = AABB(Vector3(-7, -8, -7), Vector3(14, 10, 14))
	mist.emitting = false
	return mist
