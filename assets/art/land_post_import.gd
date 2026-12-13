@tool
extends EditorScenePostImport
## Makes a land's pines sway: every mesh that carries needle tufts is a pine,
## and all its surfaces move together.

const SWAY := preload("res://assets/art/land_sway.gdshader")


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh) or not _is_pine(mesh):
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _swaying(mesh.surface_get_material(i)))
	return scene


func _is_pine(mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name.begins_with("tufts"):
			return true
	return false


func _swaying(from: BaseMaterial3D) -> ShaderMaterial:
	var to := ShaderMaterial.new()
	to.resource_name = from.resource_name
	to.shader = SWAY
	to.set_shader_parameter("textured", from.albedo_texture != null)
	to.set_shader_parameter("albedo", from.albedo_texture)
	if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		to.set_shader_parameter("cut", 0.5)
		to.set_shader_parameter("flutter", 0.025)
	return to
