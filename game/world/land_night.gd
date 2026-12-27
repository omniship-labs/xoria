class_name XoriaLandNight
extends Node3D
## A land's own lights at night: lanterns, glowing windows and embers,
## fireflies and other sparkles, each land with its own mix (LOOKS), so night
## feels different from one land to the next. Everything fades in over a few
## seconds at dusk and out at dawn, following the world's `night` flag (the
## Dark theme, or the real sky in the Sky theme). The world adds one of these
## to each land that has a look here; lands with a night of their own (the
## standing stones) are left alone.

## Seconds a dusk or dawn takes.
const CHANGE_SECONDS := 4.0
## A lamp a hand can reach (a lantern on a post, or a lantern glow no higher
## than this over the ground) is lit one by one at dusk: by the land's
## lamplighter when one is on their way (tend()), otherwise by itself, one
## after another this many seconds apart.
const LAMP_REACH := 2.5
const LAMPS_APART := 0.8
## Someone on their way may take this long before the lamps light by
## themselves after all, and a lamp takes this long to come up once lit.
const TENDED_FOR := 45.0
const LAMP_RISES := 1.2
const LANTERN := Color(1.0, 0.72, 0.38)
const WINDOW := Color(1.0, 0.78, 0.45)
const EMBER := Color(1.0, 0.45, 0.16)
const FIREFLY := Color(0.86, 1.0, 0.45)
const FROST := Color(0.85, 0.93, 1.0)
const SEA_GLOW := Color(0.3, 0.85, 1.0)
const SPORE := Color(0.45, 1.0, 0.8)

