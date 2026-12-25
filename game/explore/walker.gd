class_name XoriaWalker
extends CharacterBody3D
## The little person the player walks about as in Explore: walks, runs, jumps,
## climbs and swims over the island's solid ground (XoriaWalkGround). Whatever is
## too steep to walk up can be climbed: rock, trunks, ladders, walls. Moves in physics
## steps; the figure is drawn between them, so it stays smooth on any screen.
## Everything is in board space, metres, for someone about 1 m tall.

const Act = XoriaVillagerFigure.Act

## They landed in the water or left it, or came down on their feet; how hard.
signal splashed(at: Vector3, hard: float)
signal jumped
signal landed(hard: float)

const WALK := 1.5
const RUN := 3.3
const SWIM := 1.35
## How quickly they take up a speed, on the ground, in the air and in water.
const GRIP := 14.0
const AIR_GRIP := 5.0
const WATER_GRIP := 4.0
const GRAVITY := 12.5
## A full jump's height, in metres. Letting go of the button early cuts it.
const JUMP := 0.9
const CUT := 0.45
const FALL_FASTEST := 9.0
## A jump still counts this long after stepping off an edge, and one asked for
## this long before landing happens on landing, in seconds.
const COYOTE := 0.12
const BUFFER := 0.14
## The highest thing they step up onto without a jump, in metres.
const STEP := 0.27
const RADIUS := 0.15
## Their body's height, of someone 1 m tall; tall says how tall they are.
const BODY := 0.92
## How far the water comes up someone 1 m tall when they float, in metres.
const FLOAT := 0.58
## How far the middle of the body is over the water as they lie in it to swim.
const LYING := 0.03
## They swim once they are in this deep, and until it is shallower than the other.
const SWIM_FROM := 0.32
const SWIM_UNTIL := 0.12
## The highest bank they climb out onto, over the water, and how long pushing
## at it takes, in seconds.
const BANK := 0.7
const HEAVE := 0.2
## How far ahead they reach for it, in metres.
const REACH := 0.32
const TURN := 11.0
## How fast they climb, and how much faster for a moment on a jump while they do.
const CLIMB := 1.15
const SPRING := 2.4
const SPRING_FOR := 0.28
## Ground whose normal points up less than this is climbed rather than walked, and
## what leans out over them further than the other can't be held on to.
const STEEP := 0.64
const OVERHANG := -0.45
## How long pushing at a wall takes hold of it, in seconds: a moment on foot, so
## that bumping into a house isn't climbing it, and none in the air.
const GRAB := 0.22
## How long before they take hold again after letting go, in seconds.
const LET_GO := 0.35
## How far they feel for the wall: to take hold of it, and while they hold it.
const FEEL := 0.2
const HOLD := 0.62
## They feel for it with this much of themselves, in metres, at the chest and at
## the hip (shares of their height).
const HAND := 0.09
const CHEST := 0.62
const HIP := 0.28
## How long hauling themselves up over an edge takes, in seconds.
const HAUL := 0.34
## Below this they have fallen out of the world, and are put back.
const LOST := -2.6

var ground: XoriaWalkGround
var figure: XoriaVillagerFigure
## How tall they are, in metres: a child fits where a grown-up doesn't.
var tall := 1.0:
	set(v):
		tall = v
		_capsule.height = BODY * tall
		_holder.position.y = BODY * tall * 0.5
var calm := false
## What is asked for: which way over the ground, up to 1 long, and to run.
var wish := Vector2.ZERO
var running := false
## Adds this much to where they are each step, to make room for others.
var make_room := Callable()

var heading := 0.0
var swimming := false
var climbing := false
## How far they have gone, for their steps.
var walked := 0.0
var _jump_asked := 0.0
var _jump_held := false
var _off_ground := 0.0
var _rising := false
var _heaving := 0.0
var _pushing := 0.0
var _heave_way := Vector2.ZERO
var _bank_way := Vector2.ZERO
## The wall they hold: which way it faces.
var _wall := Vector3.BACK
var _grabbing := 0.0
var _no_grab := 0.0
var _springing := 0.0
## Over an edge: from, to and how far along, 0 to 1 (1 when they aren't).
var _haul_from := Vector3.ZERO
var _haul_to := Vector3.ZERO
var _haul := 1.0
## The ladder they are on (-1 for none), and how far up it, 0 to 1.
var _ladder := -1
var _rung := 0.0
## The tree they are up (-1 for none).
var _tree := -1
## How far the figure leans in to a slope they climb, in radians.
var _tilt := 0.0
var _hand := SphereShape3D.new()
var _safe := Vector3.ZERO
var _surface := 0.0
var _clock := 0.0
## For drawing between two steps.
var _was := Vector3.ZERO
var _shown := Vector3.ZERO
var _wet := 0.0
## What is left to climb of a step up, so the figure rises smoothly.
var _climb := 0.0
var _capsule := CapsuleShape3D.new()
var _holder := CollisionShape3D.new()


