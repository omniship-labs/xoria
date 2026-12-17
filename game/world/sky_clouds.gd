class_name XoriaSkyClouds
extends MeshInstance3D
## The clouds round the floating board (see sky_clouds.gdshader): the cloud
## sea below the island and the banks round the play area. One flat box,
## drawn last over everything, that the scene's depth cuts so the island,
## lands and mountains stay in front. At the start a white blanket covers the
## world and parts to show the board (set_part). The clouds drift with the clock; with
## reduced motion they hold still.

const SHADER := preload("res://game/world/sky_clouds.gdshader")
## How fast the clouds drift, in shader clock units a second.
const DRIFT := 0.12

var mat := ShaderMaterial.new()
var still := false
var _clock := 6.0


func _init() -> void:
	name = "SkyClouds"
	mesh = BoxMesh.new()
	# From under the cloud sea up over the opening blanket.
	scale = Vector3(220, 66, 220)
	position = Vector3(0, -9, -20)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = SHADER
	# After everything else, so it reads the finished scene's depth.
	mat.render_priority = 126
	# Fewer steps where the GPU is small.
	var phone := XoriaPhoneTier.is_phone()
	var small := phone or OS.has_feature("web")
	mat.set_shader_parameter("steps", XoriaPhoneTier.CLOUD_STEPS if phone else (48 if small else 80))
	mat.set_shader_parameter("lite", phone)
	mat.set_shader_parameter("sea", not phone)
	material_override = mat


## How far the opening blanket has parted: 0 closed over the world, 1 gone.
func set_part(amount: float) -> void:
	mat.set_shader_parameter("part", clampf(amount, 0.0, 1.0))


func get_part() -> float:
	return mat.get_shader_parameter("part")


## The clouds' light and shadow colours, from the world's look.
func set_colours(lit: Color, shadow: Color) -> void:
	mat.set_shader_parameter("white", lit)
	mat.set_shader_parameter("shade", shadow)


func _process(delta: float) -> void:
	if not still:
		_clock += delta * DRIFT
	mat.set_shader_parameter("clock", _clock)
