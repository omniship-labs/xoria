class_name XoriaWaterWaves
extends Node
## Water that things move: ripples, wakes and splashes in every river, creek,
## pool and in the sea, from the drone's downwash, whoever swims, the animals, the
## reed boats and the falls. Real waves, worked out on the graphics chip by
## water_waves.gdshader over a small square that goes along with the camera, in
## two tiny pictures a frame, so it costs the same however much is going on. While
## nothing stirs nothing is worked out.
##
## Everything is in board space. The water shaders read it through
## water_waves.gdshaderinc.

## The square's side in cells, and a cell's in metres.
const CELLS := 192
const CELL := 0.04
const SIDE := CELLS * CELL
const MOST_PUSHES := 16
## The camera is this near the water for ripples to be worth drawing (metres).
const SEEN_FROM := 11.0
## Nor from beside the cliffs, further below the water than this.
const UNDER := -1.0
## The drone's downwash reaches water this far below it, and is this strong.
const WASH_REACH := 2.4
const WASH := 1.1
const WASH_AHEAD := 0.8
## How hard a fall beats on its pool, and a landing mark shakes the water near it.
const FALLS := 1.6
const MARK := 0.05
## Where to look for water round a spot, in cells of the walk map, nearest first.
const ROUND: Array[Vector2] = [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
	Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]
## Waves are left to run this long after the last push, in seconds.
const DIES_IN := 5.0
## The longest step the waves stay steady over.
## Any longer and the finest waves grow instead of dying down, into a white
## checkerboard. Below 25 frames a second the waves run a little slower instead.
const LONGEST := 0.02

var world: XoriaWorld
var rig: XoriaCameraRig
var animals: XoriaAnimals
var villagers: XoriaVillagers
var walk: XoriaExploreWalk
var reduced_motion := false:
	set(v):
		reduced_motion = v
		if v:
			_rest()

## This step's pushes: x, z, radius, metres of water moved.
var pushes: Array[Vector4] = []
## The square's lowest corner of the square, in whole cells.
var corner := Vector2i.ZERO
var stirring := 0.0
var _pictures: Array[SubViewport] = []
var _looks: Array[ShaderMaterial] = []
var _fresh := true
## Where each body was, how wide and how deep in, by whose it is.
var _bodies := {}
var _seen := {}
var _clock := 0.0
## The feet of the falls that land in water: x, z, half their width.
var _falls: Array[Vector3] = []
var _landed: Array[Vector4] = []
var _handed_out := false


func _init() -> void:
	name = "WaterWaves"


func _ready() -> void:
	# Two pictures, each worked out from the other. The engine draws the inner
	# one first, so every frame takes two short steps and ends in the outer one.
	for i in 2:
		var picture := SubViewport.new()
		picture.size = Vector2i(CELLS, CELLS)
		picture.disable_3d = true
		picture.use_hdr_2d = true  # heights are finer than a colour, and go below 0
		picture.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		picture.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_pictures.append(picture)
	add_child(_pictures[1])
	_pictures[1].add_child(_pictures[0])
	for i in 2:
		var look := ShaderMaterial.new()
		look.shader = preload("res://game/world/water_waves.gdshader")
		look.set_shader_parameter("before", _pictures[1 - i].get_texture())
		look.set_shader_parameter("cells", float(CELLS))
		look.set_shader_parameter("cell", CELL)
		var all := ColorRect.new()
		all.size = Vector2(CELLS, CELLS)
		all.material = look
		_pictures[i].add_child(all)
		_looks.append(look)
	_rest()
	if world:
		world.pushed.connect(func(at: Vector3) -> void:
			var spot := world.board.global_transform.affine_inverse() * at
			_landed.append(Vector4(spot.x, spot.z, 0.35, -MARK)))


## Gives the picture of the waves to every water material, and finds the falls.
## Once, at the first ripple: by then every land is there.
func _hand_out() -> void:
	_handed_out = true
	var done := {}
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var look := mi.get_active_material(i) as ShaderMaterial
			if look and look.shader and not done.has(look) and look.shader.code.contains("water_waves.gdshaderinc"):
				look.set_shader_parameter("waves_picture", _pictures[1].get_texture())
			done[look] = true
	_find_falls()


