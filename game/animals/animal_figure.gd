class_name XoriaAnimalFigure
extends MeshInstance3D
## One animal as drawn, or one flock or shoal: built by art/animals/scripts/ and
## posed in the shader. How it moves is XoriaAnimalGait's; this only shows it.

const MODELS := preload("res://assets/art/animals/animals.glb")
const SHADER := preload("res://assets/art/animals/animal.gdshader")
const FLOCK := preload("res://assets/art/animals/flock.gdshader")
## How quickly one pose turns into the next, per second, standing and going.
const EASE := 7.0
const EASE_GOING := 18.0
## Those that swim show through this much water, measured along the view
## (metres), and a whale, which goes deeper, through more.
const SEE_THROUGH := 0.6
const SEE_THROUGH_DEEP := 2.0
const DEEP := 0.5

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

var kind := ""
var is_flock := false
var pose := XoriaAnimalGait.Pose.new()
var _fresh := true


## Every kind that has been built, by name.
static func meshes() -> Dictionary:
	if _meshes.is_empty():
		var scene := MODELS.instantiate()
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(node.name)] = (node as MeshInstance3D).mesh
		scene.free()
	return _meshes


static func _swims(what: String) -> bool:
	var facts: Dictionary = XoriaAnimalKinds.KINDS[what]
	return XoriaAnimalKinds.home(what) == XoriaAnimalKinds.Home.WATER or facts.has("deep")


static func _material_of(what: String) -> ShaderMaterial:
	var flock: Dictionary = XoriaAnimalKinds.KINDS[what].get("flock", {})
	# All that walk share one material, and so do all that swim.
	var deep: bool = XoriaAnimalKinds.KINDS[what].get("deep", 0.0) > DEEP
	var key := what if deep or not flock.is_empty() else ("wet" if _swims(what) else "dry")
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER if flock.is_empty() else FLOCK
		if _swims(what):
			m.set_shader_parameter(&"see_through", SEE_THROUGH_DEEP if deep else SEE_THROUGH)
		for p: String in flock:
			m.set_shader_parameter(p, flock[p])
		_materials[key] = m
	return _materials[key]


func become(what: String) -> void:
	kind = what
	is_flock = XoriaAnimalKinds.is_flock(what)
	mesh = meshes()[what]
	material_override = _material_of(what)
	if is_flock:
		var room: Vector2 = XoriaAnimalKinds.KINDS[what].flock.room
		var wide := room.x * 3.4 + 0.3
		custom_aabb = AABB(Vector3(-wide, -room.y - 0.4, -wide), Vector3(wide, room.y + 0.4, wide) * 2.0)
	else:
		extra_cull_margin = 0.3
	# Flocks and swimmers are too small, too high or under water.
	if is_flock or _swims(what):
		cast_shadow = SHADOW_CASTING_SETTING_OFF


## Eases into a pose, so nothing it does starts or stops at once.
func take(goal: XoriaAnimalGait.Pose, delta: float, moving: bool) -> void:
	if is_flock:
		return
	var k := 1.0 if _fresh or delta <= 0.0 else 1.0 - exp(-(EASE_GOING if moving else EASE) * delta)
	_fresh = false
	pose.legs = pose.legs.lerp(goal.legs, k)
	pose.body = pose.body.lerp(goal.body, k)
	var ripple := goal.flow.y
	pose.flow = pose.flow.lerp(goal.flow, k)
	pose.flow.y = ripple
	pose.rise = lerpf(pose.rise, goal.rise, k)
	pose.pitch = lerpf(pose.pitch, goal.pitch, k)
	pose.roll = lerpf(pose.roll, goal.roll, k)
	set_instance_shader_parameter(&"legs", pose.legs)
	set_instance_shader_parameter(&"body", pose.body)
	set_instance_shader_parameter(&"flow", pose.flow)


## Puts it at a point in board space, facing a heading (radians about up).
func stand(at: Vector3, heading: float) -> void:
	var turn := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, pose.pitch) * Basis(Vector3.FORWARD, pose.roll)
	transform = Transform3D(turn, at + Vector3.UP * pose.rise)


## Tells the shader where the water's surface is (world height).
func in_water(surface: float) -> void:
	if not is_flock:
		set_instance_shader_parameter(&"water", surface)


## Moves a flock's own clock on: seconds, and how far it has scattered (0 to 1).
func flock_at(seconds: float, scattered: float) -> void:
	set_instance_shader_parameter(&"moment", Vector2(seconds, scattered))
