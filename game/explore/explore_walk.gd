class_name XoriaExploreWalk
extends Node
## Explore's Walk: the player goes about as one of the lands' people, seen from
## just behind, and can walk, run, jump, climb and swim. This puts the parts together:
## who they are (XoriaVillagers.borrow_near), what they stand on (XoriaWalkGround),
## how they move (XoriaWalker), and the camera behind them.
##
## The whole island is theirs to walk, up to its rim.

## How long each frame may go into making the rest of the ground, in milliseconds.
const MAKING := 3.0

## The walk starts at most this far ahead of the drone, in metres.
const FURTHEST_OFF := 20.0

## The point the camera looks at: this far over their feet, plus this share of
## their height. And how far behind it the camera goes.
const EYE := 0.18
const EYE_SHARE := 0.66
const NEAREST := 1.1
const FURTHEST := 5.0
## How far the view turns up and down, in degrees.
const LOOK_UP := 28.0
const LOOK_DOWN := -72.0
## Closer than this the camera starts to rise, by up to so many degrees.
const CLOSE := 1.7
const LIFT := 40.0
const START_PITCH := -17.0
## The camera's own size: it keeps this far from walls, in metres.
const LENS := 0.13
## Things thinner than this (the camera's size included) may pass between.
const THIN := 0.55
## How quickly the view swings round behind them as they turn (per second), and
## how long it leaves the view alone after the player has turned it.
const SWING := 1.3
const LEAVE_ALONE := 1.0
## Back from photo mode the camera eases to its place in this long, in seconds.
const EASE_BACK := 0.6

var world: XoriaWorld
var rig: XoriaCameraRig
var villagers: XoriaVillagers
var controls: XoriaWalkControls
var reduced_motion := false:
	set(v):
		reduced_motion = v
		if walker:
			walker.calm = v

## The water's own waves show where they swim (XoriaWaterWaves).
var water_moves := false:
	set(v):
		water_moves = v
		if splash:
			splash.rings = not v
var ground: XoriaWalkGround
var walker: XoriaWalker
var splash: XoriaWalkSplash
## Notices what earns an achievement on the way.
var deeds: XoriaWalkDeeds
## Walking, whether the camera has got there yet or not.
var active := false
## Photo mode has the camera: whoever they are stands still for the picture.
var paused := false

var yaw := 0.0
var pitch := deg_to_rad(START_PITCH)
var far := 2.5
## Leaves closer to the camera than this are see-through, in metres.
var seen_through_to := 0.0
var _arm := 2.5
var _lift := 0.0
var _eye := Vector3.ZERO
var _since_look := INF
var _lens := SphereShape3D.new()
var _back_t := 1.0
var _back_from := Vector3.ZERO
var _back_yaw := 0.0
var _back_pitch := 0.0
var _last_shown := Vector3.ZERO


func _init() -> void:
	name = "ExploreWalk"
	_lens.radius = LENS


## Can the walk start here: is there someone to be and ground to stand on?
func start() -> bool:
	if active or world == null or rig == null:
		return active
	if ground == null:
		var made := XoriaWalkGround.new()
		world.board.add_child(made)
		if not made.prepare(world, villagers.walk):
			made.queue_free()
			return false
		ground = made
	var who := villagers.borrow_near(drone_looks_at())
	if who < 0:
		return false
	if walker == null:
		walker = XoriaWalker.new()
		walker.ground = ground
		walker.make_room = func(p: Vector3) -> Vector2: return villagers.room_push(p, 0.34)
		world.board.add_child(walker)
		splash = XoriaWalkSplash.new()
		world.board.add_child(splash)
		splash.rings = not water_moves
		walker.splashed.connect(splash.splash)
	walker.figure = villagers.figures[who]
	walker.calm = reduced_motion
	walker.tall = walker.figure.tall
	var b: XoriaVillagerBrain = villagers.brains[who]
	ground.need(villagers.standing_at(who))
	walker.place(ground.inside(villagers.standing_at(who) + Vector3.UP * 0.03), b.heading)
	walker.set_physics_process(true)
	active = true
	paused = false
	yaw = walker.heading
	pitch = deg_to_rad(START_PITCH)
	_arm = far
	_lift = 0.0
	_back_t = 1.0
	_since_look = INF
	_eye = walker.position + Vector3.UP * eye_height()
	_last_shown = walker.position
	rig.enter_walk({"target": _eye, "distance": far, "pitch": START_PITCH, "yaw": rad_to_deg(yaw)})
	return true


## Back to the drone (or out of Explore): they go on with their own life.
func stop() -> void:
	if not active:
		return
	active = false
	paused = false
	walker.set_physics_process(false)
	walker.figure = null
	villagers.give_back()
	_clear_view(0.0)
	rig.leave_walk()


## Photo mode: the drone takes the camera to frame the shot, and gives it back.
func pause() -> void:
	if active and not paused:
		paused = true
		walker.wish = Vector2.ZERO
		_clear_view(0.0)
		rig.leave_walk()


func resume() -> void:
	if not active or not paused:
		return
	paused = false
	rig.stop_glide()
	rig.free_move = Vector3.ZERO
	rig.walking = true
	_back_from = rig.free.position
	_back_yaw = rig.free.yaw
	_back_pitch = rig.free.pitch
	_back_t = 0.0


## Where on the ground the drone looks, not too far ahead of it, in board space.
func drone_looks_at() -> Vector2:
	var from: Vector3 = rig.free.position
	var ahead := Basis.from_euler(Vector3(rig.free.pitch, rig.free.yaw, 0.0)) * Vector3.FORWARD
	var far := minf(maxf(from.y, 0.0) / maxf(-ahead.y, 0.05), FURTHEST_OFF / maxf(Vector2(ahead.x, ahead.z).length(), 0.05))
	var at := ground.inside(from + ahead * far)
	return Vector2(at.x, at.z)


