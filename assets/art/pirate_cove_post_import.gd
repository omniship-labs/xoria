@tool
extends "res://assets/art/land_post_import.gd"
## The pirate cove in the same wind as the other lands: the palm fronds sway,
## the bay and the ocean rise and fall on the game's swell (swell.gdshaderinc),
## rings of ripples run out from every raft, waves wash up the beaches, the headland's waterfall pours,
## and spray rises where it meets the sea. The rafts are left as they come in
## (raft_0 to raft_8, each holding its field), for the game to ride on the
## swell (#55). No needles and no grass here.

const FALLS := preload("res://assets/art/waterfall.gd")
const SEA := preload("res://assets/art/sea_water.gdshader")
const STILL := preload("res://assets/art/still_water.gdshader")
const RIPPLE := preload("res://assets/art/ripple.gdshader")
const SURF := preload("res://assets/art/surf.gdshader")
## Where the sea runs over the island's edge, lip first, and how wide, as
## pirate_cove_land.py places it (Godot axes).
const EDGE: Array[Vector3] = [Vector3(17.9, 0.07, 0.8), Vector3(18.15, 0.02, 0.8), Vector3(18.42, -0.45, 0.8),
	Vector3(18.72, -2.5, 0.8), Vector3(18.9, -7.0, 0.8), Vector3(19.0, -14.0, 0.8)]
const EDGE_WIDTH := 13.2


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
	var spray := _pour(scene)
	scene.add_child(spray)
	spray.owner = scene
	for part in spray.get_children():
		part.owner = scene
	return scene


## The headland's fall into the sea, with its spray, and the sea itself going
## over the island's edge in one long curtain that thins away into the clouds.
func _pour(scene: Node) -> GPUParticles3D:
	for name: String in ["headland_fall", "sea_fall", "stream_mouth"]:
		FALLS.drop_foam((scene.find_child(name) as MeshInstance3D).mesh as ArrayMesh)
	var over := (scene.find_child("sea_fall") as MeshInstance3D).mesh as ArrayMesh
	var surface := FALLS.surface_of(over)
	var curtain := FALLS.ribbon(EDGE, Vector3(0, 0, 1), EDGE_WIDTH, EDGE_WIDTH)
	curtain.pool = false
	curtain.thins_over = 9.0
	FALLS.pour(over, surface, [curtain] as Array[FALLS.Ribbon])
	var mesh := (scene.find_child("headland_fall") as MeshInstance3D).mesh as ArrayMesh
	surface = FALLS.surface_of(mesh)
	var runs := FALLS.ribbons(mesh, surface)
	FALLS.pour(mesh, surface, runs)
	return FALLS.spray("spray", runs[0].foot() + Vector3.UP * 0.1, runs[0].width(), 2.5)
