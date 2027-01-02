class_name XoriaFreeFlight
extends RefCounted
## Free drone flight (issue #47, feature 16): Explore mode's drone, and later
## the drift during the other side's turn. Plain maths in board space, tested
## headless; the camera rig owns one and puts the camera where it says.
##
## The drone flies level in the way it faces (moving forward never dives),
## rises and sinks on its own controls, and looks around freely. It glides
## from a floor just above the ground, grass and water up to a ceiling high
## enough to see all nine lands. Near a roof or a rock it rises softly over it;
## where there is room it goes under instead (a bridge, a deck, the branches of a
## tree) and slides round trunks and posts (room). It never lands. At the ceiling or the outer edge it slows and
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
## The gaps between what stands there (XoriaDroneRoom), or null to fly only over it.
var room: XoriaDroneRoom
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
	var above := position.y - (_berth(_here()).x if _in_room(position) else floor_at(position.x, position.z))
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
	if _in_room(position) and _in_room(p):
		_fly_through(p, delta)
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


# --- Between things ---------------------------------------------------------------

## With room to spare the drone keeps this much more off the ground, and off what
## is over it, in metres; in a tight gap it goes through the middle.
const OVER := 0.2
const UNDER := 0.1
## A step this high is taken as it comes, without stopping for it (metres).
const STEP := 0.12
## The ways tried round a trunk or a post, in degrees off the way it flies.
const ROUND: Array[float] = [20.0, 40.0, 60.0, 80.0, 90.0]
## Sliding along something keeps at least this share of the speed.
const SLIDES := 0.45
## The side it last went round something by, so that it doesn't dither.
var _side := 1.0


## Flying low at something with a gap under it just aside, such as a bridge over
## a stream, the drone lines itself up with the gap: this far aside at most
## (metres), turning this much at most (degrees), and looking this far past it.
const LANE_ASIDE := 0.75
const LANE_TURNS: Array[float] = [0.0, 12.0, -12.0, 24.0, -24.0]
const LANE_PAST := 1.5
## Only this close to the ground, about level with the arch of a low bridge:
## flying higher goes over as ever (metres).
const LANE_LOW := 0.75
## On the way through it stays lower than elsewhere, so it sinks in good time.
const LANE_OVER := 0.05
## How many steps it waits before it looks for a way under again.
const LANE_WAIT := 6
## How fast it bends into the way through (shares a second).
const LANE_EASE := 9.0
## The way through: in front of the gap, and past it. Empty when there is none.
var _lane := PackedVector2Array()
var _lane_wait := 0
## How far off its own way it is flying to line up (radians).
var _bend := 0.0


func _in_room(p: Vector3) -> bool:
	return room != null and p.y > 0.0 and maxf(absf(p.x), absf(p.z)) < XoriaTerrainHeights.EDGE - BODY


## The free stretch of height the drone is in.
func _here() -> Vector2:
	return room.at(position.x, position.z, position.y)


## The part of a free stretch the drone keeps to.
func _berth(stretch: Vector2) -> Vector2:
	var middle := (stretch.x + stretch.y) * 0.5
	return Vector2(minf(stretch.x + (OVER if _lane.is_empty() else LANE_OVER), middle), maxf(stretch.y - UNDER, middle))


## True while something is over the drone.
func under_cover() -> bool:
	return _in_room(position) and _here().y < XoriaDroneRoom.SKY


## How far up it could go from here, in metres.
func headroom() -> float:
	return maxf(_here().y - position.y, 0.0) if _in_room(position) else INF


## The ground, or whatever else the drone is over.
func ground_below() -> float:
	if _in_room(position):
		return maxf(_here().x - XoriaDroneRoom.APART, 0.0)
	return maxf(terrain.height_at(position.x, position.z), 0.0) if terrain else 0.0