func _init() -> void:
	name = "Walker"
	collision_layer = 0
	collision_mask = XoriaWalkGround.LAYER
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.2
	_capsule.radius = RADIUS
	_holder.shape = _capsule
	_hand.radius = HAND
	add_child(_holder)
	tall = 1.0


## Puts them down at a spot.
func place(at: Vector3, facing: float) -> void:
	position = at
	heading = facing
	velocity = Vector3.ZERO
	swimming = false
	_rising = false
	_stop_climbing()
	_no_grab = 0.0
	_haul = 1.0
	_tilt = 0.0
	_safe = at
	_was = at
	_shown = at
	_wet = 0.0
	_climb = 0.0
	_heaving = 0.0
	_jump_asked = 0.0
	wish = Vector2.ZERO


func ask_jump() -> void:
	_jump_asked = BUFFER
	_jump_held = true


func let_go_jump() -> void:
	_jump_held = false


func _physics_process(delta: float) -> void:
	step(delta)


## One physics step.
func step(delta: float) -> void:
	_clock += delta
	_was = position
	_jump_asked = maxf(_jump_asked - delta, 0.0)
	_no_grab = maxf(_no_grab - delta, 0.0)
	if ground:
		ground.need(position)
		ground.ride_swell()
	if _haul < 1.0:
		_haul_on(delta)
	elif climbing or _onto_a_ladder():
		_climb_on(delta)
	elif swimming:
		_swim(delta)
	else:
		_go(delta)
	if not climbing and _haul >= 1.0 and make_room.is_valid():
		var push: Vector2 = make_room.call(position)
		if push != Vector2.ZERO:
			move_and_collide(Vector3(push.x, 0.0, push.y).limit_length(1.5 * delta))
	if ground:
		position = ground.inside(position)
		if _haul >= 1.0:
			_check_water()
	if position.y < LOST:
		place(_safe, heading)
	var gone := Vector2(position.x - _was.x, position.z - _was.z).length()
	walked += gone if not climbing else _was.distance_to(position)
	if climbing or _haul < 1.0:
		heading = lerp_angle(heading, atan2(_wall.x, _wall.z), 1.0 - exp(-TURN * delta))
	elif wish.length() > 0.05:
		heading = lerp_angle(heading, atan2(-wish.x, -wish.y), 1.0 - exp(-TURN * delta))


## On the ground or in the air.
func _go(delta: float) -> void:
	var on_floor := is_on_floor()
	_off_ground = 0.0 if on_floor else _off_ground + delta
	_heaving = maxf(_heaving - delta, 0.0)
	var pace := RUN if running else WALK
	var goal := wish.limit_length(1.0) * pace
	if _heaving > 0.0:
		goal = _heave_way * SWIM
	var flat := Vector2(velocity.x, velocity.z)
	flat = flat.lerp(goal, 1.0 - exp(-(GRIP if on_floor else AIR_GRIP) * delta))
	velocity.x = flat.x
	velocity.z = flat.y
	if on_floor and not _rising:
		velocity.y = -0.5
		if ground and _water_here() < position.y:
			_safe = position
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -FALL_FASTEST)
	if _rising and velocity.y > 0.0 and not _jump_held and _heaving <= 0.0:
		velocity.y *= pow(CUT, delta * 12.0)
	if velocity.y <= 0.0:
		_rising = false
	if _jump_asked > 0.0 and _off_ground <= COYOTE and not _rising:
		_leap(JUMP)
		jumped.emit()
	floor_snap_length = 0.0 if _rising else 0.2
	if on_floor and not _rising:
		_step_up(delta)
	var falling := -velocity.y
	var before := position
	move_and_slide()
	_feel_for_a_wall(delta, on_floor, before)
	if is_on_floor() and not on_floor and falling > 1.5:
		landed.emit(clampf(falling / FALL_FASTEST, 0.0, 1.0))


