extends RefCounted
## The koi of the blossom hills (decision, 24 Dec): ten in the stream and six in
## the pond, in the colours koi are bred in. One mesh and one draw; koi.gdshader
## swims them. blossom_hills_post_import.gd adds them to the land.

const SHADER := preload("res://assets/art/koi.gdshader")
## Where each swims: see swims in koi.gdshader. The stream's stretches overlap,
## so there is nearly always a koi wherever you look.
const STREAM: Array[Vector4] = [
	Vector4(-3.4, 0.7, 0.0, 0.9), Vector4(-3.0, 1.0, 2.6, 1.05), Vector4(-2.0, 1.1, 4.4, 0.85),
	Vector4(-1.0, 1.2, 1.2, 1.1), Vector4(-0.3, 0.9, 3.7, 0.9), Vector4(0.9, 1.2, 5.6, 1.0),
	Vector4(1.8, 1.0, 0.6, 0.8), Vector4(3.0, 1.2, 2.2, 1.1), Vector4(3.8, 1.0, 4.9, 0.9),
	Vector4(4.6, 0.9, 3.2, 1.0),
]
const POND: Array[Vector4] = [
	Vector4(1.55, 0.8, 0.0, 1.25), Vector4(1.4, 0.7, 2.2, 1.1), Vector4(1.6, 0.85, 4.1, 1.3),
	Vector4(0.8, 0.45, 1.0, 1.15), Vector4(0.9, 0.5, 3.3, 1.0), Vector4(0.7, 0.4, 5.2, 1.2),
]
## Orange-red, red, gold, white, ink and amber; alpha is how much of the fish
## its colour covers.
const COATS: Array[Color] = [
	Color(0.86, 0.2, 0.06, 0.55), Color(0.9, 0.36, 0.06, 1.0), Color(0.8, 0.1, 0.05, 0.4),
	Color(0.95, 0.58, 0.12, 1.0), Color(0.86, 0.2, 0.06, 0.7), Color(0.9, 0.86, 0.78, 1.0),
	Color(0.12, 0.12, 0.16, 0.45), Color(0.92, 0.42, 0.08, 0.6),
]
## Its outline from nose (-0.5) to tail: along, half its width, half its height.
const BODY: Array[Vector3] = [
	Vector3(-0.5, 0.012, 0.012), Vector3(-0.44, 0.06, 0.055), Vector3(-0.3, 0.1, 0.09),
	Vector3(-0.1, 0.112, 0.105), Vector3(0.12, 0.08, 0.075), Vector3(0.3, 0.035, 0.04),
]
const ROUND := 6


static func make() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var swims := PackedVector4Array(STREAM + POND)
	for i in swims.size():
		_fish(st, i, COATS[i % COATS.size()])
	var look := ShaderMaterial.new()
	look.resource_name = "koi"
	look.shader = SHADER
	look.set_shader_parameter(&"swims", swims)
	look.set_shader_parameter(&"in_stream", STREAM.size())
	st.set_material(look)
	var koi := MeshInstance3D.new()
	koi.name = "koi"
	koi.mesh = st.commit()
	koi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	koi.custom_aabb = AABB(Vector3(-5.0, -0.5, -5.8), Vector3(4.8, 0.7, 16.0))
	return koi


static func _fish(st: SurfaceTool, i: int, coat: Color) -> void:
	st.set_uv2(Vector2(i, 0))
	st.set_color(coat)
	for r in BODY.size() - 1:
		for k in ROUND:
			var a := _round(r, k)
			var b := _round(r, k + 1)
			var c := _round(r + 1, k + 1)
			var d := _round(r + 1, k)
			for corner: Array in [a, b, c, a, c, d]:
				_corner(st, corner[0], corner[1])
	# The tail in two lobes, spread flat so it shows from above, and two fins.
	for side in [-1.0, 1.0]:
		_leaf(st, [Vector3(0.0, 0.0, 0.26), Vector3(side * 0.15, 0.0, 0.56), Vector3(side * 0.02, 0.0, 0.45)])
		_leaf(st, [Vector3(side * 0.08, -0.02, -0.26), Vector3(side * 0.24, -0.03, -0.12), Vector3(side * 0.09, -0.02, -0.12)])


static func _round(ring: int, k: int) -> Array:
	var o := BODY[ring]
	var a := TAU * k / ROUND
	var at := Vector3(cos(a) * o.y, sin(a) * o.z, o.x)
	return [at, Vector3(cos(a) / o.y, sin(a) / o.z, 0.0).normalized()]


## A thin fin, drawn from above only: nobody sees them from under the water.
static func _leaf(st: SurfaceTool, points: Array) -> void:
	var a: Vector3 = points[0]
	var up: float = ((points[2] as Vector3) - a).cross((points[1] as Vector3) - a).y  # Godot's front is clockwise
	if up < 0.0:
		points = [a, points[2], points[1]]
	for p: Vector3 in points:
		_corner(st, p, Vector3.UP)


static func _corner(st: SurfaceTool, at: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(at + Vector3.DOWN)  # kept a metre under the ground; the shader puts it in the water