## Moves toward p through the gaps between things: rising or sinking in time for
## what lies ahead, round what can't be gone over or under from here.
func _fly_through(p: Vector3, delta: float) -> void:
	var fast := Vector2(velocity.x, velocity.z).length()
	_bend = lerpf(_bend, _lane_bend(fast), 1.0 - exp(-LANE_EASE * delta))
	var keep := _berth_ahead(fast)
	var climb := (MIN_CLIMB + fast) * delta
	var y := p.y
	var goal := clampf(y, keep.x, keep.y)
	if y != goal:
		y = move_toward(y, goal, minf(climb, RISE_RATE * absf(goal - y) * delta))
		if velocity.y * (goal - y) < 0.0:
			velocity.y = 0.0
	var here := _here()
	y = clampf(y, here.x, here.y)
	# In short steps, so it can't pass through a post on the way.
	var way := Vector2(p.x - position.x, p.z - position.z).rotated(_bend)
	var steps := maxi(1, ceili(way.length() / XoriaDroneRoom.CELL))
	for i in steps:
		if _step_to(way / steps, y):
			continue
		# It is in front of something it will go over or under: get there first.
		here = _here()
		var ahead := room.on_from(here, position.x + way.x / steps, position.z + way.y / steps, y)
		if ahead != XoriaDroneRoom.SHUT and _lane.is_empty():
			var berth := _berth(ahead)
			position.y = clampf(move_toward(position.y, clampf(position.y, berth.x, berth.y), climb), here.x, here.y)
			return
		var turned := false
		for side: float in [_side, -_side]:
			for angle in ROUND:
				var off := deg_to_rad(angle) * side
				if _step_to((way / steps).rotated(off) * maxf(cos(off), SLIDES), y):
					turned = true
					_side = side
					break
			if turned:
				break
		if not turned and not _lane.is_empty():
			# It didn't fit after all: over it next.
			_lane.clear()
			_lane_wait = LANE_WAIT * 10
			break
		if not turned:
			velocity.x = 0.0
			velocity.z = 0.0
			break
	here = _here()
	position.y = clampf(y, here.x, here.y)


## Moves on by way at height y if there is room, or only a small step up or down.
func _step_to(way: Vector2, y: float) -> bool:
	var here := _here()
	var next := room.on_from(here, position.x + way.x, position.z + way.y, y)
	if next == XoriaDroneRoom.SHUT:
		return false
	var fits := clampf(y, next.x, next.y)
	if absf(fits - y) > STEP or fits < here.x or fits > here.y:
		return false
	position = Vector3(position.x + way.x, fits, position.z + way.y)
	return true


## The heights (lowest, highest) that suit both here and the way ahead, as far
## as it looks. What is nearer counts first.
func _berth_ahead(fast: float) -> Vector2:
	var stretch := _here()
	var keep := _berth(stretch)
	if fast < 0.05:
		return keep
	var reach := LOOKAHEAD * minf(fast, 1.0) + fast * LOOKAHEAD_TIME
	var way := (Vector2(velocity.x, velocity.z) / fast).rotated(_bend)
	var steps := ceili(reach / (XoriaDroneRoom.CELL * 2.0))
	# The way through a gap is the low one.
	var y := position.y if _lane.is_empty() else minf(position.y, stretch.x + LANE_OVER)
	for i in range(1, steps + 1):
		var at := _lane_at(reach * i / steps) if not _lane.is_empty() else way * reach * (float(i) / steps)
		y = clampf(y, keep.x, keep.y)
		stretch = room.on_from(stretch, position.x + at.x, position.z + at.y, y)
		if stretch == XoriaDroneRoom.SHUT:
			break
		var next := _berth(stretch)
		if maxf(keep.x, next.x) > minf(keep.y, next.y):
			break
		keep = Vector2(maxf(keep.x, next.x), minf(keep.y, next.y))
	return keep


## How far off its own way the drone should fly to get through the gap ahead
## (radians): none when there is nothing to line up with.
func _lane_bend(fast: float) -> float:
	if fast < 0.05 or velocity.y > 0.1:
		_lane.clear()
		return 0.0
	var way := Vector2(velocity.x, velocity.z) / fast
	var here := Vector2(position.x, position.z)
	if _lane.is_empty():
		_lane_wait -= 1
		if _lane_wait > 0 or position.y - _here().x > LANE_LOW:
			return 0.0
		_lane_wait = LANE_WAIT
		_find_lane(here, way, LOOKAHEAD * minf(fast, 1.0) + fast * LOOKAHEAD_TIME)
	while not _lane.is_empty() and (_lane[0] - here).dot(way) < 0.06:
		_lane.remove_at(0)
	if _lane.is_empty():
		return 0.0
	var off := way.angle_to(_lane[0] - here)
	if absf(off) > PI / 3.0:
		_lane.clear()
		return 0.0
	return off


