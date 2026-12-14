@tool
extends "res://assets/art/land_post_import.gd"
## Cliff falls in the same wind as the other lands: the ferns and palms sway,
## the falls pour, the pool and stream ripple, and spray rises where the
## water lands and drifts off downwind.

const FALLING := preload("res://assets/art/falling_water.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
## Where the water lands, as cliff_falls_land.py places it (Godot axes).
# Where the falls land: the pool, the Bright Fall's shelf halfway down, and the cove.
const SPRAY := [Vector3(2.4, 1.9, -8.8), Vector3(2.4, 6.9, -9.6), Vector3(5.15, -2.1, 7.0)]


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		var plants := _has(mesh, "fern") or _has(mesh, "needles")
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
			elif name.begins_with("water"):
				var rippling := ShaderMaterial.new()
				rippling.resource_name = name
				rippling.shader = STILL
				mesh.surface_set_material(i, rippling)
			elif plants and (name.begins_with("fern") or name.begins_with("needles")):
				var swaying := _swaying(from)
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sway", 0.12 if name.begins_with("fern") else 0.35)
				swaying.set_shader_parameter("sheen", 0.3)
				mesh.surface_set_material(i, swaying)
	var extras: Array[Node3D] = [_grass()]
	for i in SPRAY.size():
		extras.append(_spray(i))
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
	return scene


## Fine spray rising from where a fall lands, blown off downwind.
func _spray(at: int) -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(0.9, 0.1, 0.3)
	blow.direction = Vector3(0, 1, 0) + WIND_DIR * 0.5
	blow.spread = 30.0
	blow.initial_velocity_min = 0.5
	blow.initial_velocity_max = 1.3
	blow.gravity = WIND_DIR * 0.35 + Vector3(0, -0.05, 0)
	blow.scale_min = 0.6
	blow.scale_max = 1.6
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
	quad.size = Vector2(0.6, 0.6)
	quad.material = look

	var spray := GPUParticles3D.new()
	spray.name = "spray_%d" % at
	spray.position = SPRAY[at]
	spray.amount = 60
	spray.lifetime = 2.4
	spray.preprocess = 2.4
	spray.process_material = blow
	spray.draw_pass_1 = quad
	spray.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	return spray