## Every spray over water marks where a fall lands (waterfall.gd).
func _find_falls() -> void:
	var to_board := world.board.global_transform.affine_inverse()
	for spray: GPUParticles3D in world.lands.find_children("spray*", "GPUParticles3D", true, false):
		var at := to_board * spray.global_position
		if not is_nan(surface_at(Vector2(at.x, at.z))):
			var wide: Vector3 = (spray.process_material as ParticleProcessMaterial).emission_box_extents
			_falls.append(Vector3(at.x, at.z, wide.x))


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"xoria_waves_at", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"xoria_drone", Vector4(0, -1000, 0, 0))


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if world == null or rig == null or delta <= 0.0:
		return
	# Falls and flocks part round the drone with reduced motion too.
	RenderingServer.global_shader_parameter_set(&"xoria_drone",
		Vector4(rig.camera.global_position.x, rig.camera.global_position.y, rig.camera.global_position.z, 1.0))
	if reduced_motion:
		return
	_clock += delta
	var eye := world.board.global_transform.affine_inverse() * rig.camera.global_transform
	if eye.origin.y > SEEN_FROM or eye.origin.y < UNDER:
		_rest()
		return
	if not _handed_out:
		_hand_out()
	var before := corner
	corner = corner_for(eye)
	gather(eye.origin, delta)
	if not pushes.is_empty():
		stirring = DIES_IN
	elif stirring > 0.0:
		stirring -= delta
		if stirring <= 0.0:
			_rest()
	if stirring > 0.0:
		_step(corner - before, delta)


## The square lies ahead of the camera, where it looks down onto the ground,
## and moves in whole cells, so waves stay where they are in the world.
static func corner_for(eye: Transform3D) -> Vector2i:
	var ahead := -eye.basis.z
	var flat := Vector2(ahead.x, ahead.z)
	var far := SIDE * 0.32
	if ahead.y < -0.05:
		far = minf(far, eye.origin.y / -ahead.y * flat.length())
	var middle := Vector2(eye.origin.x, eye.origin.z) + (flat.normalized() * far if flat.length() > 0.01 else Vector2.ZERO)
	return Vector2i((middle / CELL).floor()) - Vector2i.ONE * (CELLS / 2)


