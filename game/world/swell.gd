class_name XoriaSwell
extends RefCounted
## The sea's swell (issue #55): the pirate cove's rafts ride it, and so do the
## fields, marks and taps on them. The water shader uses the same waves through
## game/world/swell.gdshaderinc and the global uniform xoria_swell_time, so a
## raft and the water under it rise together. Keep WAVES and the include equal
## (tests/test_swell.gd checks).

## Each wave: weight, x and z wave numbers (per metre), speed (radians per
## second), phase. The weights add up to 1, so a field's amplitude is its
## largest rise.
const WAVES := [
	[0.55, 0.9, 0.4, 1.3, 0.0],
	[0.3, -0.5, 1.1, 1.7, 1.0],
	[0.15, 1.7, -1.3, 2.3, 2.0],
]
## A raft rocks with the slope of the water under it, times this.
const ROCK := 1.0
## How high a raft rises by default, in metres, when its field names none.
const RAFT_AMPLITUDE := 0.12


## The water's height at a board-space point (x, z) at time t, for a sea of
## amplitude 1.
static func height(p: Vector2, t: float) -> float:
	var h := 0.0
	for w in WAVES:
		h += w[0] * sin(w[1] * p.x + w[2] * p.y + w[3] * t + w[4])
	return h


## How a field at a board-space point moves at time t: a rise and a rock about
## the point, as a transform to put before its resting pose.
static func motion(at: Vector3, t: float, amplitude: float) -> Transform3D:
	if amplitude <= 0.0:
		return Transform3D.IDENTITY
	var p := Vector2(at.x, at.z)
	var e := 0.25
	var dx := (height(p + Vector2(e, 0), t) - height(p - Vector2(e, 0), t)) / (2.0 * e)
	var dz := (height(p + Vector2(0, e), t) - height(p - Vector2(0, e), t)) / (2.0 * e)
	var up := Vector3(-dx * amplitude * ROCK, 1.0, -dz * amplitude * ROCK).normalized()
	var rock := Basis(Quaternion(Vector3.UP, up))
	var rise := Vector3(0, height(p, t) * amplitude, 0)
	# Rock about the field's own middle, then rise.
	return Transform3D(Basis(), at + rise) * Transform3D(rock, Vector3.ZERO) * Transform3D(Basis(), -at)