## Each land's lights, in the land's own metres (the land is 12 m across,
## centred on 0; fields sit at -4, 0 and 4; some scenery lies beyond).
## - lanterns: [position on the ground, post height]
## - glows: [position, colour, light range (0 = no light), bulb size (0 = none)]
## - sparkles: [centre, half size, colour, count, dot size]: fireflies and kin
## - sparks: [position]: embers rising from a fire or a forge
## - aurora: [centre, width]: a ribbon of northern lights in the sky
const LOOKS := {
	# A woodcutter's lanterns on the forest lanes, and fireflies in the ferns.
	"pine_wood": {
		"lanterns": [[Vector3(-0.3, 0.0, -2.0), 0.7], [Vector3(2.0, 0.0, 0.2), 0.7]],
		"sparkles": [[Vector3(0.0, 0.8, 0.0), Vector3(5.6, 0.7, 5.6), FIREFLY, 48, 0.12]],
	},
	# Moonlit snow glitters, the ice hall's windows glow, and northern lights
	# ripple over the peaks.
	"snowy_ridge": {
		"glows": [[Vector3(-3.6, 1.0, -6.0), WINDOW, 3.0, 0.0]],
		"sparkles": [[Vector3(0.0, 0.12, 0.0), Vector3(5.8, 0.08, 5.8), FROST, 90, 0.05]],
		"aurora": [Vector3(0.0, 9.0, -13.0), 18.0],
	},
	# Lanterns hang from the rope bridges between the pillars, and the pool
	# under the falls glows faintly.
	"cliff_falls": {
		"glows": [
			[Vector3(-2.0, 8.3, -4.0), LANTERN, 2.6, 0.12], [Vector3(2.0, 6.3, 0.0), LANTERN, 2.6, 0.12],
			[Vector3(-4.0, 5.5, 2.0), LANTERN, 2.6, 0.12], [Vector3(2.0, 3.9, 4.0), LANTERN, 2.6, 0.12],
			[Vector3(2.4, 2.2, -9.0), SEA_GLOW, 3.5, 0.0],
		],
		"sparkles": [[Vector3(0.0, 2.0, 0.0), Vector3(5.5, 1.5, 5.5), FIREFLY, 24, 0.1]],
	},
	# The Old Engine glows like a forge, its sparks fly, and the crew's work
	# lamps light the yard.
	"rust_wastes": {
		"glows": [
			[Vector3(-7.17, 2.0, -1.8), EMBER, 4.0, 0.25], [Vector3(-10.45, 2.4, -1.5), LANTERN, 2.5, 0.1],
			[Vector3(0.2, 1.8, -5.6), LANTERN, 3.0, 0.1],
		],
		"sparks": [Vector3(-8.15, 1.8, -1.3)],
	},
	# Cottage windows and the bakery's oven glow, the village lamps come on and
	# a lantern hangs on the Bell Mill's stage.
	"village_green": {
		"glows": [
			[Vector3(1.5, 1.55, -2.6), LANTERN, 2.5, 0.1], [Vector3(-1.9, 1.55, 2.6), LANTERN, 2.5, 0.1],
			[Vector3(-5.2, 0.9, -2.6), EMBER, 2.2, 0.0], [Vector3(-5.0, 0.7, 5.7), WINDOW, 2.0, 0.0],
			[Vector3(-4.95, 1.0, 1.2), WINDOW, 2.2, 0.0], [Vector3(5.51, 1.42, -4.49), LANTERN, 2.8, 0.12],
		],
	},
	# A bonfire on the beach, lanterns on the ships, and the sea sparkles blue
	# where the surf breaks.
	"pirate_cove": {
		"glows": [
			[Vector3(-4.3, 0.35, 3.4), EMBER, 3.5, 0.2], [Vector3(10.2, 1.4, -1.6), LANTERN, 2.5, 0.1],
			[Vector3(9.4, 1.3, 1.5), LANTERN, 2.5, 0.1], [Vector3(11.6, 3.2, 4.2), LANTERN, 2.5, 0.1],
		],
		"sparks": [Vector3(-4.3, 0.5, 3.4)],
		"sparkles": [[Vector3(0.5, 0.18, 0.0), Vector3(5.5, 0.06, 5.8), SEA_GLOW, 110, 0.07]],
	},
	# The garden's stone lanterns are lit, and fireflies hover over the stream.
	"blossom_hills": {
		"glows": [
			[Vector3(2.1, 0.57, -2.0), LANTERN, 2.4, 0.09], [Vector3(2.1, 0.49, 2.0), LANTERN, 2.4, 0.09],
			[Vector3(2.1, 0.64, -5.6), LANTERN, 2.4, 0.09], [Vector3(-5.95, 0.67, -2.0), LANTERN, 2.4, 0.09],
			[Vector3(-5.95, 0.59, 2.0), LANTERN, 2.4, 0.09],
		],
		"sparkles": [[Vector3(-2.3, 0.6, 0.5), Vector3(1.8, 0.5, 5.5), FIREFLY, 40, 0.11]],
	},
	# Glowing mushrooms dot the ruins, spores drift, and the river and pool
	# under the hidden fall glow from below.
	"jungle_falls": {
		"glows": [
			[Vector3(4.6, 0.15, 0.3), SEA_GLOW, 3.0, 0.0], [Vector3(-2.25, 0.15, -1.1), SEA_GLOW, 3.0, 0.0],
			[Vector3(1.3, 0.55, 2.4), SPORE, 1.6, 0.07], [Vector3(-2.2, 0.55, 2.4), SPORE, 1.6, 0.07],
			[Vector3(1.3, 0.55, -1.15), SPORE, 1.6, 0.07], [Vector3(5.3, 0.5, 4.3), SPORE, 0.0, 0.07],
			[Vector3(-5.7, 0.5, 4.9), SPORE, 0.0, 0.07], [Vector3(3.0, 0.5, -5.3), SPORE, 0.0, 0.07],
		],
		"sparkles": [[Vector3(0.0, 1.8, 0.0), Vector3(5.6, 1.2, 5.6), SPORE, 50, 0.08]],
	},
}

## 0 full day, 1 full night; eases toward the world's flag.
var lit := 0.0
var _world: Node
var _lights: Array[OmniLight3D] = []
var _bulbs: Array[StandardMaterial3D] = []
var _particles: Array[GPUParticles3D] = []
## What moves each kind of particle, still to be made (stir_next).
var _unstirred: Array[Dictionary] = []
var _aurora: MeshInstance3D
var _clock := 0.0
## Seconds since the land was made: the first light it sees is taken at once.
var _age := 0.0
## The lamps a hand can reach: where each hangs, in the land's own metres, how
## far it has come up (0 to 1), and whether it has been lit since dusk.
var _lamp_at: Array[Vector3] = []
var _lamp_up := PackedFloat32Array()
var _lamp_on := PackedByteArray()
## Which lamp each light and each bulb belongs to (-1 for none: it follows the
## night as a whole).
var _light_lamp := PackedInt32Array()
var _bulb_lamp := PackedInt32Array()
## Seconds since dusk, and which lamps someone is on their way to light.
var _since_dusk := 0.0
var _tended := PackedByteArray()
var _was_night := false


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
	for g in look.get("glows", []):
		var lamp := -1
		if g[1] == LANTERN and g[3] > 0.0 and is_reachable(g[0]):
			lamp = _new_lamp(g[0])
		_add_glow(self, g[0], g[1], g[2], g[3], lamp)
	for s in look.get("sparkles", []):
		_add_particles(_make_sparkles(s[0], s[1], s[2], s[3], s[4]), _sparkle_drift.bind(s[1]))
	for at in look.get("sparks", []):
		_add_particles(_make_sparks(at), _spark_rise)
	if look.has("aurora"):
		_add_aurora(look.aurora[0], look.aurora[1])


