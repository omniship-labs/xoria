class_name XoriaWalker
extends CharacterBody3D
## The little person the player walks about as in Explore: walks, runs, jumps
## and swims over the land's solid ground (XoriaWalkGround). Moves in physics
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
## Below this they have fallen out of the world, and are put back.
const LOST := -4.0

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
	add_child(_holder)
	tall = 1.0


## Puts them down at a spot.
func place(at: Vector3, facing: float) -> void:
	position = at
	heading = facing
	velocity = Vector3.ZERO
	swimming = false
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
	if swimming:
		_swim(delta)
	else:
		_go(delta)
	if make_room.is_valid():
		var push: Vector2 = make_room.call(position)
		if push != Vector2.ZERO:
			move_and_collide(Vector3(push.x, 0.0, push.y).limit_length(1.5 * delta))
	if ground:
		position = ground.inside(position)
		_check_water()
	if position.y < LOST:
		place(_safe, heading)
	var gone := Vector2(position.x - _was.x, position.z - _was.z).length()
	walked += gone
	if wish.length() > 0.05:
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
		if ground and ground.water_at(Vector2(position.x, position.z)) < position.y:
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
	move_and_slide()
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


func _check_water() -> void:
	var top := ground.water_at(Vector2(position.x, position.z))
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
	return Vector2(velocity.x, velocity.z).length()


## What they are seen doing.
func act() -> Act:
	if swimming:
		return Act.SWIM if pace() > 0.35 else Act.TREAD
	if _heaving > 0.0:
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
