class_name XoriaWalkSplash
extends Node3D
## What the water does round a swimmer: drops thrown up as they fall in or climb
## out, and rings running out as they swim. A few meshes used over and over, so
## nothing is made while walking.

const RINGS := 6
const RING_SECONDS := 1.1
## A ring for every so many metres swum.
const EVERY := 0.34

## Whether to draw the rings: not where the water itself moves (XoriaWaterWaves).
var rings := true
var _rings: Array[MeshInstance3D] = []
var _ages := PackedFloat32Array()
var _next := 0
var _swum := 0.0
var _drops: CPUParticles3D


func _init() -> void:
	name = "WalkSplash"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var water := ShaderMaterial.new()
	water.shader = preload("res://game/explore/water_rings.gdshader")
	for i in RINGS:
		var ring := MeshInstance3D.new()
		ring.mesh = plane
		ring.material_override = water
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.layers = XoriaLandShade.KEEP_OUT_LAYER
		ring.visible = false
		add_child(ring)
		_rings.append(ring)
		_ages.append(1.0)
	_drops = CPUParticles3D.new()
	_drops.emitting = false
	_drops.one_shot = true
	_drops.explosiveness = 0.95
	_drops.amount = 18
	_drops.lifetime = 0.6
	_drops.direction = Vector3.UP
	_drops.spread = 38.0
	_drops.gravity = Vector3.DOWN * 9.0
	_drops.initial_velocity_min = 1.2
	_drops.initial_velocity_max = 2.6
	_drops.scale_amount_min = 0.5
	_drops.scale_amount_max = 1.0
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drops.emission_sphere_radius = 0.12
	var drop := SphereMesh.new()
	drop.radius = 0.028
	drop.height = 0.056
	drop.radial_segments = 6
	drop.rings = 3
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.86, 0.95, 0.97)
	drop.material = white
	_drops.mesh = drop
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drops)


func splash(at: Vector3, hard: float) -> void:
	_drops.position = at
	_drops.initial_velocity_max = 1.4 + 1.6 * hard
	_drops.restart()
	ring(at, 0.7 + hard * 0.6)


func ring(at: Vector3, wide: float) -> void:
	if not rings:
		return
	var r := _rings[_next]
	_ages[_next] = 0.0
	_next = (_next + 1) % RINGS
	r.position = at + Vector3.UP * 0.012
	r.scale = Vector3(wide, 1.0, wide)
	r.visible = true
	r.set_instance_shader_parameter(&"age", 0.0)


## They swam this far since the last frame; at is on the surface.
func swim(at: Vector3, far: float) -> void:
	_swum += far
	if _swum >= EVERY:
		_swum = 0.0
		ring(at, 0.75)


func _process(delta: float) -> void:
	for i in RINGS:
		if _ages[i] >= 1.0:
			continue
		_ages[i] = minf(_ages[i] + delta / RING_SECONDS, 1.0)
		_rings[i].set_instance_shader_parameter(&"age", _ages[i])
		_rings[i].visible = _ages[i] < 1.0
