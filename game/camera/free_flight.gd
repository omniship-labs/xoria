class_name XoriaFreeFlight
extends RefCounted
## Free drone flight (issue #47, feature 16): Explore mode's drone, and later
## the drift during the other side's turn. Plain maths in board space, tested
## headless; the camera rig owns one and puts the camera where it says.
##
## The drone flies level in the way it faces (moving forward never dives),
## rises and sinks on its own controls, and looks around freely. It glides
## from a floor just above the ground, grass and water up to a ceiling high
## enough to see all nine lands. Near a roof, rock or tree it rises softly
## over it, and it never lands. At the ceiling or the outer edge it slows and
## stops softly, with no wall.
##
## In Explore it also flies out past the island's rim and down beside the
## cliffs (rim, XoriaRimShape): there the rock beside it takes the ground's
## place. It eases to a stop in front of the rock, is led round an overhang
## as it rises, and lifts over the edge when it flies at it from just below.

## The lowest the drone flies over the ground or anything standing on it, in
## metres: about waist high to the lands' people, who stand 1 m tall. Decision
## (24 Dec): the drone is smaller than they are, and flies like it.
const FLOOR := 0.35
## Half the drone's width, in metres. What stands further to the side than this
## is not in its way, so it fits between houses, trees and people.
const BODY := 0.25
## How far ahead the drone looks for things to rise over once it is moving, in
## metres, so it starts rising before it gets there.
const LOOKAHEAD := 1.0
## And this many seconds of flight further, so a fast drone still glides over.
const LOOKAHEAD_TIME := 0.45
## How quickly it rises to the floor ahead (per second): high enough to clear
## a roof in time, low enough to feel like a glide.
const RISE_RATE := 6.0
## The steepest climb over an obstacle, in metres per second, on top of the
## flying speed.
const MIN_CLIMB := 2.0
## Over this last stretch before the ceiling or the edge (metres) the drone
## slows to a stop.
const SOFT_BAND := 6.0
## How quickly the drone takes up the speed asked for (per second).
const RESPONSE := 4.0
## Flying speeds, in metres per second, from a slow skim to a fast sweep.
## Scroll steps between them.
const SPEEDS := [1.5, 3.0, 6.0, 12.0, 24.0]
## Skimming at its lowest it flies at this share of the speed, easing up to all
## of it this many metres higher, so the small world near the ground is easy to
## steer through.
const LOW_SPEED := 0.45
const LOW_BAND := 4.0
## Rising and sinking run at this share of the flying speed.
const CLIMB_SHARE := 0.7
## Beside the cliffs the drone keeps this far from the rock, in metres: near
## enough for its moss and cracks, not so near that its paint blurs.
const ROCK_GAP := 1.2
## Over this last stretch before the rock (metres) it slows to a stop.
const ROCK_BAND := 1.5
## Flying at the rim from no further below it than this (metres), it lifts
## over the edge instead of stopping.
const LIFT_FROM := 2.0

## How far the drone may look up and down, in degrees (0 is level).
const LOOK_UP := 60.0
const LOOK_DOWN := -89.0

## Where the drone is, in board space.
var position := Vector3(0, 10, 30)
## Which way it faces: yaw turns about up (0 faces north, -Z), pitch tilts the
## view (radians; negative looks down).
var yaw := 0.0
var pitch := deg_to_rad(-20.0)
var velocity := Vector3.ZERO
var speed_index := 2
## The highest the drone flies, in metres over the board.
var ceiling := 60.0
## How far from centre it may fly along x and z, in metres: the board's
## centre in Explore, one land's when drifting during the other side's turn.
var edge := 30.0
var centre := Vector2.ZERO
## What stands on the board (XoriaTerrainHeights), or null for flat ground.
var terrain: XoriaTerrainHeights
## The island's outer shape, or null to stay over the board (drifting).
var rim: XoriaRimShape


func speed() -> float:
	return SPEEDS[speed_index]


## Steps the speed up (positive) or down (negative), within the list.
func change_speed(steps: int) -> void:
	speed_index = clampi(speed_index + steps, 0, SPEEDS.size() - 1)


## Turns the view by look (x yaw, y pitch, radians; positive x turns right,
## positive y looks up).
func turn(look: Vector2) -> void:
	yaw -= look.x
	yaw = wrapf(yaw, -PI, PI)
	pitch = clampf(pitch + look.y, deg_to_rad(LOOK_DOWN), deg_to_rad(LOOK_UP))


## The direction the drone faces on the ground (no pitch), and to its right.
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## The camera's turn: yaw, then pitch, no roll.
func basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