func _step(moved: Vector2i, delta: float) -> void:
	var list := PackedVector4Array()
	for push in pushes.slice(0, MOST_PUSHES):
		list.append(Vector4(push.x - corner.x * CELL, push.y - corner.y * CELL, push.z, push.w))
	var count := list.size()
	list.resize(MOST_PUSHES)
	_looks[0].set_shader_parameter("pushes", list)
	_looks[0].set_shader_parameter("count", count)
	_looks[0].set_shader_parameter("moved", Vector2(moved))
	_looks[0].set_shader_parameter("still", _fresh)
	_looks[1].set_shader_parameter("still", false)
	_fresh = false
	for i in 2:
		_looks[i].set_shader_parameter("seconds", minf(delta * 0.5, LONGEST))
		_pictures[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	# The square in world space (the board only ever scales and moves).
	var corner_at := world.board.global_transform * Vector3(corner.x * CELL, 0, corner.y * CELL)
	RenderingServer.global_shader_parameter_set(&"xoria_waves_at", Vector4(corner_at.x, corner_at.z,
		1.0 / (SIDE * world.board.global_transform.basis.get_scale().x), 1.0))


## Flat water, and nothing to work out.
func _rest() -> void:
	stirring = 0.0
	_fresh = true
	_bodies.clear()
	RenderingServer.global_shader_parameter_set(&"xoria_waves_at", Vector4.ZERO)


## Everything that pushes water near the camera in this step.
func gather(eye: Vector3, delta: float) -> void:
	pushes.clear()
	_seen.clear()
	# A little ahead, where the player sees it.
	var ahead := -rig.camera.global_basis.z
	ahead.y = 0.0
	_wash(eye + ahead.normalized() * WASH_AHEAD, delta)
	if walk and walk.active and walk.walker:
		_body(&"walker", walk.walker.shown(), 0.16, 0.12, 0.5)
	if animals:
		for i in animals.figures.size():
			var fig := animals.figures[i]
			if fig.is_flock or not fig.visible or pushes.size() >= MOST_PUSHES:
				continue
			# Its berth is the room it needs, so as long as it is; a whale has none of its own.
			var kind := animals.brains[i].kind
			var long := float(kind.get("berth", 1.2 if kind.has("deep") else 0.2))
			_body(i, fig.position, clampf(long * 0.3, 0.09, 0.6), clampf(long * 0.5, 0.1, 0.35), 0.35)
	if villagers:
		for boat: Dictionary in villagers.props.boats:
			_body(boat.node, (boat.node as Node3D).position, 0.12, 0.06, 0.3)
		# Nobody wades but on the cove's beach, where the wash runs round their feet.
		for i in villagers.figures.size():
			var fig: Node3D = villagers.figures[i]
			if villagers.brains[i].land == 5 and fig.visible and pushes.size() < MOST_PUSHES - 1:
				_body("v%d" % i, fig.position, 0.1, 0.04, 0.3)
	for foot in _falls:
		if Rect2(Vector2(corner) * CELL, Vector2.ONE * SIDE).has_point(Vector2(foot.x, foot.y)) and pushes.size() < MOST_PUSHES:
			# Where a fall lands it beats on the pool, here and there across its foot.
			var beat := sin(_clock * 21.0 + foot.x) * sin(_clock * 13.0)
			pushes.append(Vector4(foot.x + sin(_clock * 7.0) * foot.z, foot.y + cos(_clock * 5.0) * 0.1, 0.12, FALLS * beat * delta))
	pushes.append_array(_landed)
	_landed.clear()
	for who in _bodies.keys():
		if not _seen.has(who):
			_bodies.erase(who)


## Air the drone throws down dents the water in gusts: harder the lower it is.
func _wash(eye: Vector3, delta: float) -> void:
	var under := surface_at(Vector2(eye.x, eye.z))
	if is_nan(under):
		return
	var above := eye.y - under
	if above > WASH_REACH or above < -0.2:
		return
	var hard := pow(1.0 - clampf(above / WASH_REACH, 0.0, 1.0), 2.0)
	var wide := 0.1 + 0.05 * above
	for k in 3:
		# Gusts wander round below it, each coming and going in its own time.
		var turn := _clock * (1.3 + 0.7 * k) + TAU / 3.0 * k
		var gust := sin(_clock * (15.0 + 2.5 * k))
		pushes.append(Vector4(eye.x + cos(turn) * wide * 1.4, eye.z + sin(turn) * wide * 1.4, wide,
			-WASH * hard * gust * delta))


## A body in or over the water: what it pushed aside where it was falls back in,
## and it pushes the same aside where it is now. `room`: metres of water it lifts
## when all in; `tall`: how far over the surface it no longer touches it.
func _body(who: Variant, at: Vector3, wide: float, room: float, tall: float) -> void:
	var spot := Vector2(at.x, at.z)
	var from := Vector2(corner) * CELL
	if not Rect2(from, Vector2.ONE * SIDE).has_point(spot):
		return
	var top := surface_at(spot, 1)
	if is_nan(top):
		return
	_seen[who] = true
	# All in from a little under the surface down, not at all well over or deep under it.
	var over := at.y - top
	var in_it := clampf(1.0 - over / (tall * 0.5), 0.0, 1.0) * clampf(1.0 + (over + 0.25) / 0.6, 0.0, 1.0)
	# Even one that lies still breathes and bobs.
	var bob := 1.0 + 0.3 * sin(_clock * 3.4 + hash(who) % 7)
	var now := Vector4(spot.x, spot.y, wide, room * in_it * bob)
	var was: Vector4 = _bodies.get(who, now)
	var far := Vector2(was.x, was.y).distance_to(spot)
	if not _bodies.has(who) or far > 1.0:  # it has only just come, so it makes no wave of it
		_bodies[who] = now
		return
	if maxf(was.w, now.w) < 0.0005 or (far < 0.002 and absf(was.w - now.w) < 0.0005):
		return
	_bodies[who] = now
	pushes.append(Vector4(was.x, was.y, wide, -was.w))
	pushes.append(Vector4(now.x, now.y, wide, now.w))


## The water's height at a spot or just beside it, or NAN where there is none.
func surface_at(p: Vector2, look := ROUND.size()) -> float:
	var map := villagers.walk if villagers else null
	if map == null or map.water_heights.is_empty():
		return NAN
	# Narrow creeks and shallow edges have gaps in the map: look a little way round.
	var top := NAN
	for k in look:
		var cell := map.cell_of(p + ROUND[k] * XoriaWalkMap.CELL)
		# Creeks have a height too, though nothing can swim there.
		if cell >= 0 and (map.waters[cell] != 0 or absf(map.water_heights[cell]) > 0.001):
			top = map.water_heights[cell]
			break
	if is_nan(top):
		return NAN
	if XoriaWalkMap.land_at(p) == 5 and world.fields:  # the pirate cove's rises and falls
		top += XoriaSwell.height(p, world.fields.swell_time) * XoriaAnimals.BAY_SWELL
	return top
