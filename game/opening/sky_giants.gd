class_name XoriaSkyGiants
extends MeshInstance3D
## The clouds round the floating board and the two cloud giants (see
## sky_giants.gdshader). One box, drawn last over everything, that the scene's
## depth cuts so lands and mountains stay in front. The clouds drift with
## `clock`; with reduced motion they hold still.

const SHADER := preload("res://game/opening/sky_giants.gdshader")
const IXEN := preload("res://assets/art/players/ixen_cloud.png")
const OLU := preload("res://assets/art/players/olu_cloud.png")
## Where the giants stand, either side behind the far lands, and how tall.
const HOME_LEFT := Vector3(-24, 0, -28)
const HOME_RIGHT := Vector3(24, 0, -28)
const GIANT_HEIGHT := 40.0
## How fast the clouds drift, in shader clock units a second.
const DRIFT := 0.12

var mat := ShaderMaterial.new()
var still := false
var _clock := 6.0


func _init() -> void:
	name = "SkyGiants"
	mesh = BoxMesh.new()
	scale = Vector3(220, 76, 220)
	position = Vector3(0, 8, -20)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.shader = SHADER
	# After everything else, so it reads the finished scene's depth.
	mat.render_priority = 126
	mat.set_shader_parameter("blanket_centre", Vector3(0, 13, 4))
	mat.set_shader_parameter("blanket_half", Vector3(34, 4, 32))
	mat.set_shader_parameter("home_left", HOME_LEFT)
	mat.set_shader_parameter("home_right", HOME_RIGHT)
	mat.set_shader_parameter("body", 10.0)
	mat.set_shader_parameter("art_left", IXEN)
	mat.set_shader_parameter("art_right", OLU)
	mat.set_shader_parameter("aspect_left", float(IXEN.get_width()) / IXEN.get_height())
	mat.set_shader_parameter("aspect_right", float(OLU.get_width()) / OLU.get_height())
	mat.set_shader_parameter("giant_height", GIANT_HEIGHT)
	# Fewer steps where the GPU is small.
	var small := OS.has_feature("web") or OS.has_feature("mobile")
	mat.set_shader_parameter("steps", 96 if small else 160)
	material_override = mat
	set_stage(1.0, 1.0, 1.0)


## Where the opening is: split 0 is the white blanket, 1 the giants home;
## tint 0 white, 1 their colours; form 1 their painted shapes and faces.
func set_stage(split: float, tint: float, form: float) -> void:
	mat.set_shader_parameter("split", split)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("form", form)


## The clouds' light and shadow colours, from the world's look.
func set_colours(lit: Color, shadow: Color) -> void:
	mat.set_shader_parameter("white", lit)
	mat.set_shader_parameter("shade", shadow)


func _process(delta: float) -> void:
	if not still:
		_clock += delta * DRIFT
	mat.set_shader_parameter("clock", _clock)
	# The giants' faces turn to whoever is looking.
	var cam := get_viewport().get_camera_3d()
	if cam:
		mat.set_shader_parameter("face_right", cam.global_basis.x)
		mat.set_shader_parameter("face_up", cam.global_basis.y)
