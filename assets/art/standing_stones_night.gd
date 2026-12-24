extends Node3D
## The standing stones follow the game's day and night (decision, 15 Dec).
## By day the stones are dormant, the stargazers sleep and the heath is open
## and low, and the night shows through in the stones' shadows. As night
## falls the change runs over a few seconds: the two stones leaning over the
## cliff wake first, then the runes wake one stone after another round the
## ring, the heather and gorse grow up out of the heath, the hut doors light,
## the telescope comes out, fireflies rise and a mist spills over the cliff
## into the clouds. Witchier (MJ, 24 Dec): pink sparks lift off each stone as
## its runes wake, the rune circle cut in the turf round the slabs lights last,
## once every stone is awake, will-o'-the-wisps drift between the stones and
## over the tarn, and a low violet mist pools inside the ring. At dawn it all
## runs back.
##
## It reads the world's own `night` flag (the theme, or the real sky in the
## Sky theme), so the land has no light of its own. It also answers a landing
## mark (#203): fireflies lift from the heather round the field, the nearest
## stone's runes pulse and the sheep look up.
## standing_stones_post_import.gd adds this node to the land.

## Seconds the whole change takes, dusk or dawn.
const CHANGE_SECONDS := 9.0
const FIREFLY := Color(1.0, 0.9, 0.5)
const SPARK := Color(1.0, 0.45, 0.78)
## When the rune circle lights in the change: after every stone.
const RING_AT := 0.95

## 0 full day, 1 full night; eases toward the world's flag.
var wake := 0.0
## The stones to wake, each with when it wakes in the change (0 first, 1 last).
var _stones: Array[Dictionary] = []
var _bush_materials: Array[ShaderMaterial] = []
var _ground_materials: Array[ShaderMaterial] = []
var _door_materials: Array[ShaderMaterial] = []
var _scope: Node3D
var _fireflies: GPUParticles3D
var _mist: Array[GPUParticles3D] = []
var _wisps: GPUParticles3D
var _ring_mist: GPUParticles3D
var _last_wake := 0.0
var _world: Node
## Seconds since the land was made: the game sets its theme just after, so the
## land takes the first light it sees at once instead of running the change.
var _age := 0.0


func _ready() -> void:
	var land := get_parent()
	for mi: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("stone_") or n.begins_with("edge_stone_") or n.begins_with("fallen_stone_"):
			_stones.append({"node": mi, "at": _order(mi, n), "pulse": 0.0, "lit": false, "ring": false})
		elif n.begins_with("rune_ring"):
			_stones.append({"node": mi, "at": RING_AT, "pulse": 0.0, "lit": false, "ring": true})
		elif n.begins_with("telescope"):
			_scope = mi
		_collect(mi)
	for child in land.get_children():
		if child is GPUParticles3D and String(child.name).begins_with("edge_mist"):
			_mist.append(child)
	_fireflies = land.get_node_or_null("fireflies") as GPUParticles3D
	_wisps = land.get_node_or_null("wisps") as GPUParticles3D
	_ring_mist = land.get_node_or_null("ring_mist") as GPUParticles3D
	_world = _find_world()
	wake = 1.0 if _is_night() else 0.0
	_last_wake = wake
	for s in _stones:
		s.lit = wake > 0.5
	_apply()


## When a stone wakes: the leaning edge stones first, the ring round from the
## south, the fallen stone last and faintly.
func _order(mi: MeshInstance3D, n: String) -> float:
	if n.begins_with("edge_stone_"):
		return 0.0
	if n.begins_with("fallen_stone_"):
		return 1.0
	var p := mi.position
	# Godot axes: north is -z. Round from the south, clockwise seen from above.
	var a := fposmod(atan2(-p.z, p.x) + PI / 2.0, TAU)
	return 0.12 + 0.8 * a / TAU


