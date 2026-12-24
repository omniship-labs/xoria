class_name XoriaAnimalGait
extends RefCounted
## How each kind of animal moves (issue #537): the poses of its legs, head, wings, tail
## and body for what it is doing, and how its speed comes and goes within a step.
## Plain maths, so it can be tested without drawing. XoriaAnimalFigure shows it.

enum Act { STAND, GO, GRAZE, PECK, NIBBLE, SNIFF, LOOK, REST, SLEEP, WAG, CLAP, FLOAT, DABBLE, FLUTTER, START }

const Gait = XoriaAnimalKinds.Gait

## A step, a leap or a stroke is one unit of `phase` (0 to 1).
## In a leap, this much of it is spent in the air, the rest gathering for the next.
const AIRBORNE := 0.62


## One pose. Angles in radians, distances in metres.
class Pose:
	## Front left, front right, back left, back right, forward for positive.
	var legs := Vector4.ZERO
	## Head up, head turned left, wings lifted, tail turned left.
	var body := Vector4.ZERO
	## Ripple up and down, where it is, bend from side to side, spout.
	var flow := Vector4.ZERO
	## How far off the ground, how far its nose is up, and how far it rolls right.
	var rise := 0.0
	var pitch := 0.0
	var roll := 0.0


## How fast it goes at a point in its step, against its even pace: a hare covers
## its ground in the air, a turtle glides on from each stroke. Averages about 1
## over a step.
static func surge(gait: Gait, phase: float) -> float:
	match gait:
		Gait.BOUND, Gait.HOP:
			# Time, not distance, runs the leap: see XoriaAnimalBrain.
			return 1.0 / AIRBORNE if phase < AIRBORNE else 0.0
		Gait.FLOP:
			return 1.0 + 0.85 * sin(phase * TAU)
		Gait.STROKE:
			return 0.55 + 0.9 * exp(-3.0 * phase) * smoothstep(0.0, 0.12, phase) * 1.7
		Gait.JET:
			return 0.35 + 2.4 * exp(-3.6 * phase) * smoothstep(0.0, 0.08, phase) * 1.2
		Gait.STALK:
			# Each of the two steps ends in a stop.
			return 1.0 - 0.9 * cos(phase * TAU * 2.0)
	return 1.0


## True for those that go in bursts and freeze between them.
static func bursts(gait: Gait) -> bool:
	return gait == Gait.DART or gait == Gait.SCUTTLE