func _leap(high: float) -> void:
	velocity.y = sqrt(2.0 * GRAVITY * high)
	_rising = true
	_jump_asked = 0.0
	_off_ground = COYOTE + 1.0


## Walks up a kerb, a plank or a bank stone without a jump: if the way ahead is
## blocked but open a little higher up, onto it.
func _step_up(delta: float) -> void:
	var ahead := Vector3(velocity.x, 0.0, velocity.z)
	if ahead.length() < 0.2 or wish == Vector2.ZERO:
		return
	var here := global_transform
	var on := ahead * delta + ahead.normalized() * 0.03
	if not test_move(here, on):
		return
	var up := Vector3.UP * STEP
	if test_move(here, up):
		return
	var over := here.translated(up)
	var further := ahead.normalized() * maxf(on.length(), 0.09)
	if test_move(over, further):
		return
	var hit := KinematicCollision3D.new()
	if not test_move(over.translated(further), -up, hit) or hit.get_normal().y < 0.6:
		return
	var rise := STEP + hit.get_travel().y
	if rise < 0.02:
		return
	position.y += rise + 0.005
	_was.y += rise + 0.005
	_climb += rise + 0.005


# --- Climbing -------------------------------------------------------------------------

## What a hand held out meets: {point, normal}, or nothing.
func _feel(high: float, way: Vector3, reach: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _hand
	query.collision_mask = collision_mask
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * high * tall)
	query.motion = way * reach
	var hit := space.cast_motion(query)
	if hit.is_empty() or hit[1] >= 1.0:
		return {}
	query.transform.origin += way * (reach * hit[1] + 0.01)
	query.motion = Vector3.ZERO
	return space.get_rest_info(query)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


## Pushing at something too steep to walk takes hold of it, or, where it ends
## within reach, hauls them up onto it.
func _feel_for_a_wall(delta: float, on_floor: bool, before: Vector3) -> void:
	var held := wish.length() > 0.3 and _no_grab <= 0.0 and _heaving <= 0.0 \
		and Vector2(position.x - before.x, position.z - before.z).length() < wish.length() * WALK * delta * 0.5
	if not held:
		_grabbing = 0.0
		return
	_grabbing += delta
	if on_floor and _grabbing < GRAB:
		return
	if ground and _onto_a_tree():
		return
	var way := Vector3(wish.x, 0.0, wish.y).normalized()
	var wall := _feel(CHEST, way, FEEL + RADIUS)
	if _can_hold(wall, way):
		_start_climbing(wall.normal)
	elif wall.is_empty() and on_floor:
		_haul_up(way)


func _can_hold(wall: Dictionary, way: Vector3) -> bool:
	return not wall.is_empty() and wall.normal.y < STEEP and wall.normal.y > OVERHANG \
		and _flat(wall.normal).dot(-way) > 0.4


func _start_climbing(normal: Vector3) -> void:
	climbing = true
	swimming = false
	_rising = false
	_wall = normal
	_grabbing = 0.0
	_springing = 0.0
	velocity = Vector3.ZERO
	motion_mode = MOTION_MODE_FLOATING


func _stop_climbing() -> void:
	climbing = false
	_grabbing = 0.0
	_ladder = -1
	_tree = -1
	_no_grab = LET_GO
	_springing = 0.0
	motion_mode = MOTION_MODE_GROUNDED