## The lowest the drone may be at a spot: FLOOR over the ground or whatever
## stands there.
func floor_at(x: float, z: float, radius: float = 0.0) -> float:
	var ground := 0.0
	if rim and maxf(absf(x), absf(z)) + radius >= XoriaTerrainHeights.EDGE:
		if past_rim(x, z, radius):
			return XoriaRimShape.LOWEST
		ground = rim.highest_near(x, z, radius)
	elif terrain:
		ground = terrain.highest_near(x, z, radius) if radius > 0.0 else terrain.height_at(x, z)
	return maxf(ground, 0.0) + FLOOR


## True where a drone this wide has only air under it, all the way down.
func past_rim(x: float, z: float, radius: float = BODY) -> bool:
	return rim != null and Vector2(x, z).length() > rim.edge_at(x, z) + radius


## True while the drone is off the island: past its rim, or below the ground's
## level beside the cliffs (which can be further in, under an overhang).
func off_island() -> bool:
	return rim != null and (position.y < 0.0 or past_rim(position.x, position.z))


## How far the drone is from the rock beside it, in metres (none over land).
func rock_gap(p: Vector3) -> float:
	var stands := rim.rock_at(p.x, p.z, p.y) if p.y < 0.0 else rim.edge_at(p.x, p.z)
	return Vector2(p.x, p.z).length() - stands - ROCK_GAP


## How far along a ray from the drone the island is, or furthest if the ray
## misses it. For views from past the rim, where no ground lies below.
func distance_to_island(ray: Vector3, furthest: float) -> float:
	var d := 0.0
	while d < furthest:
		var p := position + ray * d
		if p.y < 0.0:
			if p.y > XoriaRimShape.LOWEST \
					and Vector2(p.x, p.z).length() < rim.rock_at(p.x, p.z, p.y):
				return d
		elif not past_rim(p.x, p.z, 0.0) and p.y < floor_at(p.x, p.z) - FLOOR:
			return d
		d += XoriaRimShape.CELL * 0.5
	return furthest


## The lowest the drone may be along the way it is moving: over whatever its
## own width meets from here to as far as it looks ahead.
func floor_ahead(p: Vector3) -> float:
	var flat := Vector2(velocity.x, velocity.z)
	var fast := flat.length()
	var best := floor_at(p.x, p.z, BODY)
	if fast < 0.05:
		return best
	var reach := LOOKAHEAD * minf(fast, 1.0) + fast * LOOKAHEAD_TIME
	var way := flat / fast
	var steps := ceili(reach / XoriaTerrainHeights.CELL)
	for i in range(1, steps + 1):
		var at := way * reach * (float(i) / steps)
		best = maxf(best, floor_at(p.x + at.x, p.z + at.y, BODY))
	return best


## The share of its speed the drone flies at here: less close to the ground or
## the roof under it.
func speed_share() -> float:
	var above := position.y - floor_at(position.x, position.z)
	if off_island():
		above = maxf(rock_gap(position), position.y)
	return lerpf(LOW_SPEED, 1.0, clampf(above / LOW_BAND, 0.0, 1.0))


## Moves the drone on for delta seconds. move: x right, y up, z forward, each
## -1 to 1 (a stick, or keys held).
func step(delta: float, move: Vector3) -> void:
	if delta <= 0.0:
		return
	var flat := Vector2(move.x, move.z).limit_length(1.0)
	var wish := (right() * flat.x + forward() * flat.y) * speed() * speed_share()
	wish.y = clampf(move.y, -1.0, 1.0) * speed() * CLIMB_SHARE
	velocity = velocity.lerp(wish, 1.0 - exp(-RESPONSE * delta))
	_soften_at_limits()
	# The outer edge and the ceiling: never past them.
	var p := _clamp_to_area(position + velocity * delta)
	if _beside_cliffs(p):
		position = _keep_out(p, (velocity.length() + MIN_CLIMB) * delta)
		return
	# The floor: glide up to clear what lies just ahead, and never below what
	# is right underneath. The faster it flies, the further ahead it looks.
	var rise := (MIN_CLIMB + Vector2(velocity.x, velocity.z).length()) * delta
	if floor_at(p.x, p.z) > maxf(p.y, position.y) + rise * 2.0:
		# Something tall right in front of it (setting off beside a house or a
		# crag): climb it first, rather than jump to its top.
		position.y += rise
		return
	position = _settle(p, floor_ahead(p), delta)


## True if a move to p ends below the ground's level past the rim, or comes
## up from there: the rock beside the drone is in its way, not the ground.
func _beside_cliffs(p: Vector3) -> bool:
	if rim == null:
		return false
	return position.y < 0.0 or (p.y < 0.0 and past_rim(p.x, p.z))


