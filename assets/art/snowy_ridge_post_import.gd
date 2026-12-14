@tool
extends "res://assets/art/land_post_import.gd"
## The snowy ridge in the same wind as the other lands: the snowy pines sway
## and fine snow blows across.


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if done.has(mesh) or not _has(mesh, "needles"):
			continue
		done[mesh] = true
		for i in mesh.get_surface_count():
			var from := mesh.surface_get_material(i)
			if from.resource_name.begins_with("needles"):
				var swaying := _swaying(from)
				swaying.set_shader_parameter("top", maxf(mesh.get_aabb().end.y, 0.2))
				swaying.set_shader_parameter("sheen", 0.25)
				mesh.surface_set_material(i, swaying)
	var snow := _blowing_snow()
	scene.add_child(snow)
	snow.owner = scene
	return scene


func _blowing_snow() -> GPUParticles3D:
	var particles := _loose_needles()
	particles.name = "blowing_snow"
	particles.amount = 220
	var blow := particles.process_material as ParticleProcessMaterial
	blow.gravity = Vector3(0.0, -0.3, 0.0)
	var flake := particles.draw_pass_1 as QuadMesh
	flake.size = Vector2(0.05, 0.05)
	(flake.material as StandardMaterial3D).albedo_color = Color(0.97, 0.98, 1.0)
	return particles