## On the wall: ahead is up, back is down, and to the sides along it. Up over the
## top onto what is there; back down to the ground, or off with a jump.
func _climb_on(delta: float) -> void:
	if _ladder >= 0:
		_climb_ladder(delta)
		return
	if _tree >= 0:
		_climb_tree(delta)
		return
	var way := -_flat(_wall)
	var into := wish.dot(Vector2(way.x, way.z))
	var along := wish.dot(Vector2(-way.z, way.x))
	into = 0.0 if absf(into) < 0.2 else into
	along = 0.0 if absf(along) < 0.2 else along
	if _jump_asked > 0.0:
		_jump_asked = 0.0
		jumped.emit()
		if into > 0.4:
			_springing = SPRING_FOR
		else:
			_stop_climbing()
			_leap(JUMP * 0.6)
			velocity += -way * WALK * 1.2
			heading = atan2(way.x, way.z)
			return
	_springing = maxf(_springing - delta, 0.0)
	var wall := _feel(CHEST, way, HOLD)
	if wall.is_empty() and along != 0.0:
		# Round a corner or a trunk.
		wall = _feel(CHEST, way.rotated(Vector3.UP, signf(along) * 0.7), HOLD)
	if into > 0.0 and (wall.is_empty() or wall.normal.y > STEEP) and _haul_up(way):
		return
	if wall.is_empty():
		wall = _feel(HIP, way, HOLD)
		if wall.is_empty():
			_stop_climbing()
			return
		into = minf(into, 0.0)
	if wall.normal.y > OVERHANG:
		_wall = _wall.lerp(wall.normal, 1.0 - exp(-14.0 * delta)).normalized()
	else:
		into = minf(into, 0.0)
	var up := (Vector3.UP - _wall * _wall.y).normalized()
	var side := Vector3(-way.z, 0.0, way.x)
	var fast := CLIMB * (SPRING if _springing > 0.0 else (1.35 if running else 1.0))
	velocity = up * into * fast + side * along * CLIMB * 0.8 - _wall * 0.5
	var before := position
	move_and_slide()
	# Something steep at their feet: down is a drop from here.
	var blocked := into < -0.3 and position.distance_to(before) < CLIMB * delta * 0.15
	_grabbing = _grabbing + delta if blocked else 0.0
	if _grabbing > LET_GO:
		_stop_climbing()
	elif into < 0.0:
		var hit := KinematicCollision3D.new()
		if test_move(global_transform, Vector3.DOWN * 0.05, hit) and hit.get_normal().y > STEEP:
			_stop_climbing()


func _onto_a_ladder() -> bool:
	if ground == null or wish.length() < 0.3 or _no_grab > 0.0 or _rising:
		return false
	var ladder := ground.ladder_at(position, wish)
	if ladder.is_empty():
		return false
	var line := ground.ladders[ladder[0]]
	_start_climbing(_flat(line[0] - line[1]))
	_ladder = ladder[0]
	_rung = float(ladder[1])
	return true


func _onto_a_tree() -> bool:
	var tree := ground.tree_at(position, wish)
	if tree < 0:
		return false
	var trunk := ground.trunk_at(tree, position.y)
	_start_climbing(_flat(position - Vector3(trunk.x, 0.0, trunk.z)))
	_tree = tree
	return true


## Up a tree, holding on to its trunk: ahead is up, back is down, and to the sides
## round it. On through the leaves to the top, where they stand and look about.
func _climb_tree(delta: float) -> void:
	var way := -_wall
	var into := wish.dot(Vector2(way.x, way.z))
	var along := wish.dot(Vector2(-way.z, way.x))
	into = 0.0 if absf(into) < 0.2 else into
	along = 0.0 if absf(along) < 0.2 or in_treetop() else along
	if _jump_asked > 0.0:
		_jump_asked = 0.0
		jumped.emit()
		if into > 0.4 and not in_treetop():
			_springing = SPRING_FOR
		else:
			var off := Vector3(wish.x, 0.0, wish.y) if in_treetop() else _wall
			_stop_climbing()
			_leap(JUMP * 0.6)
			velocity += off * WALK * 1.4
			return
	_springing = maxf(_springing - delta, 0.0)
	var top: float = ground.trees[_tree].line[-1].y
	var from := position
	var y := minf(position.y + into * CLIMB * (SPRING if _springing > 0.0 else (1.35 if running else 1.0)) * delta, top)
	var trunk := ground.trunk_at(_tree, y)
	_wall = _wall.rotated(Vector3.UP, along * CLIMB * 0.8 * delta / (trunk.w + RADIUS))
	# Over the last of it they come in to the middle, to stand on top.
	var off := (trunk.w + RADIUS * 0.8) * clampf((top - y) / 0.4, 0.0, 1.0)
	var goal := Vector3(trunk.x, y, trunk.z) + _wall * off
	position = Vector3(goal.x, y, goal.z) if from.distance_to(goal) < 0.08 \
		else Vector3(lerpf(from.x, goal.x, 1.0 - exp(-16.0 * delta)), y, lerpf(from.z, goal.z, 1.0 - exp(-16.0 * delta)))
	velocity = (position - from) / delta
	if into < 0.0:
		var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 0.04,
			collision_mask)
		if y <= ground.trees[_tree].line[0].y + 0.02 or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			position += _wall * 0.05 + Vector3.UP * 0.03
			velocity = Vector3.ZERO
			_stop_climbing()


