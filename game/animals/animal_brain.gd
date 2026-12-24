class_name XoriaAnimalBrain
extends RefCounted
## One animal's legs and wits: where it is, how it gets about and what it does next.
## Plain maths in board space (x, z on the ground), tested headless; XoriaAnimals
## draws it and says where it may go.
##
## Animals pick somewhere near, go there at their own gait, and do what their
## kind does. They turn as they go instead of on the spot, gather speed and slow
## down, and settle before the next thing. They tire as they move and get hungry
## as they rest, which is what decides between resting and feeding.

const Gait = XoriaAnimalKinds.Gait
const Act = XoriaAnimalGait.Act

## How quickly speed comes and goes, per second.
const EASE := 4.0
## How fast it can turn, radians a second, slow or in a hurry.
const TURN := 2.6
const TURN_HURRY := 6.0
const ARRIVED := 0.12
## How much faster than its usual pace when frightened.
const HURRY := 1.9
## How long it tries to get somewhere, in seconds.
const PATIENCE := 12.0
## How long a flutter or a leap to safety lasts.
const FLUTTER_SECONDS := 0.9

var land := 0
var kind_name := ""
var kind: Dictionary = {}
var position := Vector2.ZERO
var target := Vector2.ZERO
## Which way it faces, radians about up (0 faces north, -z).
var heading := 0.0
var going := false
var act := Act.STAND
## Seconds left of what it is doing.
var timer := 0.0
## How far through a step it is (0 to 1), and how fast it goes now.
var phase := 0.0
var speed := 0.0
## How frightened: 1 runs, 0 is at ease.
var hurry := 0.0
## What it wants (0 to 1).
var hunger := 0.0
var tired := 0.0
var rng := RandomNumberGenerator.new()
## Every so often a kind that leaps out of the water does: how far through it
## is (1 when it isn't).
var leap := 1.0
var _until_leap := 8.0
var _trying := 0.0
var _burst := 0.0
var _then := -1
var _then_facing := Vector2.INF
var _facing := Vector2.INF
var calm := false


func _init(home_land: int = 0, what: String = "sheep", seed_value: int = 0) -> void:
	land = home_land
	kind_name = what
	kind = XoriaAnimalKinds.KINDS[what]
	rng.seed = seed_value
	hunger = rng.randf()
	tired = rng.randf() * 0.7
	heading = rng.randf() * TAU
	phase = rng.randf()
	timer = rng.randf_range(0.0, 4.0)
	_until_leap = rng.randf_range(4.0, 14.0)
	act = _idle(false)


## Goes to a spot, and does something there if told what.
func go(to: Vector2, frightened := false, then := -1, facing := Vector2.INF) -> void:
	target = to
	going = true
	_trying = 0.0
	hurry = 1.0 if frightened else 0.0
	_then = then
	_then_facing = facing


## Does something where it is.
func stay(what: Act, seconds: float, facing := Vector2.INF) -> void:
	going = false
	act = what
	timer = seconds
	_facing = facing


## Moves on by delta seconds. free(p) says whether it may be at a spot;
## pick() gives the next spot to go to. night: asleep, unless it's a kind that wakes.
func step(delta: float, night: bool, free: Callable, pick: Callable) -> void:
	hunger = clampf(hunger + delta * (0.012 if act != Act.GRAZE and act != Act.PECK else -0.08), 0.0, 1.0)
	var resting := not going and (act == Act.REST or act == Act.SLEEP)
	tired = clampf(tired + delta * (-0.05 if resting else (0.02 if going else 0.004)), 0.0, 1.0)
	_swim_leap(delta)
	if going:
		_go(delta, free)
	else:
		speed = maxf(speed - speed * EASE * delta - 0.05 * delta, 0.0)
		_finish_step(delta, free)
		_turn(_facing, delta, TURN)
		timer -= delta
		if timer <= 0.0:
			_facing = Vector2.INF
			_next(night, pick)


func _next(night: bool, pick: Callable) -> void:
	var asleep: bool = night != bool(kind.get("wakes", false))
	if kind.get("home", 0) == XoriaAnimalKinds.Home.PERCH:
		stay(_idle(asleep), rng.randf_range(5.0, 14.0))
	elif asleep and rng.randf() < 0.75:
		stay(_idle(true), rng.randf_range(8.0, 20.0))
	elif act == Act.STAND or act == Act.START or rng.randf() < 0.45:
		go(pick.call())
	else:
		stay(_idle(false), rng.randf_range(2.5, 7.0))


## What it does between walks: whatever its kind does, but a tired one rests
## and a hungry one feeds.
func _idle(asleep: bool) -> Act:
	var idle: Array = kind.get("idle", [Act.STAND])
	if asleep:
		return Act.FLOAT if kind.get("home", 0) == XoriaAnimalKinds.Home.WATER else Act.SLEEP
	if tired > 0.8 and Act.REST in idle:
		return Act.REST
	if hunger > 0.7:
		for food: Act in [Act.GRAZE, Act.PECK, Act.NIBBLE, Act.DABBLE]:
			if food in idle:
				return food
	return idle[rng.randi() % idle.size()]