func _collect(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as ShaderMaterial
		if m == null:
			continue
		var name := m.resource_name
		if name.begins_with("bush") and not _bush_materials.has(m):
			_bush_materials.append(m)
		elif name == "ground" and not _ground_materials.has(m):
			_ground_materials.append(m)
		elif name.begins_with("door") and not _door_materials.has(m):
			_door_materials.append(m)


## The node that owns the day and night: the world, a parent with `night`.
func _find_world() -> Node:
	var n := get_parent()
	while n:
		if "night" in n:
			return n
		n = n.get_parent()
	return null


func _is_night() -> bool:
	return bool(_world.get("night")) if _world else false


func _process(delta: float) -> void:
	var goal := 1.0 if _is_night() else 0.0
	var moving := not is_equal_approx(wake, goal)
	_age += delta
	wake = goal if _age < 1.0 else move_toward(wake, goal, delta / CHANGE_SECONDS)
	var pulsing := false
	for s in _stones:
		if s.pulse > 0.0:
			s.pulse = maxf(0.0, s.pulse - delta * 0.8)
			pulsing = true
	if moving or pulsing:
		_apply()


## How awake something is that wakes at `at` in the change: each takes about
## a third of the change, so they follow one another round the ring.
static func stagger(w: float, at: float) -> float:
	var start := at * 0.65
	return smoothstep(start, start + 0.35, w)


func _apply() -> void:
	var rising := wake > _last_wake
	_last_wake = wake
	for s in _stones:
		var mi: MeshInstance3D = s.node
		var w := stagger(wake, s.at) * (0.45 if s.at >= 1.0 else 1.0)
		mi.set_instance_shader_parameter("wake", w)
		mi.set_instance_shader_parameter("pulse", s.pulse)
		if w > 0.4 and not s.lit:
			s.lit = true
			if rising and not s.ring and _age >= 1.0:
				add_child(_sparks(mi))
		elif w < 0.1:
			s.lit = false
	var grown := smoothstep(0.1, 0.9, wake)
	for m in _bush_materials:
		m.set_shader_parameter("grow", grown)
	for m in _ground_materials:
		m.set_shader_parameter("day", 1.0 - smoothstep(0.0, 0.4, wake))
	for m in _door_materials:
		m.set_shader_parameter("lit", smoothstep(0.3, 0.6, wake))
	if _scope:
		var out := smoothstep(0.5, 0.8, wake)
		_scope.visible = out > 0.01
		_scope.scale = Vector3.ONE * maxf(out, 0.01)
	if _fireflies:
		_fireflies.amount_ratio = smoothstep(0.4, 1.0, wake)
		_fireflies.emitting = wake > 0.4
	var edge := stagger(wake, 0.0)
	for m in _mist:
		m.amount_ratio = edge
		m.emitting = edge > 0.05
	var deep := smoothstep(0.55, 1.0, wake)
	for p in [_wisps, _ring_mist]:
		if p:
			p.amount_ratio = deep
			p.emitting = deep > 0.02


## A mark has landed (#203): fireflies lift from the heather round the field,
## the nearest stone's runes pulse, by day as well (a stone stirs in its
## sleep).
func mark_landed(_field: int, _mark: Node3D, pose: Transform3D) -> void:
	var at := pose.origin
	var nearest: Dictionary = {}
	var best := INF
	for s in _stones:
		if s.ring:
			continue
		var d := (s.node as Node3D).position.distance_to(at)
		if d < best:
			best = d
			nearest = s
	if not nearest.is_empty():
		nearest.pulse = 1.0 if wake > 0.5 else 0.5
	add_child(_lift(at + pose.basis.y.normalized() * 0.15))
	_apply()


## A burst of fireflies (or, by day, pale moths) rising from round the field.
func _lift(at: Vector3) -> GPUParticles3D:
	var kick := ParticleProcessMaterial.new()
	kick.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	kick.emission_ring_axis = Vector3.UP
	kick.emission_ring_radius = 1.7
	kick.emission_ring_inner_radius = 1.2
	kick.emission_ring_height = 0.05
	kick.direction = Vector3.UP
	kick.spread = 40.0
	kick.initial_velocity_min = 0.4
	kick.initial_velocity_max = 0.9
	kick.gravity = Vector3(0, 0.08, 0)
	kick.turbulence_enabled = true
	kick.turbulence_noise_strength = 1.2
	kick.turbulence_noise_scale = 1.4
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	kick.color_ramp = ramp
	var puff := _glow_particles("lift", 0.07 if wake > 0.5 else 0.09, FIREFLY if wake > 0.5 else Color(0.95, 0.93, 0.86))
	puff.position = at
	puff.amount = 22
	puff.lifetime = 3.2
	puff.emitting = false  # a new one starts switched on, and then never says it finished
	puff.one_shot = true
	puff.explosiveness = 0.8
	puff.process_material = kick
	puff.emitting = true
	puff.finished.connect(puff.queue_free)
	return puff


## Pink sparks lifting off a stone as its runes wake, up its face and away.
func _sparks(stone: MeshInstance3D) -> GPUParticles3D:
	var tall := stone.get_aabb().size.y if stone.mesh else 2.0
	var rise := ParticleProcessMaterial.new()
	rise.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rise.emission_box_extents = Vector3(0.35, tall * 0.35, 0.3)
	rise.direction = Vector3.UP
	rise.spread = 25.0
	rise.initial_velocity_min = 0.3
	rise.initial_velocity_max = 0.8
	rise.gravity = Vector3(0, 0.15, 0)
	rise.turbulence_enabled = true
	rise.turbulence_noise_strength = 0.8
	rise.turbulence_noise_scale = 1.2
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	rise.color_ramp = ramp
	var burst := _glow_particles("sparks", 0.05, SPARK)
	burst.position = stone.position + Vector3(0, tall * 0.45, 0)
	burst.amount = 26
	burst.lifetime = 2.6
	burst.emitting = false  # a new one starts switched on, and then never says it finished
	burst.one_shot = true
	burst.explosiveness = 0.6
	burst.process_material = rise
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
	return burst


## Small soft dots, glowing at night.
static func _glow_particles(name: String, size: float, colour: Color) -> GPUParticles3D:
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
	var p := GPUParticles3D.new()
	p.name = name
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 8, 12))
	return p
