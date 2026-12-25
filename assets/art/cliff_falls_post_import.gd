@tool
extends "res://assets/art/land_post_import.gd"
## Cliff falls in the same wind as the other lands: the ferns and palms sway,
## the meadows on the stacks ripple,
## the falls pour, the pool and stream ripple, spray rises where the water
## lands, the rope bridges swing in the gusts, a rainbow stands in the spray,
## and in a lull the falls' mist thickens over the stacks until the wind
## clears it.

const FALLS := preload("res://assets/art/waterfall.gd")
const STILL := preload("res://assets/art/still_water.gdshader")
const ROPE := preload("res://assets/art/rope_swing.gdshader")
const RAINBOW := preload("res://assets/art/rainbow.gdshader")
const MEADOW := preload("res://assets/art/meadow_sway.gdshader")
const MIST := preload("res://assets/art/mist.gdshader")
## Where the two thin falls leave the top of the crag (art/island/scripts/crags.py), and how
## far its face comes out below, in Godot's axes. The build script's ribbons for them run
## down a straight slope through the air; the water goes over the edge, down the face and
## along the ground to the stream instead.
const CRAG_FALLS := [[Vector3(9.4, 4.32, -3.2), 9.0], [Vector3(9.5, 3.32, 1.85), 9.1]]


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
			elif name.begins_with("rope"):
				var swinging := ShaderMaterial.new()
				swinging.resource_name = name
				swinging.shader = ROPE
				mesh.surface_set_material(i, swinging)
			elif name.begins_with("meadow"):
				var meadow := ShaderMaterial.new()
				meadow.resource_name = name
				meadow.shader = MEADOW
				mesh.surface_set_material(i, meadow)
				# Thin blades: their shadows are only noise, and cost phones.
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif name == "rainbow":
				var bow := ShaderMaterial.new()
				bow.resource_name = name
				bow.shader = RAINBOW
				mesh.surface_set_material(i, bow)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var extras: Array[Node3D] = [_grass(), _mist()]
	extras.append_array(_pour(scene))
	for extra in extras:
		scene.add_child(extra)
		extra.owner = scene
		for part in extra.get_children():
			part.owner = scene
	return scene


## The Bright Fall in its two leaps, the stream's small falls and the crags'
## thin ones, with spray where the big ones land. Returns the spray.
func _pour(scene: Node) -> Array[Node3D]:
	var spray: Array[Node3D] = []
	var bright := (scene.find_child("bright_fall") as MeshInstance3D).mesh as ArrayMesh
	FALLS.drop_foam(bright)
	var surface := FALLS.surface_of(bright)
	var runs := FALLS.ribbons(bright, surface)
	var pool := runs[0].foot()
	for run in runs:
		if run.foot().y < pool.y:
			pool = run.foot()
	for run in runs:
		run.pool = run.foot().y < pool.y + 0.5  # the first leap lands on the shelf
		if not run.pool:
			spray.append(FALLS.spray("spray_shelf", run.foot(), run.width(), 2.7))
	spray.append(FALLS.spray("spray_pool", Vector3(2.4, pool.y + 0.1, pool.z + 0.1), 1.8, 4.0))
	FALLS.pour(bright, surface, runs)

	var stream := (scene.find_child("stream") as MeshInstance3D).mesh as ArrayMesh
	FALLS.drop_foam(stream)
	surface = FALLS.surface_of(stream)
	var small: Array[FALLS.Ribbon] = []
	for run in FALLS.ribbons(stream, surface):
		if run.top().x < 8.0:
			run.pool = run.width() > 0.5
			small.append(run)
	for over: Array in CRAG_FALLS:
		var lip: Vector3 = over[0]
		var face: float = over[1]
		var path: Array[Vector3] = [lip + Vector3(0.5, 0.06, 0), lip + Vector3(0, 0.03, 0),
				Vector3(lerpf(lip.x, face, 0.7), lip.y - 0.25, lip.z), Vector3(face, lip.y - 0.9, lip.z),
				Vector3(face - 0.06, 0.12, lip.z), Vector3(face - 0.3, 0.05, lip.z),
				Vector3(8.2, 0.04, lip.z), Vector3(6.85, 0.05, lip.z)]
		small.append(FALLS.ribbon(path, Vector3(0, 0, 1), 0.34, 0.6))
	FALLS.pour(stream, surface, small)
	return spray


## The falls' mist over the stacks. It is always drifting, but mist.gdshader
## only shows it during a lull. It starts upwind and moves slowly, so it stays
## over cliff falls.
func _mist() -> GPUParticles3D:
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(4.0, 2.2, 4.5)
	drift.direction = WIND_DIR
	drift.spread = 20.0
	drift.initial_velocity_min = 0.15
	drift.initial_velocity_max = 0.35
	drift.gravity = Vector3.ZERO
	drift.scale_min = 0.8
	drift.scale_max = 1.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	drift.color_ramp = ramp
	var look := ShaderMaterial.new()
	look.shader = MIST
	var quad := QuadMesh.new()
	quad.size = Vector2(3.2, 2.4)
	quad.material = look
	var mist := GPUParticles3D.new()
	mist.name = "mist"
	mist.position = Vector3(-1.2, 3.6, -0.5)  # upwind of the middle, among the stack tops
	mist.amount = 26
	mist.lifetime = 14.0
	mist.preprocess = 14.0
	mist.process_material = drift
	mist.draw_pass_1 = quad
	mist.visibility_aabb = AABB(Vector3(-7, -4, -7), Vector3(14, 9, 14))
	return mist
