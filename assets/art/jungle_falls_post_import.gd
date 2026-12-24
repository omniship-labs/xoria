@tool
extends "res://assets/art/land_post_import.gd"
## Jungle falls in the same wind as the other lands: the trees sway, the low
## plants bend from their own feet and away from a landing mark, the Hidden
## Fall pours, the river ripples and spray rises where the fall lands. No mist
## of its own: the world's is enough, and see-through layers cost phones dearly.

const JUNGLE_SWAY := preload("res://assets/art/jungle_sway.gdshader")
const FALLS := preload("res://assets/art/waterfall.gd")
const STILL := preload("res://assets/art/still_water.gdshader")
const MEADOW := preload("res://assets/art/meadow_sway.gdshader")
const REACTOR := preload("res://assets/art/jungle_falls_reactor.gd")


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
			elif name.begins_with("meadow"):
				var bending := ShaderMaterial.new()
				bending.resource_name = name
				bending.shader = MEADOW
				mesh.surface_set_material(i, bending)
				# Leaves at the foot of everything: their shadows are only noise, and cost phones.
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif name.begins_with("water"):
				var rippling := ShaderMaterial.new()
				rippling.resource_name = name
				rippling.shader = STILL
				mesh.surface_set_material(i, rippling)
			elif name.begins_with("tufts"):
				mesh.surface_set_material(i, _jungle_swaying(from, mesh))
	var reactor := Node3D.new()
	reactor.name = "mark_reactor"
	reactor.set_script(REACTOR)
	reactor.add_to_group(&"xoria_mark_reactor", true)
	var extras: Array[Node3D] = [_pour(scene), reactor]
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
		for part in extra.get_children():
			part.owner = scene
	return scene


## The Hidden Fall, in the mountain's own mesh so both fade together, and its spray.
func _pour(scene: Node) -> GPUParticles3D:
	var mesh := (scene.find_child("mountain") as MeshInstance3D).mesh as ArrayMesh
	var surface := FALLS.surface_of(mesh)
	var runs := FALLS.ribbons(mesh, surface)
	FALLS.pour(mesh, surface, runs)
	return FALLS.spray("spray", runs[0].foot() + Vector3.UP * 0.1, runs[0].width(), 6.0)


## Like the pines, and bending away from a landing mark. The leaves are solid,
## so nothing is cut out of them.
func _jungle_swaying(from: BaseMaterial3D, mesh: Mesh) -> ShaderMaterial:
	var to := ShaderMaterial.new()
	to.resource_name = from.resource_name
	to.shader = JUNGLE_SWAY
	to.set_shader_parameter("textured", from.albedo_texture != null)
	to.set_shader_parameter("albedo", from.albedo_texture)
	to.set_shader_parameter("top", maxf(mesh.get_aabb().size.y, 1.0))
	return to