## True when a lantern glow hangs low enough for a hand to light it.
static func is_reachable(at: Vector3) -> bool:
	return at.y <= LAMP_REACH


func _new_lamp(at: Vector3) -> int:
	_lamp_at.append(at)
	_lamp_up.append(0.0)
	_lamp_on.append(0)
	_tended.append(0)
	return _lamp_at.size() - 1


## How many lamps a hand can reach.
func lamp_count() -> int:
	return _lamp_at.size()


## Where a lamp hangs, in the land's own metres.
func lamp_at(k: int) -> Vector3:
	return _lamp_at[k]


## True once a lamp has been lit since dusk (or the land was made at night).
func is_lamp_lit(k: int) -> bool:
	return _lamp_on[k] != 0


## Lights a lamp (the lamplighter has reached it).
func light_lamp(k: int) -> void:
	if k >= 0 and k < _lamp_on.size():
		_lamp_on[k] = 1


## Someone is on their way to light these lamps by hand, so they don't light
## themselves (for a while). The others still do.
func tend(lamps: Array) -> void:
	for k: int in lamps:
		if k >= 0 and k < _tended.size():
			_tended[k] = 1


func _ready() -> void:
	var n := get_parent()
	while n and not ("night" in n):
		n = n.get_parent()
	_world = n
	lit = 1.0 if _is_night() else 0.0
	_was_night = _is_night()
	if _was_night:
		_lamp_on.fill(1)
		_lamp_up.fill(1.0)
	_apply()


func _is_night() -> bool:
	return bool(_world.get("night")) if _world else false


func _process(delta: float) -> void:
	_age += delta
	_clock += delta
	var night := _is_night()
	var goal := 1.0 if night else 0.0
	lit = goal if _age < 1.0 else move_toward(lit, goal, delta / CHANGE_SECONDS)
	if night and not _was_night:
		_since_dusk = 0.0
		if _age < 1.0:
			# Made at night: the lamps are already lit.
			_lamp_on.fill(1)
	elif not night and _was_night:
		_lamp_on.fill(0)
		_tended.fill(0)
	_was_night = night
	if night:
		_since_dusk += delta
		for k in _lamp_on.size():
			var wait := TENDED_FOR if _tended[k] != 0 else 0.0
			if _since_dusk >= wait + LAMPS_APART * (k + 1):
				_lamp_on[k] = 1
	for k in _lamp_up.size():
		_lamp_up[k] = move_toward(_lamp_up[k], float(_lamp_on[k]), delta / LAMP_RISES)
	_apply()


## How lit one light or bulb is: its lamp's own light, or the night's.
func _level(lamp: int) -> float:
	return lit if lamp < 0 else minf(lit, _lamp_up[lamp])


func _apply() -> void:
	for i in _lights.size():
		# Each flame flickers on its own beat.
		var flicker := 0.9 + 0.06 * sin(_clock * 7.3 + i * 2.1) + 0.04 * sin(_clock * 13.1 + i)
		var level := _level(_light_lamp[i])
		_lights[i].light_energy = 1.6 * level * flicker
		_lights[i].visible = level > 0.01
	for i in _bulbs.size():
		_bulbs[i].emission_energy_multiplier = 3.0 * _level(_bulb_lamp[i]) \
			* (0.93 + 0.07 * sin(_clock * 5.0 + i * 1.7))
	var shown := smoothstep(0.3, 1.0, lit)
	for p in _particles:
		p.amount_ratio = shown
		p.emitting = lit > 0.3
	if _aurora:
		(_aurora.material_override as ShaderMaterial).set_shader_parameter("strength", shown)
		_aurora.visible = lit > 0.01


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
	_add_glow(lantern, Vector3(0, height + 0.02, 0), LANTERN, 2.6, 0.15,
		_new_lamp(at + Vector3(0, height + 0.02, 0)))


## A light, with a small glowing lamp or ember where it hangs (bulb > 0).
func _add_glow(parent: Node3D, at: Vector3, colour: Color, light_range: float, bulb: float,
		lamp_index: int = -1) -> void:
	if bulb > 0.0:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = colour.darkened(0.7)
		glass.emission_enabled = true
		glass.emission = colour
		var lamp := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = bulb * 0.5
		mesh.height = bulb
		mesh.radial_segments = 8
		mesh.rings = 4
		lamp.mesh = mesh
		lamp.material_override = glass
		lamp.position = at
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(lamp)
		_bulbs.append(glass)
		_bulb_lamp.append(lamp_index)
	if light_range > 0.0:
		var light := OmniLight3D.new()
		light.light_color = colour
		light.omni_range = light_range
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = at + Vector3(0, 0.05, 0)
		parent.add_child(light)
		_lights.append(light)
		_light_lamp.append(lamp_index)


