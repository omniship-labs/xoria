@tool
extends "res://assets/art/land_post_import.gd"
## The pirate cove in the same wind as the other lands: the palm fronds sway,
## the bay and the ocean rise and fall on the game's swell (swell.gdshaderinc),
## rings of ripples run out from every raft, waves wash up the beaches, the headland's waterfall pours,
## and spray rises where it meets the sea. The rafts are left as they come in
## (raft_0 to raft_8, each holding its field), for the game to ride on the
## swell (#55). No needles and no grass here.

const FALLING := preload("res://assets/art/falling_water.gdshader")
const SEA := preload("res://assets/art/sea_water.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
const RIPPLE := preload("res://assets/art/ripple.gdshader")
const SURF := preload("res://assets/art/surf.gdshader")
## Where the headland's fall meets the sea, as pirate_cove_land.py places it (Godot axes).
const SPRAY := Vector3(9.4, 0.16, -2.4)


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh):
			continue
		done[mesh] = true
		var plants := _has(mesh, "fern")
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
			elif name.begins_with("river"):
				var still := ShaderMaterial.new()
				still.resource_name = name
				still.shader = STILL
				mesh.surface_set_material(i, still)
			elif name.begins_with("water"):
				var sea := ShaderMaterial.new()
				sea.resource_name = name
				sea.shader = SEA
				mesh.surface_set_material(i, sea)
			elif name == "surf":
				var surf := ShaderMaterial.new()
				surf.resource_name = name
				surf.shader = SURF
				mesh.surface_set_material(i, surf)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif name == "foam":
				var rings := ShaderMaterial.new()
				rings.resource_name = name
				rings.shader = RIPPLE
				mesh.surface_set_material(i, rings)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif plants and name.begins_with("fern"):
				var swaying := _swaying(from)
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sway", 0.14)
				swaying.set_shader_parameter("sheen", 0.3)
				mesh.surface_set_material(i, swaying)
	var spray := _spray()
	scene.add_child(spray)
	spray.owner = scene
	return scene


## Fine spray rising where the headland's fall meets the sea, blown off downwind.
func _spray() -> GPUParticles3D:
	var blow := ParticleProcessMaterial.new()
	blow.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	blow.emission_box_extents = Vector3(0.7, 0.1, 0.3)
	blow.direction = Vector3(0, 1, 0) + WIND_DIR * 0.5
	blow.spread = 30.0
	blow.initial_velocity_min = 0.5
	blow.initial_velocity_max = 1.2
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
	spray.name = "spray"
	spray.position = SPRAY
	spray.amount = 50
	spray.lifetime = 2.4
	spray.preprocess = 2.4
	spray.process_material = blow
	spray.draw_pass_1 = quad
	spray.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	return spray
