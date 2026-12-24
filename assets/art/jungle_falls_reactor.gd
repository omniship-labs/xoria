extends Node3D
## Jungle falls answers a landing mark (decision, 15 Dec; issue #203): the
## butterflies resting on the platform lift off and flutter away, frogs hop
## off its edge into the ferns, and the trees above shake down a few leaves and
## drips. The ferns and giant leaves round the platform bend away from the mark
## on their own, through xoria_mark_push in jungle_sway.gdshader.
## jungle_falls_post_import.gd adds this node to the land, in the group
## xoria_mark_reactor; the game calls mark_landed with the field's pose in the
## land's own space.

const WINGS := [Color(0.93, 0.5, 0.16), Color(0.98, 0.82, 0.3), Color(0.86, 0.26, 0.2), Color(0.95, 0.95, 0.85)]
const FROGS := [Color(0.36, 0.56, 0.2), Color(0.46, 0.64, 0.24)]
const LEAVES := [Color(0.38, 0.56, 0.22), Color(0.5, 0.62, 0.26), Color(0.62, 0.54, 0.24)]


func mark_landed(_field: int, _mark: Node3D, pose: Transform3D) -> void:
	var up := pose.basis.y.normalized()
	var at := pose.origin + up * 0.1
	for burst in [_butterflies(at, up), _frogs(at, up), _leaves(at + up * 3.2)]:
		add_child(burst)


func _burst(name: String, at: Vector3, kick: ParticleProcessMaterial, size: Vector2, colours: Array,
		amount: int, lifetime: float) -> GPUParticles3D:
	var tints := Gradient.new()
	var offsets := PackedFloat32Array()
	for k in colours.size():
		offsets.append(float(k) / maxf(colours.size() - 1, 1))
	tints.offsets = offsets
	tints.colors = PackedColorArray(colours)
	var tint := GradientTexture1D.new()
	tint.gradient = tints
	kick.color_initial_ramp = tint
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.06, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	kick.color_ramp = ramp

	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = look

	var puff := GPUParticles3D.new()
	puff.name = name
	puff.position = at
	puff.amount = amount
	puff.lifetime = lifetime
	puff.emitting = false  # a new one starts switched on, and then never says it finished
	puff.one_shot = true
	puff.explosiveness = 0.85
	puff.randomness = 0.4
	puff.process_material = kick
	puff.draw_pass_1 = quad
	puff.visibility_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 8, 10))
	puff.emitting = true
	puff.finished.connect(puff.queue_free)
	return puff


## Butterflies: lift off the platform, flutter up and out, and fade among the trees.
func _butterflies(at: Vector3, up: Vector3) -> GPUParticles3D:
	var kick := ParticleProcessMaterial.new()
	kick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	kick.emission_ring_axis = up
	kick.emission_ring_radius = 1.2
	kick.emission_ring_inner_radius = 0.5
	kick.emission_ring_height = 0.05
	kick.direction = up
	kick.spread = 50.0
	kick.initial_velocity_min = 0.6
	kick.initial_velocity_max = 1.2
	kick.radial_velocity_min = 0.4
	kick.radial_velocity_max = 0.9
	kick.gravity = Vector3(0.0, 0.15, 0.0)
	kick.turbulence_enabled = true
	kick.turbulence_noise_strength = 1.4
	kick.turbulence_noise_scale = 1.5
	kick.turbulence_noise_speed_random = 1.0
	kick.angle_min = -40.0
	kick.angle_max = 40.0
	# the wings beat: the quad squeezes and opens quickly
	var beat := Curve.new()
	for k in 13:
		beat.add_point(Vector2(k / 12.0, 0.35 if k % 2 else 1.0))
	var beat_texture := CurveXYZTexture.new()
	var flat := Curve.new()
	flat.add_point(Vector2(0, 1))
	flat.add_point(Vector2(1, 1))
	beat_texture.curve_x = beat
	beat_texture.curve_y = flat
	beat_texture.curve_z = flat
	kick.scale_curve = beat_texture
	return _burst("butterflies", at, kick, Vector2(0.16, 0.1), WINGS, 10, 3.6)


## Frogs: a few small hops outward off the platform's edge, then gone into the ferns.
func _frogs(at: Vector3, up: Vector3) -> GPUParticles3D:
	var kick := ParticleProcessMaterial.new()
	kick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	kick.emission_ring_axis = up
	kick.emission_ring_radius = 1.25
	kick.emission_ring_inner_radius = 1.0
	kick.emission_ring_height = 0.02
	kick.direction = up
	kick.spread = 30.0
	kick.initial_velocity_min = 1.6
	kick.initial_velocity_max = 2.2
	kick.radial_velocity_min = 1.0
	kick.radial_velocity_max = 1.5
	kick.gravity = Vector3(0.0, -6.0, 0.0)
	return _burst("frogs", at, kick, Vector2(0.09, 0.07), FROGS, 4, 0.9)


## Leaves and drips shaken down from the crowns above, tumbling slowly.
func _leaves(at: Vector3) -> GPUParticles3D:
	var kick := ParticleProcessMaterial.new()
	kick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	kick.emission_box_extents = Vector3(1.6, 0.4, 1.6)
	kick.direction = Vector3.DOWN
	kick.spread = 20.0
	kick.initial_velocity_min = 0.1
	kick.initial_velocity_max = 0.3
	kick.gravity = Vector3(0.1, -0.5, 0.05)
	kick.damping_min = 0.3
	kick.damping_max = 0.6
	kick.turbulence_enabled = true
	kick.turbulence_noise_strength = 0.7
	kick.angle_min = -180.0
	kick.angle_max = 180.0
	kick.angular_velocity_min = -140.0
	kick.angular_velocity_max = 140.0
	var colours: Array = LEAVES.duplicate()
	colours.append(Color(0.85, 0.94, 0.98, 0.8))  # a few drips catching the light
	return _burst("leaves", at, kick, Vector2(0.12, 0.07), colours, 18, 4.5)
