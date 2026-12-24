@tool
extends "res://assets/art/land_post_import.gd"
## The rust wastes in the same wind as the other lands: red dust skims the
## sand in streaks, a dust devil spins on the dunes, the Old Engine's chimney
## puffs smoke, and the hedge on the east edge and the almond blossom sway.
## The sand is a plain tinted picture: its ripples are painted, so it needs no
## shader of its own.
## No pine needles and no grass here. The dust starts upwind and fades before
## the borders, so it stays inside the land.

const DUST := Color(0.78, 0.42, 0.24)
const SMOKE := Color(0.22, 0.2, 0.2)
## The chimney's top, as rust_wastes_land.py places it (Godot axes).
const CHIMNEY := Vector3(-7.53, 4.28, -2.09)
## Where the dust devil spins: on the outer dunes past the west edge.
const DEVIL := Vector3(-9.9, 0.7, 2.6)

## The ground, its rocks and what lies low. They cast no sun shadow: the baked shade
## grounds them, and they would fill a phone's shadow map.
const LOW := [&"ground", &"dunes_west", &"machinery", &"bits", &"hedge", &"saw_cart", &"sandstone"]
## How far off, in metres, the bolts, pebbles, grass and mud plates are drawn.
## They show in the play view of a wide screen and when a phone looks closer,
## not in an upright phone's play view, where they would be a few pixels.
const BITS_RANGE := 24.0


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if node.name in LOW:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.name == &"bits":
			node.visibility_range_end = BITS_RANGE
			node.visibility_range_end_margin = 4.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		if not _has(mesh, "fern"):
			continue
		for i in mesh.get_surface_count():
			if not mesh.surface_get_material(i).resource_name.begins_with("fern"):
				continue
			var swaying := _swaying(mesh.surface_get_material(i))
			swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
			swaying.set_shader_parameter("sway", 0.09)
			swaying.set_shader_parameter("sheen", 0.3)
			mesh.surface_set_material(i, swaying)
	var dot := _soft_dot()
	for extra in [_drift(dot), _devil(dot), _smoke(dot)]:
		scene.add_child(extra)
		extra.owner = scene
	return scene


## A round puff with a soft edge.
func _soft_dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	return dot


func _puffs(dot: Texture2D, name: String, colour: Color, amount: int, life: float, size: Vector2,
		blow: ParticleProcessMaterial, room := AABB(Vector3.ONE * -4.0, Vector3.ONE * 8.0)) -> GPUParticles3D:
	var look := StandardMaterial3D.new()
	# Lit like the land, so dust and smoke darken at night instead of glowing.
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.vertex_color_use_as_albedo = true
	look.albedo_color = colour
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
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = room
	return particles


func _blow(box: Vector3, direction: Vector3, slow: float, fast: float, gravity: Vector3) -> ParticleProcessMaterial:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = box
	blow.direction = direction.normalized()
	blow.spread = 12.0
	blow.initial_velocity_min = slow
	blow.initial_velocity_max = fast
	blow.gravity = gravity
	blow.scale_min = 0.6
	blow.scale_max = 1.5
	blow.color_ramp = _fading()
	return blow


## Red dust skimming low over the sand, from the upwind side.
func _drift(dot: Texture2D) -> GPUParticles3D:
	var blow := _blow(Vector3(2.5, 0.15, 4.5), WIND_DIR, 1.4, 2.4, Vector3(0, -0.05, 0))
	var drift := _puffs(dot, "drifting_dust", Color(DUST, 0.16), 90, 2.4, Vector2(0.4, 0.14), blow,
			AABB(Vector3(-4, -1, -6), Vector3(12, 3, 12)))
	drift.position = Vector3(-3.4, 1.1, -0.6)
	return drift


## A dust devil: a tall column of dust turning on the spot.
func _devil(dot: Texture2D) -> GPUParticles3D:
	var blow := _blow(Vector3(0.25, 0.1, 0.25), Vector3.UP, 0.9, 1.4, Vector3(0, 0.15, 0))
	blow.spread = 6.0
	blow.orbit_velocity_min = 0.7
	blow.orbit_velocity_max = 1.1
	blow.radial_velocity_min = 0.1
	blow.radial_velocity_max = 0.25
	var devil := _puffs(dot, "dust_devil", Color(DUST, 0.3), 120, 3.2, Vector2(0.4, 0.4), blow,
			AABB(Vector3(-2, -1, -2), Vector3(4, 7, 4)))
	devil.position = DEVIL
	return devil


## Smoke puffing from the Old Engine's chimney while the tinkerers work on it.
func _smoke(dot: Texture2D) -> GPUParticles3D:
	var blow := _blow(Vector3(0.12, 0.05, 0.12), Vector3.UP + WIND_DIR * 0.4, 0.6, 1.0, WIND_DIR * 0.15)
	blow.scale_min = 0.8
	blow.scale_max = 2.2
	var smoke := _puffs(dot, "engine_smoke", Color(SMOKE, 0.5), 30, 3.0, Vector2(0.45, 0.45), blow,
			AABB(Vector3(-1.5, -1, -1.5), Vector3(5, 6, 4)))
	smoke.position = CHIMNEY
	return smoke


func _fading() -> GradientTexture1D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	return ramp
