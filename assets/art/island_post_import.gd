@tool
extends EditorScenePostImport
## Dresses the island's cliffs (art/island/scripts/island_cliffs.py) and the
## ground's loose rocks: the rock in its own shader, the plants in the wind's,
## and whatever pours over the rim: water, sand off the dunes, the heath's
## mist, and petals shed by the blossom.

const FALLS := preload("res://assets/art/waterfall.gd")
const ROCK := preload("res://assets/art/cliff_rock.gdshader")
const GREEN := preload("res://assets/art/cliff_green.gdshader")
const DUST := preload("res://assets/art/falling_dust.gdshader")
const DETAIL := preload("res://assets/art/island/rock_detail.png")
const PATTERNS := preload("res://assets/art/water/water_patterns.png")

## Past this many metres the plants, roots and icicles are too small to see.
const SMALL_RANGE := 62.0

## What pours besides water: how it looks, and the puffs where it leaves the
## rim or thins away.
const DUSTS := {
	"sand": {"light": Color(0.87, 0.55, 0.33), "dark": Color(0.68, 0.36, 0.21), "time": 0.9, "thick": 1.0,
		"grain": 1.0, "drift": 0.5, "soft": 0.1, "thins": 6.0, "gathers": 0.25, "feather": 0.5},
	"mist": {"light": Color(0.93, 0.94, 0.98), "dark": Color(0.78, 0.81, 0.9), "time": 0.16, "thick": 0.5,
		"grain": 0.0, "drift": 0.5, "soft": 0.42, "thins": 6.5, "gathers": 2.4, "feather": 2.0},
}

var _rocks := {}


func _post_import(scene: Node) -> Object:
	var green := ShaderMaterial.new()
	green.resource_name = "cliff_green"
	green.shader = GREEN
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var name := String(node.name)
		var mesh := node.mesh as ArrayMesh
		if name.begins_with("spill_"):
			_spill(node, mesh, name.get_slice("_", 1))
			continue
		for i in mesh.get_surface_count():
			var from := mesh.surface_get_material(i) as BaseMaterial3D
			if from == null:
				continue
			if from.resource_name == "cliff_green":
				mesh.surface_set_material(i, green)
			elif from.resource_name.begins_with("cliff_"):
				mesh.surface_set_material(i, _rock(from, name.ends_with("snowy_ridge")))
		if name.begins_with("green_") or name.begins_with("solid_"):
			node.visibility_range_end = SMALL_RANGE
			node.visibility_range_end_margin = 4.0
	if scene.find_child("cliff_blossom_hills") != null:
		for k in 2:
			var petals := _petals(k)
			scene.add_child(petals)
			petals.owner = scene
	return scene


func _rock(from: BaseMaterial3D, icy: bool) -> ShaderMaterial:
	var key := "%s %s" % [from.resource_name, icy]
	if _rocks.has(key):
		return _rocks[key]
	var look := ShaderMaterial.new()
	look.resource_name = from.resource_name
	look.shader = ROCK
	look.set_shader_parameter("detail", DETAIL)
	look.set_shader_parameter("textured", from.albedo_texture != null)
	look.set_shader_parameter("albedo", from.albedo_texture)
	if icy:
		look.set_shader_parameter("bumps", 0.25)
		look.set_shader_parameter("strokes", 0.55)
		look.set_shader_parameter("inner_light", Color(0.12, 0.17, 0.2))
	_rocks[key] = look
	return look


## Turns a land's flat ribbons into what pours down them.
func _spill(node: MeshInstance3D, mesh: ArrayMesh, kind: String) -> void:
	var surface := FALLS.surface_of(mesh)
	var runs := FALLS.ribbons(mesh, surface)
	for run in runs:
		run.pool = false
		run.thins_over = 5.0 if kind == "water" else float(DUSTS[kind].thins)
	FALLS.pour(mesh, surface, runs)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == "water":
		for run in runs:
			for landing in FALLS.landings(run).slice(0, 1):
				var spray := FALLS.spray("water_puffs", landing.at, run.width() * 0.7, 2.0)
				spray.visibility_range_end = SMALL_RANGE
				node.add_child(spray)
				spray.owner = node.owner
				spray.get_child(0).owner = node.owner
		return
	var is_like: Dictionary = DUSTS[kind]
	var look := ShaderMaterial.new()
	look.resource_name = "fall"
	look.shader = DUST
	look.set_shader_parameter("patterns", PATTERNS)
	look.set_shader_parameter("light_colour", is_like.light)
	look.set_shader_parameter("dark_colour", is_like.dark)
	look.set_shader_parameter("time_scale", is_like.time)
	look.set_shader_parameter("thickness", is_like.thick)
	look.set_shader_parameter("grain", is_like.grain)
	look.set_shader_parameter("drift", is_like.drift)
	look.set_shader_parameter("softness", is_like.soft)
	look.set_shader_parameter("gathers", is_like.gathers)
	look.set_shader_parameter("feather", is_like.feather)
	mesh.surface_set_material(mesh.get_surface_count() - 1, look)
	if kind == "mist":
		return
	# A drifting cloud of the finest of it, part way down.
	for run in runs:
		var rows := run.left.size()
		var r := int(rows * 0.72)
		var at := (run.left[r] + run.right[r]) * 0.5
		var puffs := FALLS.spray("%s_puffs" % kind, at, run.width(), 4.0, false)
		var soft := (puffs.draw_pass_1 as QuadMesh).material as ShaderMaterial
		soft.set_shader_parameter("colour", is_like.light)
		soft.set_shader_parameter("strength", 0.2)
		(puffs.process_material as ParticleProcessMaterial).gravity = FALLS.WIND_DIR * 0.35 + Vector3(0, -0.5, 0)
		puffs.visibility_aabb = AABB(Vector3(-4, -5, -4), Vector3(8, 8, 8))
		node.add_child(puffs)
		puffs.owner = node.owner


## Petals the hanging blossom sheds, drifting down past the cliff.
func _petals(k: int) -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(7.5, 1.0, 0.8)
	blow.direction = FALLS.WIND_DIR
	blow.spread = 40.0
	blow.initial_velocity_min = 0.1
	blow.initial_velocity_max = 0.45
	blow.gravity = Vector3(0.04, -0.2, 0.06)
	blow.damping_min = 0.02
	blow.damping_max = 0.08
	blow.turbulence_enabled = true
	blow.turbulence_noise_strength = 0.5
	blow.turbulence_noise_scale = 2.5
	blow.angle_min = -180.0
	blow.angle_max = 180.0
	blow.angular_velocity_min = -120.0
	blow.angular_velocity_max = 120.0
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	blow.color_ramp = ramp
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.albedo_color = [Color(0.97, 0.72, 0.82), Color(1.0, 0.87, 0.92)][k]
	var petal := QuadMesh.new()
	petal.size = Vector2(0.06, 0.042)
	petal.material = look
	var petals := GPUParticles3D.new()
	petals.name = "cliff_petals_%d" % k
	# One lies along the west of the blossom's rim, one along its south.
	var angle := deg_to_rad([208.0, 238.0][k])
	petals.position = Vector3(cos(angle) * 29.6, 2.2, -sin(angle) * 29.6)
	petals.rotation.y = angle + PI * 0.5
	petals.amount = 70
	petals.lifetime = 9.0
	petals.preprocess = 9.0
	petals.randomness = 0.5
	petals.process_material = blow
	petals.draw_pass_1 = petal
	petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	petals.visibility_aabb = AABB(Vector3(-11, -12, -5), Vector3(22, 16, 10))
	petals.visibility_range_end = SMALL_RANGE
	return petals