## Leaves between the camera and them are see-through up to this far from the
## camera, in metres (see_through.gdshaderinc); 0 for none.
func _clear_view(until: float) -> void:
	seen_through_to = until
	RenderingServer.global_shader_parameter_set(&"xoria_see_through", until)


func eye_height() -> float:
	return EYE + EYE_SHARE * walker.tall


## True while the camera is still on its way down to them.
func is_arriving() -> bool:
	return active and not paused and rig.is_flying()


func look(turn: Vector2) -> void:
	if turn == Vector2.ZERO:
		return
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch + turn.y, deg_to_rad(LOOK_DOWN), deg_to_rad(LOOK_UP))
	_since_look = 0.0


func zoom(factor: float) -> void:
	far = clampf(far / maxf(factor, 0.01), NEAREST, FURTHEST)


func _process(delta: float) -> void:
	advance(delta, Engine.get_physics_interpolation_fraction())


## Everything between physics steps: what is asked for, the figure, the camera.
func advance(delta: float, share: float = 1.0) -> void:
	if not active:
		return
	ground.build_some(walker.position, MAKING)
	var steering := not paused and not is_arriving()
	if controls:
		look(controls.take_look(delta) if steering else Vector2.ZERO)
		var m := controls.move_vector() if steering else Vector2.ZERO
		walker.wish = Vector2(cos(yaw) * m.x - sin(yaw) * m.y, -sin(yaw) * m.x - cos(yaw) * m.y)
		walker.running = controls.wants_to_run()
	walker.draw_figure(delta, share)
	var at := walker.shown()
	villagers.borrowed_at(at, walker.heading)
	if walker.swimming:
		splash.swim(Vector3(at.x, ground.water_at(Vector2(at.x, at.z), at.y + 1.0), at.z),
			Vector2(at.x - _last_shown.x, at.z - _last_shown.z).length())
	_last_shown = at
	if steering:
		if deeds:
			deeds.see(walker)
		_place_camera(at, delta)


func _place_camera(at: Vector3, delta: float) -> void:
	# Heights are followed softly, so steps and jumps don't shake the view.
	var goal := at + Vector3.UP * eye_height()
	_eye = Vector3(goal.x, lerpf(_eye.y, goal.y, 1.0 - exp(-9.0 * delta)), goal.z)
	_eye.y = clampf(_eye.y, goal.y - 0.6, goal.y + 0.6)
	_since_look += delta
	if _since_look > LEAVE_ALONE and walker.wish.length() > 0.2 and walker.pace() > 0.4:
		# Round behind them as they turn off, but not as they come back.
		var off := wrapf(walker.heading - yaw, -PI, PI)
		yaw = wrapf(yaw + sin(off) * SWING * walker.wish.length() * delta, -PI, PI)
	# With little room behind them the camera goes up instead, to look down on
	# them from closer.
	_lift = lerpf(_lift, 1.0 - clampf(_arm / minf(far, CLOSE), 0.0, 1.0), 1.0 - exp(-4.0 * delta))
	var slant := maxf(pitch - deg_to_rad(LIFT) * _lift, deg_to_rad(LOOK_DOWN))
	var back := Basis.from_euler(Vector3(slant, yaw, 0.0)).z
	var room := _room_behind(_eye, back, far)
	# In at once, so nothing gets between; out again gently.
	_arm = room if room < _arm else lerpf(_arm, room, 1.0 - exp(-4.0 * delta))
	var spot := _eye + back * _arm
	villagers.fade_between(spot, _eye, delta)
	_clear_view(_arm)
	if _back_t < 1.0:
		_back_t = minf(_back_t + delta / EASE_BACK, 1.0)
		var k := smoothstep(0.0, 1.0, _back_t)
		rig.follow_walk(_back_from.lerp(spot, k), lerp_angle(_back_yaw, yaw, k), lerpf(_back_pitch, slant, k))
		return
	rig.follow_walk(spot, yaw, slant)


## How far back the camera can go before something is in the way.
func _room_behind(from: Vector3, back: Vector3, wanted: float) -> float:
	var room := wanted
	var board_xf := world.board.global_transform
	var space := walker.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _lens
	query.collision_mask = XoriaWalkGround.LAYER
	query.transform = Transform3D(Basis.IDENTITY, board_xf * from)
	query.motion = board_xf.basis * (back * wanted)
	var hit := space.cast_motion(query)
	if not hit.is_empty() and hit[0] < 1.0:
		# A lamp post or a trunk passing between is looked past, or the view
		# would jump in and out: only what is thicker brings the camera in.
		query.transform.origin += query.motion
		query.motion = -query.motion
		var from_there := space.cast_motion(query)
		if from_there.is_empty() or not _passes(space, query, wanted, hit[0], from_there[0]):
			room = wanted * hit[0]
	return maxf(room, 0.05)


## True if what the camera's way back met is thin, with clear air behind it up
## to where the camera wants to be. query is the look back from there.
func _passes(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D,
		wanted: float, near: float, far: float) -> bool:
	# Solid things are solid from outside only: a look back that meets nothing
	# started inside one.
	if far >= 1.0 or wanted * (1.0 - near - far) > THIN:
		return false
	# From just behind the thin thing, on to the end.
	var back := query.motion
	query.transform.origin += back * far
	query.motion = -back * far
	var on := space.cast_motion(query)
	return on.is_empty() or on[0] >= 1.0
