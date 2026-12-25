@tool
extends "res://assets/art/land_post_import.gd"
## The snowy ridge's weather, in the same wind as the other lands: snow falls
## and slants, gusts drag loose snow across the ground, plumes blow off the
## peaks and the snowy pines sway.

const SNOW_GROUND := preload("res://assets/art/snow_ground.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
const FALLS := preload("res://assets/art/waterfall.gd")
const WHITE := Color(0.97, 0.98, 1.0)
## The frozen fall's run, brow to lake, and its width there, as snowy_ridge_land.py places it.
const FROZEN := [Vector3(0.95, 6.95, -11.75), Vector3(1.0, 5.25, -11.35), Vector3(1.1, 3.5, -11.0), Vector3(1.2, 2.7, -10.35), Vector3(1.35, 1.5, -9.95),
	Vector3(1.5, 0.5, -9.75), Vector3(1.6, 0.0, -9.35)]
const FROZEN_WIDTH := [0.7, 0.6, 0.56, 0.68, 0.84, 1.12, 1.8]
## The peak tips on the north rim, as snowy_ridge_land.py places them.
const PEAKS := [Vector3(-5.4, 3.5, -10.6), Vector3(-2.8, 5.1, -11.2), Vector3(0.3, 3.3, -12.0),
	Vector3(3.6, 5.7, -11.3), Vector3(5.9, 3.3, -10.4)]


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
			if from.resource_name == "ground":
				var drifting := ShaderMaterial.new()
				drifting.resource_name = from.resource_name
				drifting.shader = SNOW_GROUND
				drifting.set_shader_parameter("albedo", from.albedo_texture)
				mesh.surface_set_material(i, drifting)
			elif from.resource_name.begins_with("water"):  # the river out of the lake
				var rippling := ShaderMaterial.new()
				rippling.resource_name = from.resource_name
				rippling.shader = STILL
				rippling.set_shader_parameter("ripples", 0.35)
				mesh.surface_set_material(i, rippling)
			elif from.resource_name.begins_with("needles"):
				var swaying := _swaying(from)
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sway", 0.6)  # these trees are placed small
				swaying.set_shader_parameter("sheen", 0.25)
				mesh.surface_set_material(i, swaying)
	_freeze(scene)
	var dot := _soft_dot()
	var extras: Array[GPUParticles3D] = [_snowfall(dot), _spindrift(dot)]
	for i in PEAKS.size():
		extras.append(_plume(dot, i))
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
	return scene


## The frozen fall, in fluted ice.
func _freeze(scene: Node) -> void:
	var run := FALLS.Ribbon.new()
	for i in FROZEN.size():
		run.left.append(FROZEN[i] - Vector3(FROZEN_WIDTH[i] * 0.5, 0, 0))
		run.right.append(FROZEN[i] + Vector3(FROZEN_WIDTH[i] * 0.5, 0, 0))
	(scene.find_child("frozen_fall") as MeshInstance3D).mesh = FALLS.frozen(run, 9)


## A round flake with a soft edge.
func _soft_dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	return dot


func _cloud(dot: Texture2D, name: String, amount: int, life: float, size: Vector2, alpha: float,
		blow: ParticleProcessMaterial) -> GPUParticles3D:
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(WHITE, alpha)
	look.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = look
	var particles := GPUParticles3D.new()
	particles.name = name
	particles.amount = amount
	particles.lifetime = life
	particles.preprocess = life
	particles.process_material = blow
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(Vector3(-18, -8, -22), Vector3(36, 18, 40))
	return particles


func _blow(box: Vector3, direction: Vector3, slow: float, fast: float, gravity: Vector3) -> ParticleProcessMaterial:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = box
	blow.direction = direction.normalized()
	blow.spread = 14.0
	blow.initial_velocity_min = slow
	blow.initial_velocity_max = fast
	blow.gravity = gravity
	blow.scale_min = 0.6
	blow.scale_max = 1.4
	return blow


func _snowfall(dot: Texture2D) -> GPUParticles3D:
	# Starts upwind and falls steeply, so the snow lands on the ridge and
	# not on the neighbouring lands downwind.
	var blow := _blow(Vector3(4.0, 0.6, 7.0), WIND_DIR + Vector3(0, -1.6, 0), 1.0, 1.6, Vector3(0.08, -0.25, 0.03))
	var snow := _cloud(dot, "snowfall", 700, 5.0, Vector2(0.11, 0.11), 0.95, blow)
	snow.position = Vector3(-2.5, 6.0, -3.0)
	return snow


## Loose snow skimming the ground in streaks.
func _spindrift(dot: Texture2D) -> GPUParticles3D:
	var blow := _blow(Vector3(3.0, 0.08, 4.0), WIND_DIR, 2.0, 3.4, Vector3.ZERO)
	blow.spread = 4.0
	blow.flatness = 1.0
	blow.particle_flag_align_y = true
	var drift := _cloud(dot, "spindrift", 260, 1.6, Vector2(0.06, 0.6), 0.55, blow)
	var look := (drift.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	look.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	(drift.draw_pass_1 as QuadMesh).orientation = PlaneMesh.FACE_Y
	drift.position = Vector3(-3.0, 0.22, -1.6)  # upwind, so it fades before the border
	blow.color_ramp = _fading()
	return drift


func _plume(dot: Texture2D, peak: int) -> GPUParticles3D:
	var blow := _blow(Vector3(0.15, 0.1, 0.15), WIND_DIR + Vector3(0, 0.12, 0), 0.9, 1.8, Vector3(0.2, -0.05, 0.0))
	blow.color_ramp = _fading()
	var plume := _cloud(dot, "plume_%d" % peak, 70, 2.8, Vector2(0.7, 0.45), 0.4, blow)
	plume.position = PEAKS[peak]
	return plume


func _fading() -> GradientTexture1D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	return ramp
