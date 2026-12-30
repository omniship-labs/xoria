class_name XoriaMistAround
extends Node3D
## Mist lying over everything round the land in play, so the eye goes to where
## the mark can be placed (the flight editor sets how thick). One pass over the
## picture, clear over that land's square.

const SHADER := preload("res://game/world/mist_around.gdshader")
const G := preload("res://game/world/board_geometry.gd")
## How long the mist takes to come or go, in seconds.
const FADE := 0.6

var world: XoriaWorld
## The land kept clear and how thick the rest is (0 to 1), as wanted and drawn.
var land := -1
var thickness := 0.0
## How much further than the land stays clear (metres).
var radius := 0.0
var _built := Vector3(-1.0, 0.0, 0.0)
var _shown := 0.0
var _materials: Array[ShaderMaterial] = []


## Mists all but this land (no mist for land -1 or thickness 0). Instant skips
## the fades (the editor).
func show_around(clear: int, thick: float, reach: float, instant: bool = false) -> void:
	radius = reach
	land = clear if thick > 0.0 else -1
	thickness = thick if land >= 0 else 0.0
	if instant:
		_build()
		_shown = 1.0
		_tint()


func _process(delta: float) -> void:
	var wanted := Vector3(land, thickness, radius if land >= 0 else 0.0)
	if wanted != _built:
		_shown = move_toward(_shown, 0.0, delta / FADE)
		if _shown <= 0.0:
			_build()
	else:
		_shown = move_toward(_shown, 1.0, delta / FADE)
	_tint()


func _build() -> void:
	_built = Vector3(land, thickness, radius if land >= 0 else 0.0)
	_materials.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if land < 0:
		return
	var centre := G.land_center(land)
	var half := G.LAND_SIZE * 0.5 + radius
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 1
	mat.set_shader_parameter("thickness", thickness)
	mat.set_shader_parameter("clear_box",
		Vector4(centre.x - half, centre.z - half, centre.x + half, centre.z + half))
	mat.set_shader_parameter("to_board",
		Projection(world.board.global_transform.affine_inverse()))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.layers = XoriaLandShade.KEEP_OUT_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# It covers the picture wherever the camera stands.
	node.extra_cull_margin = 16384.0
	add_child(node)
	_materials.append(mat)


func _tint() -> void:
	var colour := world.haze_colour() if world else Color.WHITE
	for mat in _materials:
		mat.set_shader_parameter("shown", _shown)
		mat.set_shader_parameter("colour", colour)
