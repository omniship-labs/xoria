class_name XoriaVillagerBrain
extends RefCounted
## One villager's legs: where they are and how they get about (Game design,
## Villagers). What they want is up to XoriaVillagerMind. Plain maths in board space (x, z on
## the ground), tested headless; XoriaVillagers draws them.
##
## A villager goes from spot to spot and does something at each, mostly in its own
## land. Where the ground breaks off it goes by the walk map's links: over a
## bridge, by a jump, up a ladder or across a raft (XoriaWalkWays).
## When a mark lands in its land it walks to a spot round that field and
## cheers, and when its land is won it cheers wherever it is. It never stands
## on a field being chosen or on a field with a mark, and never in front of a
## mark as the play view sees it; anything in the way sends it somewhere else.

enum State { WANDER, PAUSE, GATHER, CHEER }

## Walking speed, metres per second.
const WALK := 0.9
## A little faster when hurrying to a new mark.
const HURRY := 1.5
## How close counts as arrived, in metres.
const ARRIVED := 0.15
## How long a cheer lasts, in seconds.
const CHEER_SECONDS := 2.2
## How long each pose lasts when they go through a few.
const BEAT := 1.7
## How long they try to get round things on one walk, in seconds.
const PATIENCE := 8.0
## How fast they turn to face something, per second.
const TURN := 6.0

var land := 0
var position := Vector2.ZERO
var target := Vector2.ZERO
## Where they go after the target, in turn, when the way isn't straight (round
## a canal, over a bridge); the last is where they mean to get to.
var route := PackedVector2Array()
## How they get to the target, and to each point of the route: walking, or by a
## link (XoriaWalkWays.Way). ways is null where nobody can leave the ground.
var by := XoriaWalkWays.WALK
var route_by := PackedInt32Array()
var ways: XoriaWalkWays
var state := State.PAUSE
var timer := 0.0
## Which way it faces, radians about up (0 faces north, -z).
var heading := 0.0
## How far it has walked in all, in metres: its steps follow this.
var walked := 0.0
var rng := RandomNumberGenerator.new()
## Their own pace (a racer's is faster).
var pace := 1.0
## What they do on the spot, gone through in turn, and what they face there
## (Vector2.INF for nothing in particular).
var doing: Array = [XoriaVillagerFigure.Act.STAND]
var facing := Vector2.INF
## The same for when they get where they are going, and for how long.
var _then: Array = [XoriaVillagerFigure.Act.STAND]
var _then_facing := Vector2.INF
var _then_for := 2.0
## True on the frame they get there, until someone looks.
var arrived := false
## Which side they go round things on, and how long they have been at it.
var _side := 1.0
var _blocked := 0.0
## Calmer with reduced motion: slower, and no hopping.
var calm := false
## Someone they walk with (friends, a couple, a child and their family): the
## two keep to the slower one's pace until they get there.
var alongside: XoriaVillagerBrain


func _init(home_land: int = 0, seed_value: int = 0) -> void:
	land = home_land
	rng.seed = seed_value


func speed() -> float:
	var s := HURRY if state == State.GATHER else WALK
	var p := pace
	if alongside != null and state == State.WANDER and alongside.state == State.WANDER:
		p = minf(pace, alongside.pace)
	return s * p * (0.6 if calm else 1.0)


## How high the figure hops right now (cheering), in metres.
func hop() -> float:
	if calm or act() != XoriaVillagerFigure.Act.CHEER:
		return 0.0
	return absf(sin(timer * 9.0)) * 0.25


## What it is seen doing.
func act() -> XoriaVillagerFigure.Act:
	if is_crossing():
		return ways.act(by)
	match state:
		State.WANDER, State.GATHER:
			return XoriaVillagerFigure.Act.WALK
	return doing[int(maxf(timer, 0.0) / BEAT) % doing.size()]


## True while they are part way over a link.
func is_crossing() -> bool:
	return by != XoriaWalkWays.WALK


## On to the next point of the way; false when it can't be got to now, because
## the field at the other end is being played.
func _next_leg() -> bool:
	if route_by.is_empty() or route_by[0] == XoriaWalkWays.WALK:
		by = XoriaWalkWays.WALK
	elif ways.may_land(route[0]):
		by = route_by[0]
	else:
		return false
	target = route[0]
	route.remove_at(0)
	if not route_by.is_empty():
		route_by.remove_at(0)
	return true


## Over a link: straight on, with nothing to go round.
func _cross(delta: float) -> void:
	var to := target - position
	var step_len := ways.pace(by) * (0.7 if calm else 1.0) * delta
	heading = lerp_angle(heading, ways.facing(by, to), 1.0 - exp(-TURN * 2.0 * delta))
	if to.length() > step_len:
		position += to.normalized() * step_len
		walked += step_len
		return
	position = target
	if route.is_empty() or not _next_leg():
		# Nowhere further to go: they stop where they have landed.
		busy([XoriaVillagerFigure.Act.STAND], 0.5)


