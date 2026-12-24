@tool
extends "res://assets/art/rust_wastes_post_import.gd"
## The village green in the same wind as the other lands: the standing wheat,
## the vegetables, the hedge and the orchard trees sway, the canals ripple and
## catch the gold light, the windmill's sails turn, and the bakery's
## chimney puffs a little smoke. When a mark lands, the plants near it bend
## away, the canals ripple out from it and the sheep shy off, then come back. Nothing blows far: the smoke rises and thins
## over the bakery, so it stays inside the land.

const STILL := preload("res://assets/art/still_water.gdshader")
const SPINNING := preload("res://assets/art/spinning.gd")
const STARTLED := preload("res://assets/art/startled.gd")
const BAKERY_SMOKE := Color(0.62, 0.6, 0.58)
## The bakery chimney's top, as village_green_land.py places it (Godot axes).
const BAKERY_CHIMNEY := Vector3(-5.52, 2.52, -3.59)


func _post_import(scene: Node) -> Object:
	var done := {}
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if node.name.begins_with("mill_sails"):
			node.set_script(SPINNING)
			# The sails are modelled round their hub, facing south in Blender (-Y),
			# which is +Z here. Seen from the front they turn anticlockwise.
			node.set("axis", Vector3(0, 0, 1))
			node.set("speed", 0.55)
		if node.name.begins_with("sheep"):
			# Sheep shy away from a mark landing near them, then wander back (#203).
			node.set_script(STARTLED)
			node.add_to_group(&"xoria_mark_reactor", true)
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
			elif name.begins_with("water"):
				var rippling := ShaderMaterial.new()
				rippling.resource_name = name
				rippling.shader = STILL
				mesh.surface_set_material(i, rippling)
			elif plants and name.begins_with("fern"):
				var swaying := _swaying(from)
				var top := maxf(mesh.get_aabb().end.y, 0.2)
				swaying.set_shader_parameter("top", top)
				# Low crops only stir; the grain and the trees bend.
				swaying.set_shader_parameter("sway", minf(0.1, top * 0.15))
				swaying.set_shader_parameter("sheen", 0.3)
				mesh.surface_set_material(i, swaying)
	var smoke := _chimney(_soft_dot())
	scene.add_child(smoke)
	smoke.owner = scene
	return scene


## A thin curl of smoke from the bakery's chimney, thinning out as it rises.
func _chimney(dot: Texture2D) -> GPUParticles3D:
	var blow := _blow(Vector3(0.06, 0.03, 0.06), Vector3.UP + WIND_DIR * 0.25, 0.35, 0.6, WIND_DIR * 0.08)
	blow.scale_min = 0.6
	blow.scale_max = 1.8
	var smoke := _puffs(dot, "bakery_smoke", Color(BAKERY_SMOKE, 0.35), 18, 3.2, Vector2(0.3, 0.3), blow)
	smoke.position = BAKERY_CHIMNEY
	return smoke