func _go(delta: float, free: Callable) -> void:
	var to := target - position
	_trying += delta
	if to.length() <= ARRIVED or _trying > PATIENCE:
		_arrive()
		return
	var pace: float = kind.get("pace", 0.4) * (lerpf(1.0, HURRY, hurry)) * (0.6 if calm else 1.0)
	# Slows for the last bit, and for a sharp turn.
	var off := absf(angle_difference(heading, _toward(target)))
	var goal := pace * clampf(to.length() / 0.35, 0.35, 1.0) * clampf(1.4 - off, 0.15, 1.0)
	if XoriaAnimalGait.bursts(kind.gait):
		# Off, then stock-still, then off again.
		_burst -= delta
		if _burst < -0.7 * (1.0 - hurry) - 0.1:
			_burst = rng.randf_range(0.35, 0.9)
		if _burst < 0.0:
			goal = 0.0
	speed += (goal - speed) * (1.0 - exp(-EASE * delta * (2.5 if goal == 0.0 or hurry > 0.5 else 1.0)))
	_turn(target, delta, lerpf(TURN, TURN_HURRY, hurry) * (2.0 if to.length() < 0.6 else 1.0))
	var moved := _advance(delta)
	var way := Vector2(-sin(heading), -cos(heading)) * moved
	# A tight turn right by the target would circle it for ever.
	if off > 0.6 and to.length() < 0.5:
		way = to.normalized() * moved
	if free.call(position + way):
		position += way
		return
	# Something in the way: slide along it, whichever side is nearer.
	for turn: float in [0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var round_it := way.rotated(turn)
		if free.call(position + round_it):
			position += round_it
			heading = rotate_toward(heading, atan2(-round_it.x, -round_it.y), 5.0 * delta)
			return
	_trying += delta * 6.0
	speed *= 0.5
	if _trying > PATIENCE:
		_arrive()


func _arrive() -> void:
	going = false
	hurry = 0.0
	if _then >= 0:
		stay(_then as Act, rng.randf_range(2.0, 4.0), _then_facing)
	else:
		stay(_idle(false), rng.randf_range(2.5, 8.0))
	_then = -1


## Moves its step on, and says how far that takes it.
func _advance(delta: float) -> float:
	var stride := maxf(float(kind.get("stride", 0.4)) * (1.0 + 0.35 * hurry), 0.02)
	if kind.gait == Gait.BOUND or kind.gait == Gait.HOP:
		# A leap takes the time it takes, or it would hang in the air: it goes
		# further when fast, not slower through the air when slow.
		var high: float = maxf(kind.get("high", 0.1), 0.02)
		var seconds := 2.0 * sqrt(2.0 * high * (1.0 + 0.4 * hurry) / 6.5) / XoriaAnimalGait.AIRBORNE
		phase = fposmod(phase + delta / seconds, 1.0)
		var share := clampf(speed / maxf(float(kind.pace), 0.01), 0.0, 1.5)
		return stride * share * delta / seconds * XoriaAnimalGait.surge(kind.gait, phase)
	var far := speed * delta * XoriaAnimalGait.surge(kind.gait, phase)
	phase = fposmod(phase + speed * delta / stride, 1.0)
	return far


## Brings a leap down, or a foot to the ground, after it has stopped.
func _finish_step(delta: float, free: Callable) -> void:
	if (kind.get("gait") == Gait.BOUND or kind.get("gait") == Gait.HOP) and mid_leap():
		speed = maxf(speed, float(kind.get("pace", 0.0)) * 0.3)
		var way := Vector2(-sin(heading), -cos(heading)) * _advance(delta)
		if free.call(position + way):
			position += way


## True while it is in the air between two bounds.
func mid_leap() -> bool:
	return speed > 0.02 and phase < XoriaAnimalGait.AIRBORNE


func _swim_leap(delta: float) -> void:
	if not kind.has("leaps"):
		return
	if leap < 1.0:
		leap = minf(leap + delta / leap_seconds(), 1.0)
		return
	_until_leap -= delta
	if _until_leap <= 0.0 and going and speed > float(kind.pace) * 0.6 and not calm:
		_until_leap = rng.randf_range(9.0, 22.0)
		leap = 0.0


## As long as falling back from that height takes, a little slowed for grace.
func leap_seconds() -> float:
	return 2.0 * sqrt(2.0 * float(kind.leaps) / 6.0)


func _toward(at: Vector2) -> float:
	var d := at - position
	return atan2(-d.x, -d.y)


func _turn(at: Vector2, delta: float, fast: float) -> void:
	if at == Vector2.INF or at.is_equal_approx(position):
		return
	var left := angle_difference(heading, _toward(at))
	# Eases out of the turn instead of stopping dead.
	heading += clampf(left * (1.0 - exp(-5.0 * delta)), -fast * delta, fast * delta)


## How it looks right now.
func pose(t: float) -> XoriaAnimalGait.Pose:
	if (going and speed > 0.02) or mid_leap():
		return XoriaAnimalGait.going(kind, phase, hurry, t, calm)
	return XoriaAnimalGait.staying(kind, act if not going else Act.LOOK, t, calm)
