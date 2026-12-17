class_name XoriaCloudFloor
extends MeshInstance3D
## A flat, mottled sheet of cloud under the island, where the volumetric cloud
## sea used to be: one quad with one small noise texture, so it costs almost
## nothing. It hides the feet of the mountains and gives the island something
## to float over. The cloud sea can come back later in its place.

## Where the sheet lies: under the island's point, over the mountains' feet.
const HEIGHT := -30.0
## How far it reaches, past the farthest mountain.
const REACH := 700.0

var mat := StandardMaterial3D.new()


func _init() -> void:
	name = "CloudFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(REACH, REACH)
	mesh = plane
	position = Vector3(0, HEIGHT, -12)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 0.012
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.8, 0.82, 0.88))
	ramp.set_color(1, Color(1, 1, 1))
	tex.color_ramp = ramp
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.uv1_scale = Vector3(5, 5, 1)
	mat.disable_fog = true
	material_override = mat


## The cloud's light colour, from the world's look.
func set_colour(lit: Color) -> void:
	mat.albedo_color = lit
