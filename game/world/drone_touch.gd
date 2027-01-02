class_name XoriaDroneTouch
extends Node3D
## The drone touches the world as it flies low (issue #24), on flights between
## lands and in Explore: grass, crops, leaves and rope bridges lean out of its
## way and swing back (drone_touch.gdshaderinc), it blows up what lies on each
## land's ground, throws spray over water, rocks the rafts it skims and startles
## the shy animals it rushes at. Its wake on the water is XoriaWaterWaves'.
##
## All of it stops when the drone is high up, so the play view pays nothing.

## Full strength this close to what is under it, and none from there (metres).
const FULL := 1.2
const NONE := 3.0
## The swing back comes this long after the drone (seconds), and needs it to
## have moved on this far (metres).
const LAGS := 0.45
const MOVED_ON := 0.9
## It blows things about below this height and above this pace (metres a second).
const BLOWS_BELOW := 1.1
const BLOWS_FROM := 0.9
## Rafts: how near (metres), how far they tip at most (radians), how stiffly
## they come back and how fast that dies down.
const RAFT_NEAR := 1.7
const TIPS := 0.09
const STIFF := 26.0
const DIES := 2.6
## Animals: a drone this near, this low and this fast is a fright, and the same
## one isn't frightened again for a while.
const FRIGHT_NEAR := 1.9
const FRIGHT_BELOW := 2.0
const FRIGHT_FROM := 2.2
const CALMS := 7.0

## What lies on each land's ground to be blown up: its colour, how big a piece
## is, how fast it falls and how many fly.
const LOOSE := [
	[Color(0.46, 0.36, 0.2), 0.8, 1.6, 0.5],   # pine wood: dry needles
	[Color(0.95, 0.97, 1.0), 1.0, 0.9, 1.0],   # snowy ridge: powder snow
	[Color(0.5, 0.6, 0.3), 0.8, 1.4, 0.5],     # cliff falls: bits of grass
	[Color(0.78, 0.45, 0.28), 1.1, 0.7, 0.9],  # rust wastes: red dust
	[Color(0.88, 0.76, 0.42), 0.8, 1.3, 0.6],  # village green: chaff
	[Color(0.9, 0.8, 0.6), 0.9, 2.4, 0.8],     # pirate cove: sand
	[Color(0.98, 0.78, 0.84), 1.0, 0.6, 0.7],  # blossom hills: petals
	[Color(0.36, 0.52, 0.22), 1.0, 1.0, 0.5],  # jungle falls: leaves
	[Color(0.62, 0.44, 0.62), 0.8, 1.3, 0.5],  # standing stones: heather
]

var world: XoriaWorld
var rig: XoriaCameraRig
var waves: XoriaWaterWaves
var animals: XoriaAnimals
## Keeps the bending, drops what flies about and the rocking.
var reduced_motion := false

## How hard it touches things now, 0 to 1.
var strength := 0.0
var _trail := Vector3.ZERO
var _was := Vector3.INF
var _pace := Vector3.ZERO
var _dust: CPUParticles3D
var _spray: CPUParticles3D
var _dust_land := -1
## The speed each raft tips at, for those that are rocking.
var _tipping := {}
## When each animal can be frightened again.
var _calm := {}
var _clock := 0.0


func _init() -> void:
	name = "DroneTouch"
	_dust = _flying(56, 0.9, 0.011)
	_spray = _flying(72, 0.55, 0.01)
	_spray.gravity = Vector3.DOWN * 7.0
	_spray.initial_velocity_min = 0.9
	_spray.initial_velocity_max = 2.0
	_spray.color = Color(0.86, 0.95, 0.97)


