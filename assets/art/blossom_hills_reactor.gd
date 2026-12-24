extends Node3D
## The blossom hills answer a landing mark (decision, 15 Dec; issue #203):
## the fallen petals on the field puff up, scatter outward in a soft ring,
## swirl in the breeze and settle round the mark. On the raked gravel fields
## the raked lines bend into rings round the mark, as round a stone in a dry
## garden, and the gravel under it is left bare of petals. Beside the stream the
## koi dart off.
## blossom_hills_post_import.gd adds this node to the land, in the group
## xoria_mark_reactor; the game calls mark_landed with the field's pose in the
## land's own space.

## The moss and grass fields; the rest are raked gravel (blossom_hills_textures.py).
const MOSS_FIELDS := [1, 5, 6]
const PINKS := [Color(0.93, 0.6, 0.7), Color(0.96, 0.7, 0.78), Color(0.88, 0.52, 0.64)]
## The raked rings round a mark, in metres across: inside the bed, clear of the
## stream beside it.
const RINGS_SIZE := 3.1

## A mark on a field beside the stream sends the koi darting on this far (metres).
const BY_THE_STREAM := [0, 1, 3, 4, 6, 7]
const DASH := 0.6

static var _rings_texture: ImageTexture

## The rings laid round each field's mark, so a mark played again (after an
## undo) does not stack them.
var _rings := {}
var _dash := 0.0


func mark_landed(field: int, _mark: Node3D, pose: Transform3D) -> void:
	if field in BY_THE_STREAM:
		_startle_koi()
	var up := pose.basis.y.normalized()
	add_child(_scatter(pose.origin + up * 0.05, up))
	if field not in MOSS_FIELDS:
		if _rings.has(field) and is_instance_valid(_rings[field]):
			_rings[field].queue_free()
		var rings := _raked_rings(pose)
		add_child(rings)
		_rings[field] = rings


## The koi dart on for a moment and slow down again.
func _startle_koi() -> void:
	var koi := get_parent().get_node_or_null(^"koi") as MeshInstance3D
	if koi == null:
		return
	var look := koi.mesh.surface_get_material(0) as ShaderMaterial
	var from := _dash
	_dash += DASH
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(m: float) -> void: look.set_shader_parameter(&"dash", m), from, _dash, 1.8)


## A one-off puff of petals thrown outward from under the mark.
func _scatter(at: Vector3, up: Vector3) -> GPUParticles3D:
	var kick := ParticleProcessMaterial.new()
	kick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	kick.emission_ring_axis = up
	kick.emission_ring_radius = 0.9
	kick.emission_ring_inner_radius = 0.2
	kick.emission_ring_height = 0.05
	kick.direction = up
	kick.spread = 70.0
	kick.initial_velocity_min = 1.0
	kick.initial_velocity_max = 2.0
	kick.radial_velocity_min = 0.8
	kick.radial_velocity_max = 1.8
	kick.gravity = Vector3(0.25, -0.7, 0.1)  # sinks back, drifting a little with the breeze
	kick.damping_min = 0.6
	kick.damping_max = 1.2
	kick.turbulence_enabled = true
	kick.turbulence_noise_strength = 0.5
	kick.angle_min = -180.0
	kick.angle_max = 180.0
	kick.angular_velocity_min = -220.0
	kick.angular_velocity_max = 220.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	kick.color_ramp = ramp
	var tints := Gradient.new()
	tints.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	tints.colors = PackedColorArray(PINKS)
	var tint := GradientTexture1D.new()
	tint.gradient = tints
	kick.color_initial_ramp = tint

	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	var petal := QuadMesh.new()
	petal.size = Vector2(0.11, 0.075)
	petal.material = look

	var puff := GPUParticles3D.new()
	puff.name = "petal_scatter"
	puff.position = at
	puff.amount = 150
	puff.lifetime = 3.4
	puff.emitting = false  # a new one starts switched on, and then never says it finished
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.randomness = 0.4
	puff.process_material = kick
	puff.draw_pass_1 = petal
	puff.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	puff.emitting = true
	puff.finished.connect(puff.queue_free)
	return puff


## Rings raked into the gravel round the mark, fading in as the petals settle.
func _raked_rings(pose: Transform3D) -> MeshInstance3D:
	var look := StandardMaterial3D.new()
	look.albedo_texture = _texture()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(1, 1, 1, 0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(RINGS_SIZE, RINGS_SIZE)
	plane.material = look
	var rings := MeshInstance3D.new()
	rings.name = "raked_rings"
	rings.mesh = plane
	rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rings.transform = Transform3D(pose.basis.orthonormalized(), pose.origin + pose.basis.y.normalized() * 0.015)
	var appear := rings.create_tween()
	appear.tween_interval(0.8)
	appear.tween_property(look, "albedo_color:a", 1.0, 1.2)
	return rings


## Pale raked gravel in rings round a bare middle, fading out at the edge.
static func _texture() -> ImageTexture:
	if _rings_texture:
		return _rings_texture
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var gravel := Color(0.77, 0.74, 0.68)
	var groove := Color(0.64, 0.625, 0.585)
	for y in n:
		for x in n:
			var r := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			if r > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# grooves every few centimetres, light on one side of each, as a rake leaves them
			var wave := sin(r * 74.0)
			var c := gravel.lerp(groove, clampf(-wave, 0.0, 1.0) * 0.8)
			c = c.lightened(clampf(wave - 0.6, 0.0, 0.4) * 0.3)
			# solid over the bare middle, fading out into the field's own raked lines
			c.a = 1.0 - smoothstep(0.72, 1.0, r)
			img.set_pixel(x, y, c)
	_rings_texture = ImageTexture.create_from_image(img)
	return _rings_texture