## The spot s metres further along the way through, from where the drone is.
func _lane_at(s: float) -> Vector2:
	var from := Vector2(position.x, position.z)
	var at := from
	for stop in _lane:
		var leg := at.distance_to(stop)
		if s <= leg:
			return at.move_toward(stop, s) - from
		s -= leg
		at = stop
	return at - from


## Looks for a way under what the drone would otherwise have to go over.
func _find_lane(here: Vector2, way: Vector2, reach: float) -> void:
	# As if it were already down where the gap is.
	var start := Vector3(position.x, minf(position.y, _here().x + LANE_OVER), position.z)
	var blocked := _clear_for(start, here + way * reach).x
	if blocked >= reach - 0.01:
		return
	var side := way.orthogonal()
	var before := maxf(blocked - 0.25, 0.1)
	for k in int(LANE_ASIDE / XoriaDroneRoom.CELL) * 2 + 1:
		var aside := (k + 1) / 2 * XoriaDroneRoom.CELL * (1.0 if k % 2 == 0 else -1.0)
		var mouth := here + way * before + side * aside
		var into := _clear_for(start, mouth)
		if into.x < here.distance_to(mouth) - 0.01:
			continue
		for turn_by in LANE_TURNS:
			var past := mouth + way.rotated(deg_to_rad(turn_by)) * LANE_PAST
			var through := _clear_for(Vector3(mouth.x, into.y, mouth.y), past)
			if through.x >= LANE_PAST - 0.01 and through.z > 0.0:
				_lane = PackedVector2Array([mouth, past])
				return


## How far the drone gets straight from a spot to another staying about as low
## as it is, how high it is there, and whether something was over it (over 0).
func _clear_for(from: Vector3, to: Vector2) -> Vector3:
	var a := Vector2(from.x, from.z)
	var length := a.distance_to(to)
	var stretch := room.at(from.x, from.z, from.y)
	var y := from.y
	var cover := 0.0
	var steps := maxi(1, ceili(length / (XoriaDroneRoom.CELL * 0.8)))
	for i in range(1, steps + 1):
		var at := a.lerp(to, float(i) / steps)
		stretch = room.on_from(stretch, at.x, at.y, y)
		if stretch == XoriaDroneRoom.SHUT or stretch.x > from.y + LOW_RISE or stretch.x > y + STEP:
			return Vector3(length * (i - 1) / steps, y, cover)
		if stretch.y < XoriaDroneRoom.SKY:
			cover = 1.0
		y = clampf(y, stretch.x, stretch.y)
	return Vector3(length, y, cover)


## Rising more than this is going over something, not along the ground (metres).
const LOW_RISE := 0.25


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
	if _in_room(position) and _in_room(p):
		_slide_to(p)
		return
	if _beside_cliffs(p):
		position = _keep_out(p, BODY * 2.0)
	else:
		position = _settle(p, floor_at(p.x, p.z, BODY), 1.0)


## The same between things: straight there in short steps, over or under what is
## in the way, and stopping at what is neither.
func _slide_to(p: Vector3) -> void:
	var way := p - position
	var steps := clampi(ceili(Vector2(way.x, way.z).length() / XoriaDroneRoom.CELL), 1, 200)
	var from := position
	for i in steps:
		var to := from + way * (float(i + 1) / steps)
		var next := room.on_from(_here(), to.x, to.z, to.y)
		if next == XoriaDroneRoom.SHUT:
			break
		var berth := _berth(next)
		position = Vector3(to.x, clampf(to.y, berth.x, berth.y), to.z)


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
	if _in_room(position):
		var berth := _berth(_here())
		position.y = clampf(position.y, berth.x, berth.y)
	else:
		position.y = maxf(position.y, floor_at(position.x, position.z))
	velocity = Vector3.ZERO