## Pieces thrown out to all sides under the drone.
static func _flying(amount: int, seconds: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.amount = amount
	p.lifetime = seconds
	p.lifetime_randomness = 0.4
	p.direction = Vector3.UP
	p.spread = 62.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.45
	p.emission_ring_inner_radius = 0.12
	p.emission_ring_height = 0.02
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var shrinks := Curve.new()
	shrinks.add_point(Vector2(0.0, 0.6))
	shrinks.add_point(Vector2(0.3, 1.0))
	shrinks.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrinks
	var piece := SphereMesh.new()
	piece.radius = size
	piece.height = size * 1.2
	piece.radial_segments = 5
	piece.rings = 2
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	look.roughness = 1.0
	piece.material = look
	p.mesh = piece
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _ready() -> void:
	for p: CPUParticles3D in [_dust, _spray]:
		p.layers = XoriaLandShade.KEEP_OUT_LAYER
		add_child(p)


func _exit_tree() -> void:
	_send(Vector3(0, -1000, 0), 0.0, Vector3(0, -1000, 0), 0.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if world == null or rig == null or delta <= 0.0:
		return  # photo mode has stopped the world: everything holds its pose
	_clock += delta
	var at := world.board.global_transform.affine_inverse() * rig.camera.global_position
	var flies := (rig.is_flying() or rig.is_free()) and not rig.walking
	var below := _under(at)
	if not flies or at.y - below > NONE:
		_rest(at)
	else:
		_touch(at, at.y - below, delta)
	if not _tipping.is_empty():
		_rock(delta)


## Nothing to touch up here.
func _rest(at: Vector3) -> void:
	if strength > 0.0:
		_send(Vector3(0, -1000, 0), 0.0, Vector3(0, -1000, 0), 0.0)
	strength = 0.0
	_was = at
	_trail = at
	_pace = Vector3.ZERO
	_dust.emitting = false
	_spray.emitting = false


func _touch(at: Vector3, high: float, delta: float) -> void:
	if _was == Vector3.INF or _was.distance_to(at) > 3.0:
		# It starts here, or a fade brought it here: nothing was brushed on the way.
		_was = at
		_trail = at
		_pace = Vector3.ZERO
	strength = 1.0 - smoothstep(FULL, NONE, high)
	_pace = _pace.lerp((at - _was) / delta, 1.0 - exp(-10.0 * delta))
	_was = at
	_trail = _trail.lerp(at, 1.0 - exp(-delta / LAGS))
	var board := world.board.global_transform
	_send(board * at, strength, board * _trail,
		strength * smoothstep(0.2, MOVED_ON, _trail.distance_to(at)))
	_blow(at, high)
	var fast := Vector2(_pace.x, _pace.z).length()
	if animals and fast > FRIGHT_FROM and high < FRIGHT_BELOW:
		_frighten(Vector2(at.x, at.z))
	if not reduced_motion:
		_skim_rafts(at, minf(fast / 4.0, 1.0), delta)


static func _send(at: Vector3, push: float, trail: Vector3, back: float) -> void:
	RenderingServer.global_shader_parameter_set(&"xoria_drone_push", Vector4(at.x, at.y, at.z, push))
	RenderingServer.global_shader_parameter_set(&"xoria_drone_trail", Vector4(trail.x, trail.y, trail.z, back))


## The top of whatever is near under the drone; in a gap, the ground there.
func _under(at: Vector3) -> float:
	if maxf(absf(at.x), absf(at.z)) > XoriaTerrainHeights.EDGE:
		return 0.0
	return minf(world.terrain.highest_near(at.x, at.z, 0.6), at.y) if world.terrain else 0.0


## What it blows up from the ground, or from the water.
func _blow(at: Vector3, high: float) -> void:
	var blows := not reduced_motion and rig.depth() <= 0.0 and high < BLOWS_BELOW and _pace.length() > BLOWS_FROM \
		and maxf(absf(at.x), absf(at.z)) < XoriaTerrainHeights.EDGE - 1.0
	var water := waves.surface_at(Vector2(at.x, at.z), 1) if blows and waves else NAN
	var ground := world.room.at(at.x, at.z, at.y).x - XoriaDroneRoom.APART if world.room else 0.0
	# A raft's deck is not water, though there is water under it.
	var wet := not is_nan(water) and at.y - water < BLOWS_BELOW and ground - water < 0.12
	_dust.emitting = blows and not wet and at.y - ground < BLOWS_BELOW
	_spray.emitting = blows and wet
	# A little ahead, so the drone sees it.
	var ahead := _pace.normalized() * 0.9
	if _spray.emitting:
		_spray.position = Vector3(at.x + ahead.x, water + 0.02, at.z + ahead.z)
	if _dust.emitting:
		_dust.position = Vector3(at.x + ahead.x, ground + 0.03, at.z + ahead.z)
		var land := XoriaWalkMap.land_at(Vector2(at.x, at.z))
		if land != _dust_land:
			_dust_land = land
			var loose: Array = LOOSE[land]
			_dust.color = loose[0]
			_dust.scale_amount_max = 1.2 * loose[1]
			_dust.gravity = Vector3.DOWN * loose[2]


## The shy run from it, flocks scatter and the rest look up.
func _frighten(at: Vector2) -> void:
	for i in animals.brains.size():
		if animals.brains[i].position.distance_squared_to(at) < FRIGHT_NEAR * FRIGHT_NEAR \
				and _clock > float(_calm.get(i, 0.0)) and animals.startle(i, at):
			_calm[i] = _clock + CALMS


## The wind under it tips the rafts it skims, away from it.
func _skim_rafts(at: Vector3, pace: float, delta: float) -> void:
	var fields := world.fields
	if fields == null or pace < 0.1:
		return
	var land := XoriaWalkMap.land_at(Vector2(at.x, at.z))
	for mv in range(land * 9, land * 9 + 9):
		if fields.swell(mv) <= 0.0:
			continue
		var off := at - fields.rest_pose(mv).origin
		var near := 1.0 - smoothstep(0.3, RAFT_NEAR, Vector2(off.x, off.z).length())
		if near <= 0.0 or off.y > 2.0:
			continue
		# Down on the side the drone is on.
		var down := Vector2(off.x, off.z).normalized()
		_tipping[mv] = (_tipping.get(mv, Vector2.ZERO) as Vector2) + down * near * pace * TIPS * STIFF * delta


## Rafts tip and come back, like something afloat.
func _rock(delta: float) -> void:
	var fields := world.fields
	for mv: int in _tipping.keys():
		var tip := fields.tips[mv]
		var speed: Vector2 = _tipping[mv]
		for k in 2:  # small steps, so a slow frame can't throw it
			speed = (speed - tip * STIFF * delta * 0.5) * exp(-DIES * delta * 0.5)
			tip += speed * delta * 0.5
		tip = tip.limit_length(TIPS)
		if speed.length() < 0.002 and tip.length() < 0.001:
			fields.tips[mv] = Vector2.ZERO
			_tipping.erase(mv)
			continue
		fields.tips[mv] = tip
		_tipping[mv] = speed
