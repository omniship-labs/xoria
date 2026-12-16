class_name XoriaLandNight
extends Node3D
## A land's own lights at night: lanterns that glow and flicker, and
## fireflies drifting over it. Each land has its own mix (LOOKS), so night
## feels different from one land to the next. Everything fades in over a few
## seconds at dusk and out at dawn, following the world's `night` flag (the
## Dark theme, or the real sky in the Sky theme). The world adds one of these
## to each land that has a look here; lands with a night of their own (the
## standing stones) are left alone.

## Seconds a dusk or dawn takes.
const CHANGE_SECONDS := 4.0
const LANTERN := Color(1.0, 0.72, 0.38)
const FIREFLY := Color(0.86, 1.0, 0.45)

## Each land's lights, in the land's own metres (the land is 12 m across,
## centred on 0; fields sit at -4, 0 and 4). A lantern is
## [position, height of its post]; fireflies drift over a box
## [centre, half size].
const LOOKS := {
	# A woodcutter's lanterns on the forest lanes, and fireflies in the ferns.
	"pine_wood": {
		"lanterns": [[Vector3(-0.3, 0.0, -2.0), 0.7], [Vector3(2.0, 0.0, 0.2), 0.7]],
		"fireflies": [Vector3(0.0, 0.8, 0.0), Vector3(5.6, 0.7, 5.6)],
		"firefly_count": 48,
	},
}

## 0 full day, 1 full night; eases toward the world's flag.
var lit := 0.0
var _world: Node
var _lights: Array[OmniLight3D] = []
var _glass: Array[StandardMaterial3D] = []
var _fireflies: GPUParticles3D
var _clock := 0.0
## Seconds since the land was made: the first light it sees is taken at once.
var _age := 0.0


static func has_look(key: String) -> bool:
	return LOOKS.has(key)


## The night lights for a land, or null if it has none here.
static func make(key: String) -> XoriaLandNight:
	if not LOOKS.has(key):
		return null
	var n := XoriaLandNight.new()
	n.name = "night_lights"
	n.build(LOOKS[key])
	return n


func build(look: Dictionary) -> void:
	for l in look.get("lanterns", []):
		_add_lantern(l[0], l[1])
	if look.has("fireflies"):
		_fireflies = _make_fireflies(look.fireflies[0], look.fireflies[1], look.get("firefly_count", 32))
		add_child(_fireflies)


func _ready() -> void:
	var n := get_parent()
	while n and not ("night" in n):
		n = n.get_parent()
	_world = n
	lit = 1.0 if _is_night() else 0.0
	_apply()


func _is_night() -> bool:
	return bool(_world.get("night")) if _world else false


func _process(delta: float) -> void:
	_age += delta
	_clock += delta
	var goal := 1.0 if _is_night() else 0.0
	lit = goal if _age < 1.0 else move_toward(lit, goal, delta / CHANGE_SECONDS)
	_apply()


func _apply() -> void:
	for i in _lights.size():
		# Each flame flickers on its own beat.
		var flicker := 0.9 + 0.06 * sin(_clock * 7.3 + i * 2.1) + 0.04 * sin(_clock * 13.1 + i)
		_lights[i].light_energy = 1.6 * lit * flicker
		_lights[i].visible = lit > 0.01
		_glass[i].emission_energy_multiplier = 3.0 * lit * flicker
	if _fireflies:
		_fireflies.amount_ratio = smoothstep(0.3, 1.0, lit)
		_fireflies.emitting = lit > 0.3


## A dark wooden post with a lantern hanging from it, lit from inside.
func _add_lantern(at: Vector3, height: float) -> void:
	var lantern := Node3D.new()
	lantern.name = "lantern_%d" % _lights.size()
	lantern.position = at
	add_child(lantern)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.24, 0.17, 0.12)
	var post := MeshInstance3D.new()
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.06, height, 0.06)
	post.mesh = post_mesh
	post.material_override = wood
	post.position.y = height * 0.5
	lantern.add_child(post)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.3, 0.22, 0.12)
	glass.emission_enabled = true
	glass.emission = LANTERN
	var flame := MeshInstance3D.new()
	var flame_mesh := BoxMesh.new()
	flame_mesh.size = Vector3(0.14, 0.18, 0.14)
	flame.mesh = flame_mesh
	flame.material_override = glass
	flame.position.y = height + 0.02
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = LANTERN
	light.omni_range = 2.6
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position.y = height + 0.05
	lantern.add_child(light)
	_lights.append(light)
	_glass.append(glass)


## Small glowing dots that wander slowly over a box.
static func _make_fireflies(centre: Vector3, half: Vector3, count: int) -> GPUParticles3D:
	var dot := GradientTexture2D.new()
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_color = FIREFLY
	look.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	quad.material = look
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = half
	drift.direction = Vector3(0, 1, 0)
	drift.spread = 180.0
	drift.initial_velocity_min = 0.05
	drift.initial_velocity_max = 0.2
	drift.gravity = Vector3.ZERO
	drift.turbulence_enabled = true
	drift.turbulence_noise_strength = 0.6
	drift.turbulence_noise_speed_random = 0.4
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.6, 0.85, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2),
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = blink
	drift.color_ramp = ramp
	var p := GPUParticles3D.new()
	p.name = "fireflies"
	p.position = centre
	p.amount = count
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.process_material = drift
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(-half - Vector3.ONE, (half + Vector3.ONE) * 2.0)
	return p