## At the very top of a tree.
func in_treetop() -> bool:
	return _tree >= 0 and position.y > ground.trees[_tree].line[-1].y - 0.03


## The tree they stand on top of (XoriaWalkGround.trees), or -1.
func treetop() -> int:
	return _tree if in_treetop() else -1


## Up or down a rope ladder, along its line; off it at either end, or with a jump.
func _climb_ladder(delta: float) -> void:
	var line := ground.ladders[_ladder]
	var way := -_wall
	var into := wish.dot(Vector2(way.x, way.z))
	if _jump_asked > 0.0:
		jumped.emit()
		_stop_climbing()
		_leap(JUMP * 0.6)
		velocity += _wall * WALK * 1.2
		return
	into = 0.0 if absf(into) < 0.2 else into
	_rung = clampf(_rung + into * CLIMB * (1.35 if running else 1.0) * delta / line[0].distance_to(line[1]), 0.0, 1.0)
	velocity = (line[1] - line[0]).normalized() * into * CLIMB
	position = position.lerp(line[0].lerp(line[1], _rung), 1.0 - exp(-18.0 * delta))
	if (_rung >= 1.0 and into > 0.0) or (_rung <= 0.0 and into < 0.0):
		position = line[1 if into > 0.0 else 0] + Vector3.UP * 0.03
		velocity = Vector3.ZERO
		_stop_climbing()


## Up over an edge just above them, if there is one with room to stand on it.
func _haul_up(way: Vector3) -> bool:
	for high: float in [0.45, 0.7, 0.95]:
		var up := Vector3.UP * high * tall
		if test_move(global_transform, up):
			return false
		var over := global_transform.translated(up)
		for far: float in [0.36, 0.24]:
			if test_move(over, way * far):
				continue
			var hit := KinematicCollision3D.new()
			if not test_move(over.translated(way * far), -up, hit) or hit.get_normal().y < STEEP:
				continue
			var to := position + up + way * far + hit.get_travel()
			if to.y < position.y + 0.05:
				continue
			_stop_climbing()
			_no_grab = 0.0
			swimming = false
			_wall = -way
			_haul_from = position
			_haul_to = to
			_haul = 0.0
			velocity = Vector3.ZERO
			return true
	return false


## Up first, then over.
func _haul_on(delta: float) -> void:
	_haul = minf(_haul + delta / HAUL, 1.0)
	var up := smoothstep(0.0, 0.7, _haul)
	var over := smoothstep(0.35, 1.0, _haul)
	position = Vector3(lerpf(_haul_from.x, _haul_to.x, over), lerpf(_haul_from.y, _haul_to.y, up),
		lerpf(_haul_from.z, _haul_to.z, over))
	velocity = Vector3.ZERO


# --- Swimming -------------------------------------------------------------------------

## In the water: they bob at its surface, swim along it, jump out of it, and
## heave themselves onto a bank they swim against.
func _swim(delta: float) -> void:
	var goal := wish.limit_length(1.0) * SWIM * (1.3 if running else 1.0)
	var flat := Vector2(velocity.x, velocity.z).lerp(goal, 1.0 - exp(-WATER_GRIP * delta))
	var rest := _surface - FLOAT * tall + (0.0 if calm else sin(_clock * 2.2) * 0.015)
	velocity = Vector3(flat.x, lerpf(velocity.y, (rest - position.y) * 6.0, 1.0 - exp(-7.0 * delta)), flat.y)
	floor_snap_length = 0.0
	var before := position
	move_and_slide()
	var got := Vector2(position.x - before.x, position.z - before.z).length()
	var held := wish.length() > 0.3 and got < wish.length() * SWIM * delta * 0.45
	_pushing = _pushing + delta if held else 0.0
	if _jump_asked > 0.0:
		_bank_way = wish.normalized()
		var bank := _bank_ahead()
		_out_of_water(maxf(bank - position.y + 0.15, FLOAT * tall + 0.3))
		jumped.emit()
	elif _pushing > HEAVE:
		var bank := _bank_ahead()
		if bank > -INF:
			_out_of_water(bank - position.y + 0.12)
		else:
			# No bank, but maybe a wall to climb.
			var way := Vector3(wish.x, 0.0, wish.y).normalized()
			var wall := _feel(CHEST, way, HOLD)
			if _can_hold(wall, way):
				_pushing = 0.0
				splashed.emit(Vector3(position.x, _surface, position.z), 0.3)
				_start_climbing(wall.normal)