## Going along: phase is how far through a step it is (0 to 1), hurry how much
## faster than its usual pace (0 to 1), t its own clock.
static func going(kind: Dictionary, phase: float, hurry: float, t: float, calm: bool) -> Pose:
	var p := Pose.new()
	var a := phase * TAU
	var high: float = kind.get("high", 0.0) * (0.5 if calm else 1.0)
	match kind.gait:
		Gait.WALK:
			# Back left, front left, back right, front right, a quarter step
			# apart; in a hurry the diagonal pairs come together into a trot.
			var wide := lerpf(0.42, 0.62, hurry)
			var late := lerpf(0.25, 0.5, hurry)
			p.legs = Vector4(_foot(phase - late, wide), _foot(phase - late - 0.5, wide),
				_foot(phase, wide), _foot(phase - 0.5, wide))
			# The head nods as each front foot lands, and the back sways.
			p.body = Vector4(0.05 + 0.07 * sin(a * 2.0), 0.05 * sin(a), 0.0, 0.18 * sin(a))
			p.rise = 0.012 * absf(sin(a)) * (1.0 + hurry)
			p.roll = 0.03 * sin(a)
		Gait.BOUND:
			var stretch := _air(phase)
			var gather := 1.0 - stretch
			# Back legs drive and trail, front legs reach; both tuck to land.
			p.legs = Vector4(0.85, 0.75, -1.0, -1.0) * stretch + Vector4(-0.1, -0.1, 0.35, 0.35) * gather
			p.rise = high * stretch * (1.0 + 0.4 * hurry)
			p.pitch = 0.38 * cos(clampf(phase / AIRBORNE, 0.0, 1.0) * PI) * (1.0 if phase < AIRBORNE else 0.0)
			p.body = Vector4(-p.pitch * 0.6, 0, 0, 0)
		Gait.HOP:
			var up := _air(phase)
			p.legs = Vector4(0, 0, -0.5, -0.5) * up
			p.rise = high * up
			p.pitch = 0.16 * cos(clampf(phase / AIRBORNE, 0.0, 1.0) * PI) if phase < AIRBORNE else 0.0
			p.body = Vector4(0.05, 0, 0.12 * up, 0)
		Gait.STALK:
			# One foot is drawn up high and set down slowly while the other stands,
			# and the head shoots forward, then waits for the body to catch up.
			p.legs = Vector4(0, 0, _high_step(phase), _high_step(phase - 0.5))
			var pump := fposmod(phase * 2.0, 1.0)
			p.body = Vector4(-0.16 * (smoothstep(0.0, 0.2, pump) - smoothstep(0.35, 1.0, pump)), 0, 0, 0)
			p.rise = 0.01 * sin(a * 2.0)
		Gait.WADDLE:
			p.legs = Vector4(0, 0, sin(a) * 0.5, -sin(a) * 0.5)
			p.roll = 0.13 * sin(a)
			p.body = Vector4(0.04 * sin(a * 2.0), -0.08 * sin(a), 0.0, 0.25 * sin(a))
			p.rise = 0.006 * absf(cos(a))
		Gait.SCUTTLE:
			p.legs = Vector4(sin(a), -sin(a), -sin(a), sin(a)) * 0.45
			p.body = Vector4(0, 0, 0.35 + 0.06 * sin(a), 0)
			p.rise = 0.006 * absf(sin(a))
		Gait.DART:
			p.legs = Vector4(sin(a), -sin(a), -sin(a), sin(a)) * 0.75
			p.flow = Vector4(0, a, 0.016, 0)
			p.body = Vector4(0.12, 0.2 * sin(a), 0, -0.4 * sin(a))
		Gait.FLOP:
			# Chest up and forward on the flippers, then the belly follows.
			p.pitch = 0.11 * sin(a)
			p.rise = 0.035 * maxf(sin(a), 0.0)
			p.body = Vector4(-0.1 * sin(a), 0, -0.35 * maxf(sin(a - 0.8), 0.0), 0.12 * sin(a))
			p.flow = Vector4(0.03, a + 1.5, 0, 0)
		Gait.PADDLE:
			p.body = Vector4(-0.09 * maxf(sin(a), 0.0), 0.05 * sin(t * 0.7), 0.0, 0.2 * sin(a))
			p.rise = 0.004 * sin(t * 2.1)
			p.roll = 0.02 * sin(a)
		Gait.STROKE:
			# A quick sweep down, a slow lift back while it glides.
			var sweep := lerpf(0.55, -0.6, smoothstep(0.0, 0.3, phase)) if phase < 0.3 \
				else lerpf(-0.6, 0.55, smoothstep(0.35, 1.0, phase))
			p.body = Vector4(0.06 * sin(a), 0.08 * sin(t * 0.4), sweep, 0.1 * sin(a))
			p.pitch = 0.05 * sin(a - 0.6)
			p.rise = 0.012 * sin(a - 1.0)
		Gait.JET:
			# Arms spread as it drifts and snap together behind it as it jets.
			var open := lerpf(0.55, -0.5, smoothstep(0.0, 0.16, phase)) if phase < 0.16 \
				else lerpf(-0.5, 0.55, smoothstep(0.3, 1.0, phase))
			p.legs = Vector4(-open, -open, open, open) * 0.8
			p.rise = 0.03 * sin(a)
		Gait.ARC:
			# Up for air and down again, the nose following the curve, the tail
			# beating up and down, never sideways.
			p.rise = 0.09 * sin(a)
			p.pitch = 0.24 * cos(a)
			p.flow = Vector4(0.055 * (1.0 + 0.5 * hurry), t * 5.0, 0, 0)
			p.body = Vector4(0, 0, 0.12 * sin(a), 0)
	if calm:
		p.pitch *= 0.5
		p.roll *= 0.5
	return p