## Called away part way over a link, they are over it at once: a leap, as drawn.
func _land_now() -> void:
	if is_crossing():
		position = target
		by = XoriaWalkWays.WALK


## Moves on by delta seconds. free(p) says whether a ground point may be
## stood on; pick_spot() says where to go next, after calling will_do() with
## what to do there.
func step(delta: float, free: Callable, pick_spot: Callable) -> void:
	timer -= delta
	if is_crossing():
		_cross(delta)
		return
	if state == State.PAUSE or state == State.CHEER:
		_turn_to(delta)
	match state:
		State.PAUSE:
			if timer <= 0.0:
				_wander_to(pick_spot.call())
		State.CHEER:
			if timer <= 0.0:
				busy([XoriaVillagerFigure.Act.STAND], rng.randf_range(0.5, 2.0))
		State.WANDER, State.GATHER:
			var to := target - position
			if to.length() <= ARRIVED and not route.is_empty():
				# On to the next turn of the way.
				if not _next_leg():
					_wander_to(pick_spot.call())
				return
			if to.length() <= ARRIVED:
				var was := state
				alongside = null
				busy(_then, _then_for, _then_facing)
				arrived = true
				_blocked = 0.0
				if was == State.GATHER:
					state = State.CHEER
				return
			var step_len := minf(speed() * delta, to.length())
			var next := position + to.normalized() * step_len
			if not free.call(next):
				# Something is in the way: go round it, keeping to one side, and
				# give up and do something else if that takes too long.
				_blocked += delta
				var way := _way_round(to.normalized() * step_len, free)
				if way == Vector2.ZERO or _blocked > PATIENCE:
					_blocked = 0.0
					_wander_to(pick_spot.call())
					return
				next = position + way
			heading = atan2(-(next - position).x, -(next - position).y)
			walked += position.distance_to(next)
			position = next


## A step to the side round something in the way (zero when hemmed in).
func _way_round(ahead: Vector2, free: Callable) -> Vector2:
	for side: float in [_side, -_side]:
		for turn: float in [0.25, 0.5, 0.7]:
			var way := ahead.rotated(turn * PI * side)
			if free.call(position + way):
				_side = side
				return way
	return Vector2.ZERO


func _wander_to(spot: Vector2) -> void:
	target = spot
	state = State.WANDER


## Takes a way for the walk that comes next, and gives its first point.
func take(way: XoriaWalkWays.Way) -> Vector2:
	_land_now()
	route = way.points.duplicate()
	route_by = way.by.duplicate()
	if route.is_empty() or not _next_leg():
		route.clear()
		route_by.clear()
		return position
	return target


## Sets off for a spot with someone, keeping to their pace; what to do there
## is said with will_do() first.
func walk_with(other: XoriaVillagerBrain, spot: Vector2) -> void:
	_wander_to(spot)
	alongside = other
	_blocked = 0.0


## Says what to do at the next spot they walk to.
func will_do(acts: Array, seconds: float, toward := Vector2.INF) -> void:
	_then = acts
	_then_for = seconds
	_then_facing = toward


## Does something where they stand.
func busy(acts: Array, seconds: float, toward := Vector2.INF) -> void:
	_land_now()
	state = State.PAUSE
	alongside = null
	route.clear()
	route_by.clear()
	doing = acts
	timer = seconds
	facing = toward
	target = position


## Hurries to a spot, e.g. round a new mark, to cheer or do something else.
func gather_at(spot: Vector2, acts: Array = [XoriaVillagerFigure.Act.CHEER],
		seconds: float = CHEER_SECONDS, toward := Vector2.INF) -> void:
	_land_now()
	will_do(acts, seconds, toward)
	route.clear()
	route_by.clear()
	target = spot
	state = State.GATHER


## Hurries somewhere by the points of a way (the last is where they mean to get
## to), to do something there.
func gather_by(way: XoriaWalkWays.Way, acts: Array, seconds: float, toward := Vector2.INF) -> void:
	gather_at(position, acts, seconds, toward)
	target = take(way)


## Celebrates where they stand (or, for some, doesn't).
func cheer(acts: Array = [XoriaVillagerFigure.Act.CHEER], seconds: float = CHEER_SECONDS,
		toward := Vector2.INF) -> void:
	busy(acts, seconds, toward)
	state = State.CHEER


func _turn_to(delta: float) -> void:
	if facing == Vector2.INF or facing.is_equal_approx(position):
		return
	var d := facing - position
	heading = lerp_angle(heading, atan2(-d.x, -d.y), 1.0 - exp(-TURN * delta))