func _out_of_water(high: float) -> void:
	swimming = false
	_heave_way = _bank_way
	_heaving = 0.5
	_pushing = 0.0
	_leap(high)
	splashed.emit(Vector3(position.x, _surface, position.z), 0.35)


## The top of a bank just ahead that they could climb onto, or -INF. Straight on
## first, then to either side: a post or a house may stand in the way.
func _bank_ahead() -> float:
	if wish == Vector2.ZERO:
		return -INF
	for turn: float in [0.0, 0.6, -0.6, 1.1, -1.1]:
		var way := wish.normalized().rotated(turn)
		var top := _bank_that_way(Vector3(way.x, 0.0, way.y))
		if top > -INF:
			_bank_way = way
			return top
	return -INF


func _bank_that_way(way: Vector3) -> float:
	var over := global_transform
	over.origin.y += _surface + BANK - position.y
	if test_move(over, way * REACH):
		return -INF
	var hit := KinematicCollision3D.new()
	if not test_move(over.translated(way * REACH), Vector3.DOWN * BANK, hit) or hit.get_normal().y < 0.5:
		return -INF
	return _surface + BANK + hit.get_travel().y


## The surface of the water they are in or over, or NO_WATER.
func _water_here() -> float:
	return ground.water_at(Vector2(position.x, position.z), position.y + XoriaWalkGround.DEEP_ENOUGH)


func _check_water() -> void:
	if climbing:
		return
	var top := _water_here()
	if swimming:
		if top == XoriaWalkGround.NO_WATER or position.y > top - SWIM_UNTIL:
			swimming = false
		else:
			_surface = top
	elif _heaving <= 0.0 and top > XoriaWalkGround.NO_WATER and position.y < top - SWIM_FROM:
		swimming = true
		_rising = false
		_surface = top
		splashed.emit(Vector3(position.x, top, position.z), clampf(-velocity.y / 5.0, 0.3, 1.0))
		velocity.y *= 0.4


func pace() -> float:
	return velocity.length() if climbing else Vector2(velocity.x, velocity.z).length()


## What they are seen doing.
func act() -> Act:
	if swimming:
		return Act.SWIM if pace() > 0.35 else Act.TREAD
	if in_treetop():
		return Act.STAND
	if climbing or _haul < 1.0 or _heaving > 0.0:
		return Act.CLIMB
	if not is_on_floor() and _off_ground > 0.09:
		return Act.LEAP if velocity.y > -0.5 else Act.FALL
	if pace() > (WALK + RUN) * 0.5:
		return Act.RUN
	return Act.WALK if pace() > 0.15 else Act.STAND


## Where they are drawn: between the last two steps, and up a step smoothly.
func shown() -> Vector3:
	return _shown


## Draws the figure, share of the way from the last step to this one.
func draw_figure(delta: float, share: float) -> void:
	_climb *= exp(-16.0 * delta)
	_shown = _was.lerp(position, share) - Vector3.UP * _climb
	if figure == null:
		return
	_wet = move_toward(_wet, 1.0 if swimming else 0.0, delta * 6.0)
	figure.walked = walked
	figure.pose(act(), _clock, delta, calm)
	# Swimming they lie in the water by the middle of the body, whichever way
	# they lean; on land they stand on their feet.
	var along := Vector3(-sin(heading) * sin(figure.lean), cos(figure.lean), -cos(heading) * sin(figure.lean))
	var middle := lerpf(-0.1 * tall, LYING, clampf(sin(figure.lean), 0.0, 1.0))
	var afloat := Vector3(_shown.x, _shown.y + FLOAT * tall + middle, _shown.z) - along * 0.5 * figure.tall
	figure.stand(_shown.lerp(afloat, smoothstep(0.0, 1.0, _wet)), heading)
	# On a slope they lie along it, turning about their feet.
	_tilt = lerpf(_tilt, asin(clampf(_wall.y, -0.3, STEEP)) if climbing else 0.0, 1.0 - exp(-10.0 * delta))
	if absf(_tilt) > 0.01:
		figure.basis = Basis(Vector3(cos(heading), 0.0, -sin(heading)), -_tilt) * figure.basis