## Staying where it is.
static func staying(kind: Dictionary, act: Act, t: float, calm: bool) -> Pose:
	var p := Pose.new()
	var lively := 0.4 if calm else 1.0
	var low: float = kind.get("low", 0.0)
	# Breathing.
	p.rise = 0.0025 * sin(t * 2.2)
	match act:
		Act.GRAZE:
			# Tears at the grass a few times, then lifts its head a little to chew.
			var chew := smoothstep(0.55, 0.7, _spell(t, 5.2)) - smoothstep(0.88, 1.0, _spell(t, 5.2))
			var tug := maxf(sin(t * 5.5), 0.0) * 0.09 * lively * (1.0 - chew)
			p.legs = Vector4(0.16, -0.1, 0.0, 0.05)
			p.body = Vector4(lerpf(-1.05, -0.6, chew) + tug + 0.02 * sin(t * 8.0) * chew, 0.18 * sin(t * 0.5), 0, 0.5 * _flick(t, 3.1))
		Act.PECK:
			# Down in one quick jab, a look round, and down again.
			var jab := _jab(_spell(t, 1.7), 0.08) + _jab(_spell(t, 1.7), 0.26)
			p.body = Vector4(-1.25 * jab, _glance(t, 1.7) * (1.0 - jab) * 0.7, 0, 0)
			p.pitch = -0.28 * jab
		Act.NIBBLE:
			p.body = Vector4(-0.3 + 0.045 * sin(t * 17.0) * lively, _glance(t, 2.6) * 0.3, 0, 0.12 * sin(t * 1.4))
		Act.SNIFF:
			p.legs = Vector4(0.12, -0.08, 0, 0)
			p.body = Vector4(-0.72 + 0.05 * sin(t * 10.0) * lively, 0.45 * sin(t * 0.9), 0, 0.2 * sin(t * 2.4))
		Act.LOOK:
			# Heads turn quickly and then hold still.
			p.body = Vector4(0.12 + 0.06 * sin(t * 0.7), _glance(t, 2.1), 0, 0.12 * sin(t * 0.9) + 0.4 * _flick(t, 4.3))
		Act.REST:
			p.legs = _folded(low)
			p.rise = -low + 0.003 * sin(t * 1.6)
			p.body = Vector4(0.03, _glance(t, 4.1) * 0.5, 0, 0.35 + 0.3 * _flick(t, 3.7))
		Act.SLEEP:
			p.legs = _folded(low)
			p.rise = -low + 0.005 * sin(t * 1.1)
			p.body = Vector4(-0.42 + 0.02 * sin(t * 1.1), 0.35, 0, 0.6)
		Act.WAG:
			p.body = Vector4(0.2, 0.3 * _glance(t, 2.3), 0.05, 0.6 * sin(t * 12.0) * lively)
			p.roll = 0.025 * sin(t * 12.0) * lively
		Act.CLAP:
			p.body = Vector4(0.25, 0.25 * _glance(t, 3.0), 0.2 + 0.55 * maxf(sin(t * 7.0), 0.0) * lively, 0)
		Act.FLOAT:
			p.rise = 0.012 * sin(t * 1.5)
			p.roll = 0.05 * sin(t * 1.1)
			var drift := 0.22 * sin(t * 1.2)
			p.legs = Vector4(-drift, -drift, drift, drift)
			p.body = Vector4(0.03 * sin(t), 0.4 * _glance(t, 3.4), 0.18 * sin(t * 1.2), 0.15 * sin(t * 0.8))
			p.flow = Vector4(0.012, t * 2.0, 0, 0) if kind.gait == Gait.ARC else Vector4.ZERO
		Act.DABBLE:
			# Head under, tail up, back with a shake.
			var under := smoothstep(0.05, 0.2, _spell(t, 3.6)) - smoothstep(0.6, 0.75, _spell(t, 3.6))
			p.pitch = -0.5 * under
			p.body = Vector4(-0.9 * under, 0.0, 0.0, 0.5 * sin(t * 16.0) * (smoothstep(0.75, 0.8, _spell(t, 3.6)) - smoothstep(0.88, 0.95, _spell(t, 3.6))) * lively)
		Act.FLUTTER:
			p.legs = Vector4(-0.5, -0.5, -0.8, -0.8)
			p.body = Vector4(0.1, 0, 0.75 + 0.8 * sin(t * 30.0) * lively, 0)
			p.pitch = 0.25
		Act.START:
			# Head up, dead still.
			p.rise = 0.0
			p.body = Vector4(0.32, 0, 0.12, 0)
		_:
			p.body = Vector4(0.02 * sin(t * 1.3), _glance(t, 3.3) * 0.5, 0, 0.1 * sin(t * 1.1))
	return p


## A foot through one step: on the ground it goes back evenly with the ground,
## for the first six tenths, then swings forward quickly.
static func _foot(phase: float, wide: float) -> float:
	var f := fposmod(phase, 1.0)
	if f < 0.6:
		return wide * (1.0 - 2.0 * f / 0.6)
	return wide * (2.0 * smoothstep(0.0, 1.0, (f - 0.6) / 0.4) - 1.0)


static func _high_step(phase: float) -> float:
	var f := fposmod(phase, 1.0)
	if f < 0.5:
		return 0.3 * (1.0 - 4.0 * f)
	var s := (f - 0.5) * 2.0
	return lerpf(-0.3, 0.3, s) + 0.6 * sin(s * PI)


## How high in a leap: up and down as things fall, then on the ground.
static func _air(phase: float) -> float:
	if phase >= AIRBORNE:
		return 0.0
	var k := phase / AIRBORNE
	return 4.0 * k * (1.0 - k)


static func _folded(low: float) -> Vector4:
	return Vector4(1.35, 1.35, 1.2, 1.2) if low > 0.0 else Vector4.ZERO


## How far through a spell of so many seconds it is, 0 to 1.
static func _spell(t: float, seconds: float) -> float:
	return fposmod(t / seconds, 1.0)


static func _chance(n: float) -> float:
	return fposmod(sin(n * 78.233 + 1.7) * 43758.5453, 1.0)


## A way to look, left or right, new every so many seconds: the head gets there
## in a fifth of a second and stays.
static func _glance(t: float, seconds: float) -> float:
	var n := floorf(t / seconds)
	var k := smoothstep(0.0, 0.22, fposmod(t, seconds))
	return lerpf(_chance(n - 1.0), _chance(n), k) * 1.7 - 0.85


## A quick flick now and then (a tail against flies): a wave for half a second.
static func _flick(t: float, seconds: float) -> float:
	var s := fposmod(t, seconds)
	return sin(s * TAU * 4.0) * (1.0 - s * 2.0) if s < 0.5 else 0.0


static func _jab(s: float, at: float) -> float:
	return maxf(1.0 - absf(s - at) / 0.065, 0.0)
