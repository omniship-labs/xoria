class_name XoriaMistSpots
extends Node3D
## Banks of mist placed by hand over parts of a playing view (the flight editor,
## XoriaFlightRoutes.mist): a few soft puffs each, facing the camera. Plain
## see-through quads, so they cost little and draw the same on every renderer.

const SHADER := preload("res://game/world/mist_spot.gdshader")
## How long mist takes to come or go, in seconds.
const FADE := 0.8
## The puffs of one bank: where (in radii east, south) and how big.
const PUFFS := [Vector3(0.0, 0.0, 1.0), Vector3(-0.55, 0.15, 0.75), Vector3(0.55, -0.1, 0.8),
	Vector3(0.1, 0.55, 0.7), Vector3(-0.15, -0.55, 0.65)]

var world: XoriaWorld
## The spots wanted: (east, south, radius in metres, thickness 0 to 1).
var spots := PackedVector4Array()
var _built := PackedVector4Array()
var _shown := 0.0
var _materials: Array[ShaderMaterial] = []


## Shows these spots; the ones there before fade away first. Instant skips the
## fades (the editor, while a spot is being moved).
func show_spots(wanted: PackedVector4Array, instant: bool = false) -> void:
	if instant:
		spots = wanted.duplicate()
		_build()
		_shown = 1.0
		_tint()
	elif wanted != spots:
		spots = wanted.duplicate()


func _process(delta: float) -> void:
	if spots != _built:
		_shown = move_toward(_shown, 0.0, delta / FADE)
		if _shown <= 0.0:
			_build()
	else:
		_shown = move_toward(_shown, 1.0, delta / FADE)
	_tint()


func _build() -> void:
	_built = spots.duplicate()
	_materials.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for s in _built:
		var ground := world.terrain.height_at(s.x, s.y) if world and world.terrain else 0.0
		for k in PUFFS.size():
			var p: Vector3 = PUFFS[k]
			var size := s.z * p.z
			var mesh := QuadMesh.new()
			mesh.size = Vector2(size * 2.4, size * 1.6)
			var mat := ShaderMaterial.new()
			mat.shader = SHADER
			mat.render_priority = 2
			mat.set_shader_parameter("thickness", s.w)
			mat.set_shader_parameter("reach", size)
			mat.set_shader_parameter("seed", float(k) * 1.7)
			var puff := MeshInstance3D.new()
			puff.mesh = mesh
			puff.material_override = mat
			puff.layers = XoriaLandShade.KEEP_OUT_LAYER
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The shader turns the quad to the camera, so its box is a ball.
			puff.custom_aabb = AABB(Vector3.ONE * -size * 2.0, Vector3.ONE * size * 4.0)
			puff.position = Vector3(s.x + p.x * s.z, ground + size * 0.4, s.y + p.y * s.z)
			add_child(puff)
			_materials.append(mat)


func _tint() -> void:
	var colour := world.haze_colour() if world else Color.WHITE
	for mat in _materials:
		mat.set_shader_parameter("shown", _shown)
		mat.set_shader_parameter("colour", colour)