func _add_particles(p: GPUParticles3D, stir: Callable) -> void:
	p.name = "%s_%d" % [p.name, _particles.size()]
	add_child(p)
	_particles.append(p)
	_unstirred.append({"particles": p, "stir": stir})


## Gives the next particles what moves them, and says whether there were any
## left. The graphics driver prepares each kind as it is made and the game
## stands still meanwhile, so the launch does one a frame (XoriaWorld.stir_next).
func stir_next() -> bool:
	if _unstirred.is_empty():
		return false
	var next: Dictionary = _unstirred.pop_front()
	var p: GPUParticles3D = next.particles
	p.process_material = (next.stir as Callable).call()
	XoriaPlainParticles.apply(p)
	return true


static func _dot_quad(colour: Color, size: float) -> QuadMesh:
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
	look.albedo_color = colour
	look.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = look
	return quad


## Small glowing dots that wander slowly over a box, blinking.
static func _make_sparkles(centre: Vector3, half: Vector3, colour: Color, count: int, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "sparkles"
	p.position = centre
	p.amount = count
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.draw_pass_1 = _dot_quad(colour, size)
	p.visibility_aabb = AABB(-half - Vector3.ONE, (half + Vector3.ONE) * 2.0)
	return p


## How they wander and blink.
static func _sparkle_drift(half: Vector3) -> ParticleProcessMaterial:
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = half
	drift.direction = Vector3(0, 1, 0)
	drift.spread = 180.0
	drift.initial_velocity_min = 0.02
	drift.initial_velocity_max = 0.15 if half.y > 0.2 else 0.03
	drift.gravity = Vector3.ZERO
	drift.turbulence_enabled = half.y > 0.2
	drift.turbulence_noise_strength = 0.6
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0.0, 0.2, 0.45, 0.6, 0.85, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2),
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = blink
	drift.color_ramp = ramp
	return drift


## Embers that rise from a fire, glow, and die out.
static func _make_sparks(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "sparks"
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	p.amount = 18
	p.lifetime = 1.6
	p.draw_pass_1 = _dot_quad(EMBER, 0.06)
	p.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	return p


## How they rise and fade.
static func _spark_rise() -> ParticleProcessMaterial:
	var rise := ParticleProcessMaterial.new()
	rise.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	rise.emission_sphere_radius = 0.12
	rise.direction = Vector3(0, 1, 0)
	rise.spread = 25.0
	rise.initial_velocity_min = 0.4
	rise.initial_velocity_max = 1.0
	rise.gravity = Vector3(0, 0.1, 0)
	rise.turbulence_enabled = true
	rise.turbulence_noise_strength = 0.4
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 0.9, 0.6, 1), Color(1, 0.4, 0.1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	rise.color_ramp = ramp
	return rise


## A tall, slowly rippling curtain of green and violet light in the sky.
func _add_aurora(centre: Vector3, width: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(width, 5.0)
	mesh.orientation = PlaneMesh.FACE_Z
	mesh.subdivide_width = 48
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// No haze on it: on added light the haze fills the whole ribbon's rectangle.
uniform float strength = 1.0;
void vertex() {
	VERTEX.z += sin(VERTEX.x * 0.35 + TIME * 0.25) * 1.2 + sin(VERTEX.x * 0.9 - TIME * 0.4) * 0.4;
}
void fragment() {
	float x = UV.x * 9.0;
	float bands = 0.55 + 0.45 * sin(x * 2.3 + TIME * 0.3) * sin(x * 0.7 - TIME * 0.2);
	float fall = pow(1.0 - UV.y, 1.6) * smoothstep(1.0, 0.75, 1.0 - UV.y);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	vec3 colour = mix(vec3(0.2, 1.0, 0.55), vec3(0.6, 0.35, 1.0), smoothstep(0.35, 0.0, UV.y));
	ALBEDO = colour * bands * fall * edge * strength * 0.55;
}
"""
	var look := ShaderMaterial.new()
	look.shader = shader
	_aurora = MeshInstance3D.new()
	_aurora.name = "aurora"
	_aurora.mesh = mesh
	_aurora.material_override = look
	_aurora.position = centre
	_aurora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aurora)