## Keeps a point beside the cliffs out of the rock. Where that would push the
## drone out by more than slide metres at once (an overhang), it waits at the
## height it had and slides out first.
func _keep_out(p: Vector3, slide: float) -> Vector3:
	p.y = maxf(p.y, XoriaRimShape.LOWEST)
	var push := -rock_gap(p)
	if push <= 0.0:
		return p
	if push > slide:
		p.y = position.y
		push = maxf(-rock_gap(p), slide)
	var flat := Vector2(p.x, p.z)
	flat += flat.normalized() * push
	return Vector3(flat.x, p.y, flat.y)


## Keeps a point inside the edge and under the ceiling.
func _clamp_to_area(p: Vector3) -> Vector3:
	p.x = clampf(p.x, centre.x - edge, centre.x + edge)
	p.z = clampf(p.z, centre.y - edge, centre.y + edge)
	p.y = minf(p.y, ceiling)
	return p


## Lifts a point to the floor: a glide up to what lies ahead, and never below
## what is right underneath.
func _settle(p: Vector3, ahead: float, delta: float) -> Vector3:
	if p.y < ahead:
		# Climb no steeper than about one up for one on, so it reads as a
		# glide, but always fast enough to clear what is coming.
		var climb := RISE_RATE * (ahead - p.y)
		climb = minf(climb, MIN_CLIMB + Vector2(velocity.x, velocity.z).length())
		p.y = minf(ahead, p.y + climb * delta)
	var under := floor_at(p.x, p.z)
	if p.y < under:
		p.y = under
	if p.y <= ahead + 0.01 and velocity.y < 0.0:
		velocity.y = 0.0
	return p


## Moves the drone straight to a point (a drag that holds the world, not a
## stick), within the edge, the ceiling and the floor.
func move_to(p: Vector3) -> void:
	velocity = Vector3.ZERO
	if rim and minf(p.y, position.y) < 0.0:
		# Down beside the cliffs it goes there in small steps, so it can't
		# pass through the rock on the way.
		var way := p - position
		var steps := ceili(way.length() / BODY)
		for i in steps:
			_move_straight(position + way / steps)
		return
	_move_straight(p)


func _move_straight(p: Vector3) -> void:
	p = _clamp_to_area(p)
	if _beside_cliffs(p):
		position = _keep_out(p, BODY * 2.0)
	else:
		position = _settle(p, floor_at(p.x, p.z, BODY), 1.0)


## Slows any part of the velocity that heads into the ceiling or the edge,
## the closer it gets, so the drone eases to a stop there.
func _soften_at_limits() -> void:
	if velocity.y > 0.0:
		velocity.y *= clampf((ceiling - position.y) / SOFT_BAND, 0.0, 1.0)
	var soft := minf(SOFT_BAND, edge * 0.5)
	for axis: int in [0, 2]:
		var v: float = velocity[axis]
		var p: float = position[axis] - (centre.x if axis == 0 else centre.y)
		if v * p > 0.0:
			velocity[axis] = v * clampf((edge - absf(p)) / soft, 0.0, 1.0)
	if off_island():
		_soften_at_rock()


## The same in front of the cliffs and at the lowest it flies beside them.
func _soften_at_rock() -> void:
	if velocity.y < 0.0:
		velocity.y *= clampf((position.y - XoriaRimShape.LOWEST) / SOFT_BAND, 0.0, 1.0)
	if position.y >= 0.0:
		return
	var out := Vector2(position.x, position.z).normalized()
	var flat := Vector2(velocity.x, velocity.z)
	var inward := -flat.dot(out)
	var gap := rock_gap(position)
	if inward <= 0.0 or gap > ROCK_BAND:
		return
	if position.y > -LIFT_FROM and inward > 0.2 and velocity.y > -0.2:
		velocity.y = maxf(velocity.y, MIN_CLIMB)
	flat += out * inward * (1.0 - clampf(gap / ROCK_BAND, 0.0, 1.0))
	velocity.x = flat.x
	velocity.z = flat.y


## Starts the drone at a camera transform given in board space: where it is
## and which way it looks (any roll is dropped).
func start_at(xf: Transform3D) -> void:
	var fwd := -xf.basis.z.normalized()
	yaw = atan2(-fwd.x, -fwd.z)
	pitch = clampf(asin(clampf(fwd.y, -1.0, 1.0)), deg_to_rad(LOOK_DOWN), deg_to_rad(LOOK_UP))
	position = _clamp_to_area(xf.origin)
	position.y = maxf(position.y, floor_at(position.x, position.z))
	velocity = Vector3.ZERO
