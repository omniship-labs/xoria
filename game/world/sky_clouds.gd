class_name XoriaSkyClouds
extends MeshInstance3D
## The cloud banks round the floating board (see sky_clouds.gdshader). One
## flat box, drawn last over everything, that the scene's depth cuts so the
## island and the lands stay in front. The clouds drift with the clock; with
## reduced motion they hold still.

const SHADER := preload("res://game/world/sky_clouds.gdshader")
## How fast the clouds drift, in shader clock units a second.
const DRIFT := 0.12
## The box the banks are drawn in, in metres: the banks reach 51 m from the
## board's centre (the island's rim at 29 m plus their 22 m reach) and stand
## between 14 m and about 5 m below the board.
const BOX_SIDE := 110.0
const BOX_BOTTOM := -16.0
const BOX_TOP := 0.0

var mat := ShaderMaterial.new()
var still := false
var _clock := 6.0


func _init() -> void:
	name = "SkyClouds"
	mesh = BoxMesh.new()
	# Just round the banks: out past their reach and from under their foot up
	# over their tops, so no step is spent on empty sky.
	scale = Vector3(BOX_SIDE, BOX_TOP - BOX_BOTTOM, BOX_SIDE)
	position = Vector3(0, (BOX_TOP + BOX_BOTTOM) * 0.5, 0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = SHADER
	# After everything else, so it reads the finished scene's depth.
	mat.render_priority = 126
	# Fewer steps where the GPU is small.
	var phone := XoriaPhoneTier.is_phone()
	var small := phone or OS.has_feature("web")
	mat.set_shader_parameter("steps", XoriaPhoneTier.CLOUD_STEPS if phone else (48 if small else 80))
	mat.set_shader_parameter("lite", phone)
	material_override = mat


## The clouds' light and shadow colours, from the world's look.
func set_colours(lit: Color, shadow: Color) -> void:
	mat.set_shader_parameter("white", lit)
	mat.set_shader_parameter("shade", shadow)


func _process(delta: float) -> void:
	if not still:
		_clock += delta * DRIFT
	mat.set_shader_parameter("clock", _clock)
