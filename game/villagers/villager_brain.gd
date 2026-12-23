class_name XoriaVillagerBrain
extends RefCounted
## One villager's simple behaviour rules (Game design, Villagers; Technical
## design: simple rules, not an AI model). Plain maths in board space (x, z on
## the ground), tested headless; XoriaVillagers draws them.
##
## A villager wanders its own land from spot to spot, pausing a little at each.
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

var land := 0
var position := Vector2.ZERO
var target := Vector2.ZERO
var state := State.PAUSE
var timer := 0.0
## Which way it faces, radians about up (0 faces north, -z).
var heading := 0.0
## How far it has walked in all, in metres: its steps follow this.
var walked := 0.0
var rng := RandomNumberGenerator.new()
## Calmer with reduced motion: slower, and no hopping.
var calm := false


func _init(home_land: int = 0, seed_value: int = 0) -> void:
	land = home_land
	rng.seed = seed_value


func speed() -> float:
	var s := HURRY if state == State.GATHER else WALK
	return s * (0.6 if calm else 1.0)


## How high the figure hops right now (cheering), in metres.
func hop() -> float:
	if state != State.CHEER or calm:
		return 0.0
	return absf(sin(timer * 9.0)) * 0.25


## What it is seen doing.
func act() -> XoriaVillagerFigure.Act:
	match state:
		State.WANDER, State.GATHER:
			return XoriaVillagerFigure.Act.WALK
		State.CHEER:
			return XoriaVillagerFigure.Act.CHEER
	return XoriaVillagerFigure.Act.STAND


## Moves on by delta seconds. free(p) says whether a ground point may be
## stood on; pick_spot() gives a free spot in the land to wander to.
func step(delta: float, free: Callable, pick_spot: Callable) -> void:
	timer -= delta
	match state:
		State.PAUSE:
			if timer <= 0.0:
				_wander_to(pick_spot.call())
		State.CHEER:
			if timer <= 0.0:
				state = State.PAUSE
				timer = rng.randf_range(0.5, 2.0)
		State.WANDER, State.GATHER:
			var to := target - position
			if to.length() <= ARRIVED:
				if state == State.GATHER:
					cheer()
				else:
					state = State.PAUSE
					timer = rng.randf_range(1.0, 4.0)
				return
			var step_len := minf(speed() * delta, to.length())
			var next := position + to.normalized() * step_len
			if not free.call(next):
				# Something is in the way: try a little to each side, then give up
				# and pick somewhere else.
				var side := to.normalized().orthogonal() * step_len
				if free.call(position + side):
					next = position + side
				elif free.call(position - side):
					next = position - side
				else:
					_wander_to(pick_spot.call())
					return
			heading = atan2(-(next - position).x, -(next - position).y)
			walked += position.distance_to(next)
			position = next


func _wander_to(spot: Vector2) -> void:
	target = spot
	state = State.WANDER


## Walks to a spot round a new mark.
func gather_at(spot: Vector2) -> void:
	target = spot
	state = State.GATHER


func cheer() -> void:
	state = State.CHEER
	timer = CHEER_SECONDS
