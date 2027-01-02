class_name XoriaFlightPath
extends RefCounted
## The drone's way from one land's play view to the next (issue #16, made calm
## on 16 Dec, a bird's flight since 23 Dec): it swoops down from the view of the
## land just played, turning to face the way it flies and lifting its gaze to
## the horizon, follows the land closely toward the next one, and climbs and
## turns back into the next play view.
##
## Built once when the flight starts, so each frame only looks up where the
## drone is. Calm by design:
## - the drone is smaller than the people (24 Dec): the ground track winds from
##   one view's spot to the next between houses, trees and rocks
##   (XoriaTerrainHeights.route), under bridges and branches where there is room
##   (XoriaDroneRoom), or runs smoothly through flight_route's
##   waypoints, easing in and out and slower near the ground (travel);
## - the swoop and the climb are eased over the flight's time, not over the
##   ground, so a tall drop on a short hop (a phone's high play views, cliff
##   falls next to the pirate cove) is as soft as any other;
## - what it cannot get round it rises over, and sinks back after it on well-rounded slopes, never stepping;
## - the gaze lifts and sinks together with the drone, so the lands fill the
##   picture while it is high. It never rolls.
##
## Everything is in board space (metres, the board's own axes).

const M = preload("res://game/camera/camera_math.gd")

## Spacing of the sampled ground track, in metres.
const SPACING := 0.1
## The way is worked out at this many steps of the flight's time.
const STEPS := 240
## Points per piece of a curved ground track, before resampling.
const PIECE_STEPS := 48
## The share of the flight's time spent sinking, and as much climbing; between
## them it flies level.
const DIP_SHARE := 0.42
## How low the level part lies, as a share of the lower play view's height.
## Never below eye height over the ground.
const LOW_SHARE := 0.0
## How the view looks on the low part: degrees below level, so the horizon
## sits near the top of the picture.
const LOOK_PITCH := -7.0
## Facing back south there is only empty sky past the board, so the view looks
## down far enough that it fills no more than this share of the picture. Facing
## north, with the mountains and the sky ahead, there is no such limit; a turn
## in between is held to it in part.
const SKY := 0.15
## A view turned this far at most has the lands and the mountains behind them in
## the picture, whatever lies ahead (degrees from north).
const NORTHWARD := 60.0
## A flight back within this many degrees of straight south only ever turns all
## the way or not at all; others try this many smaller turns.
const STRAIGHT_BACK := 150.0
const TURN_TRIES := 6
## Looking down for that never goes steeper than this (degrees).
const STEEPEST := -50.0
## Where even that would leave more than this share of the picture empty,
## because the flight runs out over the south edge or along it, the view turns
## less that way, or not at all: it stays facing the lands and the drone backs
## away from them.
const TURN_SKY := 0.4
## How far out the land still fills the picture, from the middle of the board
## (metres): the board's edge.
const EDGE := 18.0
## The empty share is measured at this many places across the picture, and at
## every few steps of the flight's time.
const SKY_COLUMNS := 3
const SKY_EVERY := 8
## The land's top is looked for every so many metres ahead.
const SKY_LOOK := 1.5
## How long the gaze takes to settle after it looks down, in steps.
const SKY_ROUND := 14
## The furthest the view turns from north to face the way it flies (degrees).
## 180 faces every way; less keeps some flights gliding sideways.
const TURN_LIMIT := 180.0
## The share of the time spent turning into the way ahead, and as much turning
## back to north over the next land. Shorter than the swoop, so the drone faces
## forward before it is under way.
const TURN_SHARE := 0.4
## A flight back south has turned to north again by this share of its time: its
## last part climbs past the board's south edge, with nothing ahead to see.
const SOUTH_TURNED := 0.8
## The way between things is rounded off over this many metres either side, in
## ROUND_PASSES passes, so the drone curves past them and never zigzags.
const WEAVE_ROUND := 0.9
## Within this many metres of either play view the drone is still coming down or
## already climbing (tests look at the part between).
const END_EASE := 5.0
## On the low part the drone flies at this share of its fastest speed: a small
## drone near the ground slows down.
const LOW_SPEED := 0.65
## How long the rise over an obstacle takes to round off, in seconds.
const ROUND_SECONDS := 0.65
const ROUND_PASSES := 3
## A little room on top of the clearance, against rounding errors (metres).
const CLEAR_SPARE := 0.05
## And a little further round, for what shows only between two steps (metres).
const LOOK_SPARE := 0.2
## How far the heading looks along a curved track, in metres.
const HEADING_REACH := 3.0
## A change of speed between two stretches eases in over this share of the way
## either side of the point between them.
const SPEED_EASE := 0.04
## And swinging round into or out of reverse takes this share either side.
const SWING_EASE := 0.1

## The way, one point per step of the flight's time.
var points := PackedVector3Array()
## Distance along the way to each point, in metres.
var along := PackedFloat32Array()
var length := 0.0
var _pitch_from := 0.0
var _pitch_to := 0.0
## The heights of the two play views and of the level part between them.
var _h_from := 0.0
var _h_to := 0.0
var _low := 0.0
## How high the land has the drone fly at each step of the flight's time, on
## the low part. Empty over flat ground (_low all the way).
var _follow := PackedFloat32Array()
## At each point of the ground track: where it is, and the heading (radians
## about up, 0 = the play views' own).
static var _travel := PackedFloat32Array()
var _track_points := PackedVector2Array()
var _yaw := PackedFloat32Array()
## The furthest the view turns toward the way ahead, and how it looks on the
## level part (degrees). The rig sets them from its Inspector settings.
var turn_limit := TURN_LIMIT
var look := LOOK_PITCH
## The most empty sky past the board in the picture (0 to 1; 1 is no limit),
## the steepest the view looks down for it (degrees), and by when a flight
## south has turned back. Set from the rig's Inspector settings too.
var sky := SKY
var steepest := STEEPEST
var south_turned := SOUTH_TURNED
var turn_sky := TURN_SKY
## By what share of its time this flight has turned back to north: a sideways one
## faces its way to the end, one straight back south turns by south_turned.
var _turned := 1.0
## The heights, tilts and speeds set for a drawn route: how much is
## added to the height (metres) and the tilt (radians) at each step of the
## flight's time, how far along the track the drone is at each step (empty: as
## travel), and where along it (0 to 1) each dot lies.
var _lift := PackedFloat32Array()
var _tilt := PackedFloat32Array()
var _paced := PackedFloat32Array()
## The heading at each step of the flight's time where the camera is aimed or
## its turning chosen (empty: as the path runs).
var _turns := PackedFloat32Array()
## Which stretches are flown in reverse (empty: none), and the whole turns the
## headings have gone round by the end of such a flight.
var _backward := PackedByteArray()
var _home := 0.0
var dot_places := PackedFloat32Array()
## The land, only while the path is worked out.
## How soon the drone is down on the level part, and how late it leaves it.
var _share := DIP_SHARE
## When (0 to 1) it goes through the water's surface, in and out again, on a
## flight that dips under (XoriaFlightDive); both 0 on any other.
var under := Vector2.ZERO

var _terrain: XoriaTerrainHeights
## Between things: the lowest and highest the middle of the drone may be at each
## step of the flight's time (empty: only over them).
var _floors := PackedFloat32Array()
var _roofs := PackedFloat32Array()
var _headroom := HEADROOM
var _least_headroom := LEAST_HEADROOM
var _aside := ASIDE
## How far it can rise above its way at each step, smoothly (empty: as it likes).
var _spares := PackedFloat32Array()
## The gaze on the low part (radians) at each step of the flight's time.
var _gaze := PackedFloat32Array()


## Builds the path between two rig poses (target, distance, pitch). route is a
## list of ground waypoints between the two views, in flying order (only x and
## z count; empty for a straight track). eye is the height of the low part
## over the ground. terrain may be null (flat). climb is how fast the drone rises
## over things in its way (metres a second) on a flight of `seconds`.
static func build(from: Dictionary, to: Dictionary, route: PackedVector3Array,
		terrain: XoriaTerrainHeights = null, eye: float = 0.8, clearance: float = 0.35,
		radius: float = 0.25, climb: float = 5.0, seconds: float = 3.0,
		turn_limit: float = TURN_LIMIT,
		look: float = LOOK_PITCH, low_share: float = LOW_SHARE,
		sky: float = SKY, steepest: float = STEEPEST, south_turned: float = SOUTH_TURNED,
		turn_sky: float = TURN_SKY, vfov: float = 50.0, aspect: float = 16.0 / 9.0,
		tweaks: PackedVector3Array = PackedVector3Array(),
		aims: PackedVector2Array = PackedVector2Array(),
		legs: PackedVector3Array = PackedVector3Array(),
		sea: XoriaSeaRoom = null) -> XoriaFlightPath:
	var path := XoriaFlightPath.new()
	path.turn_limit = turn_limit
	path.look = look
	path.sky = sky
	path.steepest = minf(steepest, look)
	path.south_turned = south_turned
	path.turn_sky = turn_sky
	path._terrain = terrain
	var a := M.pose_position(from["target"], from["distance"], from["pitch"])
	var b := M.pose_position(to["target"], to["distance"], to["pitch"])
	path._pitch_from = deg_to_rad(from["pitch"])
	path._pitch_to = deg_to_rad(to["pitch"])
	path._h_from = a.y
	path._h_to = b.y
	path._low = maxf(eye, minf(a.y, b.y) * low_share)
	var ctrl := PackedVector2Array([Vector2(a.x, a.z)])
	for p in route:
		ctrl.append(Vector2(p.x, p.z))
	ctrl.append(Vector2(b.x, b.z))
	var line := _resample_2d(_track(ctrl), SPACING)
	var track := line
	if sea:
		if terrain == null or terrain.room == null or not route.is_empty():
			return null
		track = path._find_dive(line, terrain, sea, eye, clearance, climb, seconds)
		if track.is_empty():
			return null
	elif terrain and route.is_empty():
		track = _between_things(line, terrain)
	# Speeds first: they decide where the drone is when.
	var tuned := not route.is_empty() and tweaks.size() == route.size()
	if tuned:
		path._place_dots(track, route)
		path._set_pace(legs)
		path._mark_reverse(legs)
	if terrain and not sea:
		if terrain.room:
			path._go_through(track, route.is_empty(), eye, clearance, climb, seconds,
				tweaks if tuned else PackedVector3Array())
		else:
			path._follow = path._follow_land(track, terrain, path._low, eye, clearance, radius, climb, seconds)
	path._track_points = track
	if tuned:
		path._set_lift(tweaks, terrain, clearance, radius)
	path._find_spares()
	for i in STEPS + 1:
		var g := path._ground_at(track, float(i) / STEPS)
		path.points.append(Vector3(g.x, path._height(float(i) / STEPS), g.y))
	path._measure()
	path._headings(track, not route.is_empty())
	var tan_v := tan(deg_to_rad(vfov) * 0.5)
	path._keep_off_the_void(tan_v, aspect)
	path._face_back(track)
	path._look_over_land(tan_v, aspect)
	if sea:
		path._look_under_water()
	if tuned:
		path._set_aim(aims)
		path._set_turning(legs)
		path._set_tilt(tweaks)
	path._terrain = null
	return path


## The height at time t (0 to 1): down from the first view onto the height the
## land asks for, along with it, and up into the next view.
func _height(t: float) -> float:
	var low := _low
	if not _follow.is_empty():
		var step := clampf(t, 0.0, 1.0) * STEPS
		var i := mini(floori(step), STEPS - 1)
		low = lerpf(_follow[i], _follow[i + 1], step - i)
	return low + (_h_from - low) * (1.0 - _smoother(t / _share)) \
		+ (_h_to - low) * _smoother((t - 1.0 + _share) / _share) + _sample(_lift, t)


## The value at time t of a list with one value per step (0 if empty).
static func _sample(values: PackedFloat32Array, t: float) -> float:
	if values.is_empty():
		return 0.0
	var step := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(floori(step), STEPS - 1)
	return lerpf(values[i], values[i + 1], step - i)


## How far along the track (0 to 1) this flight is at time t.
func along_at(t: float) -> float:
	return travel(t) if _paced.is_empty() else _sample(_paced, t)


## When (0 to 1) this flight is at s of its way along the track.
func time_at(s: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for i in 20:
		var mid := (lo + hi) * 0.5
		if along_at(mid) < s:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## Where along the track each dot of a drawn route lies, in order.
func _place_dots(track: PackedVector2Array, route: PackedVector3Array) -> void:
	var from := 0
	for p in route:
		var at := Vector2(p.x, p.z)
		var best := from
		for i in range(from, track.size()):
			if track[i].distance_squared_to(at) < track[best].distance_squared_to(at):
				best = i
		from = best
		dot_places.append(float(best) / (track.size() - 1))


## The change at s along the way from the changes asked for at some places: none
## at either end, and an easy blend from one to the next.
static func _blend(places: PackedVector2Array, s: float) -> float:
	var last := Vector2.ZERO
	for p in places:
		if s < p.x:
			return lerpf(last.y, p.y, smoothstep(last.x, p.x, s))
		last = p
	return lerpf(last.y, 0.0, smoothstep(last.x, 1.0, s)) if last.x < 1.0 else last.y


## The share of its time a flight with these stretch speeds takes against one
## without: slowing one stretch makes the flight longer rather than the rest
## faster. places are where the points lie along the way.
static func time_share(places: PackedFloat32Array, legs: PackedVector3Array) -> float:
	if legs.size() != places.size() + 1:
		return 1.0
	var sum := 0.0
	for i in 100:
		sum += 1.0 / maxf(_speed_at(places, legs, (i + 0.5) / 100.0), 0.1)
	return sum / 100.0


## The speed at s of the way: each stretch its own, easing from one to the next
## as the drone passes the point between them.
static func _speed_at(places: PackedFloat32Array, legs: PackedVector3Array, s: float) -> float:
	var speed := legs[0].x
	for i in places.size():
		speed += (legs[i + 1].x - legs[i].x) \
			* smoothstep(places[i] - SPEED_EASE, places[i] + SPEED_EASE, s)
	return speed


func _set_pace(legs: PackedVector3Array) -> void:
	if legs.size() != dot_places.size() + 1:
		return
	var plain := true
	for l in legs:
		plain = plain and is_equal_approx(l.x, 1.0)
	if plain:
		return
	# The drone's own pace, sped up or slowed where asked; then the whole is
	# scaled, more than once, until it ends exactly at the end.
	var scale := 1.0
	for pass_i in 8:
		_paced = PackedFloat32Array([0.0])
		var s := 0.0
		for i in STEPS:
			var step := travel(float(i + 1) / STEPS) - travel(float(i) / STEPS)
			s += step * scale * maxf(_speed_at(dot_places, legs, s), 0.1)
			_paced.append(s)
		scale /= maxf(s, 0.001)
	var total := _paced[STEPS]
	for i in _paced.size():
		_paced[i] /= total


## Turns the camera toward the places aimed at from some points, easing to them
## from the way it flies and back again. Between two such points the spot looked
## at moves from one to the other, so the same spot stays in view.
func _set_aim(aims: PackedVector2Array) -> void:
	if aims.size() != dot_places.size():
		return
	var spots: Array[Vector3] = [] # x: place along the way, then the spot
	var keys := PackedVector2Array()
	for i in aims.size():
		if aims[i].x > XoriaFlightRoutes.AUTO:
			spots.append(Vector3(dot_places[i], aims[i].x, aims[i].y))
			keys.append(Vector2(dot_places[i], 1.0))
	if spots.is_empty():
		return
	var base := PackedFloat32Array()
	var off := PackedFloat32Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var s := along_at(t)
		var spot := Vector2(spots[0].y, spots[0].z)
		for k in range(1, spots.size()):
			spot = spot.lerp(Vector2(spots[k].y, spots[k].z),
				smoothstep(spots[k - 1].x, spots[k].x, s))
		var to := spot - _ground_at(_track_points, t)
		base.append(_yaw_at(t))
		off.append(wrapf(heading_of(to) - base[i], -PI, PI) if to.length() > 0.05 \
			else (off[i - 1] if i > 0 else 0.0))
	# Carried on from the first point aimed from, both ways, so it never flips.
	var first := clampi(roundi(time_at(spots[0].x) * STEPS), 0, STEPS)
	for i in range(first + 1, STEPS + 1):
		off[i] = off[i - 1] + wrapf(off[i] - off[i - 1], -PI, PI)
	for i in range(first - 1, -1, -1):
		off[i] = off[i + 1] + wrapf(off[i] - off[i + 1], -PI, PI)
	var turns := PackedFloat32Array()
	for i in STEPS + 1:
		turns.append(base[i] + off[i] * _blend(keys, along_at(float(i) / STEPS)))
	_turns = turns


## On the stretches where it is chosen, turns from the heading at the start to
## the one at the end at the chosen time, the short way round or the other.
func _set_turning(legs: PackedVector3Array) -> void:
	if legs.size() != dot_places.size() + 1:
		return
	for k in legs.size():
		var mode := int(legs[k].y)
		var other := int(legs[k].z) & XoriaFlightRoutes.OTHER_WAY != 0
		if mode == XoriaFlightRoutes.TURN_PATH and not other:
			continue
		if _turns.is_empty():
			var turns := PackedFloat32Array()
			for i in STEPS + 1:
				turns.append(_yaw_at(float(i) / STEPS))
			_turns = turns
		var i0 := roundi(time_at(dot_places[k - 1]) * STEPS) if k > 0 else 0
		var i1 := roundi(time_at(dot_places[k]) * STEPS) if k < dot_places.size() else STEPS
		if i1 <= i0:
			continue
		var start := _turns[i0]
		var by := wrapf(_turns[i1] - start, -PI, PI)
		if other:
			by -= signf(by) * TAU
		# What comes after carries on from the new heading (a whole turn apart).
		var carry := start + by - _turns[i1]
		for i in range(i1, STEPS + 1):
			_turns[i] += carry
		for i in range(i0, i1):
			var u := float(i - i0) / (i1 - i0)
			if mode == XoriaFlightRoutes.TURN_EARLY:
				u = clampf(u * 2.0, 0.0, 1.0)
			elif mode == XoriaFlightRoutes.TURN_LATE:
				u = clampf(u * 2.0 - 1.0, 0.0, 1.0)
			_turns[i] = start + by * _smoother(u)


## Height over the ground, where set for a dot: never down into anything.
func _set_lift(tweaks: PackedVector3Array, terrain: XoriaTerrainHeights,
		clearance: float, radius: float) -> void:
	var keys := PackedVector2Array()
	for i in dot_places.size():
		if tweaks[i].x > XoriaFlightRoutes.AUTO:
			var t := time_at(dot_places[i])
			var g := _ground_at(_track_points, t)
			var ground := terrain.height_at(g.x, g.y) if terrain else 0.0
			var i_t := clampi(roundi(t * STEPS), 0, STEPS)
			if not _roofs.is_empty() and _roofs[i_t] < XoriaDroneRoom.SKY:
				ground = _floors[i_t] - XoriaDroneRoom.APART
			keys.append(Vector2(dot_places[i], ground + tweaks[i].x - _height(t)))
	if keys.is_empty():
		return
	var lift := PackedFloat32Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var add := _blend(keys, along_at(t))
		if add < 0.0 and terrain:
			var g := _ground_at(_track_points, t)
			var auto := _height(t)
			var floor_y := terrain.highest_near(g.x, g.y, radius) + clearance
			if not _floors.is_empty():
				floor_y = _floors[i] + clearance - XoriaDroneRoom.APART
			add = maxf(add, minf(floor_y, auto) - auto)
		if add > 0.0 and not _roofs.is_empty():
			add = minf(add, maxf(_roofs[i] - _headroom - _height(t), 0.0))
		lift.append(add)
	_lift = lift


## The tilt, where set for a dot.
func _set_tilt(tweaks: PackedVector3Array) -> void:
	var keys := PackedVector2Array()
	for i in dot_places.size():
		if tweaks[i].y > XoriaFlightRoutes.AUTO:
			var t := time_at(dot_places[i])
			# basis.z points back: looking down, it points up.
			var own := -asin(clampf(frame(t).basis.z.y, -1.0, 1.0))
			keys.append(Vector2(dot_places[i], deg_to_rad(tweaks[i].y) - own))
	if keys.is_empty():
		return
	var tilt := PackedFloat32Array()
	for i in STEPS + 1:
		tilt.append(_blend(keys, along_at(float(i) / STEPS)))
	_tilt = tilt


## Where on the ground track the drone is at time t (0 to 1).
func _ground_at(track: PackedVector2Array, t: float) -> Vector2:
	var at := along_at(t) * (track.size() - 1)
	var i := clampi(floori(at), 0, track.size() - 2)
	return track[i].lerp(track[i + 1], at - i)


## How far along the track (0 to 1) the drone is at time t (0 to 1): it eases in
## and out like every camera move, and slows down on the low part.
static func travel(t: float) -> float:
	if _travel.is_empty():
		var total := 0.0
		_travel.append(0.0)
		for i in STEPS:
			var u := (i + 0.5) / STEPS
			var ease_in := smoothstep(0.0, XoriaCameraRig.EASE_SHARE, u)
			var ease_out := smoothstep(0.0, XoriaCameraRig.EASE_SHARE, 1.0 - u)
			total += ease_in * ease_out * lerpf(1.0, LOW_SPEED, dip_at(u))
			_travel.append(total)
		for i in _travel.size():
			_travel[i] /= total
	var step := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(floori(step), STEPS - 1)
	return lerpf(_travel[i], _travel[i + 1], step - i)


## The straight track led between the things in its way (the terrain's route),
## in soft curves that start and end on the straight track's own ends.
## With the two ends of a way through the sea (XoriaFlightDive) it goes by those.
static func _between_things(line: PackedVector2Array, terrain: XoriaTerrainHeights,
		through := PackedVector2Array()) -> PackedVector2Array:
	var n := line.size()
	var found := PackedVector2Array()
	if through.is_empty():
		found = terrain.route(line[0], line[n - 1])
	else:
		# Straight in and straight out: the bends come before and after.
		var run := (through[1] - through[0]).normalized() * XoriaFlightDive.RUN
		found = terrain.route(line[0], through[0] - run)
		found.append_array(through)
		found.append_array(terrain.route(through[1] + run, line[n - 1]))
	var way := _resample_2d(found, SPACING)
	var m := way.size()
	var a := line[0]
	var b := line[n - 1]
	var half := roundi(WEAVE_ROUND / SPACING)
	var pad := half * ROUND_PASSES
	# How far the way strays from the straight one, still at both ends.
	var across := PackedFloat32Array()
	var down := PackedFloat32Array()
	across.resize(m + 2 * pad)
	down.resize(m + 2 * pad)
	for i in m:
		var off := way[i] - a.lerp(b, float(i) / (m - 1))
		across[i + pad] = off.x
		down[i + pad] = off.y
	# Past either end it goes on mirrored through that end, so the rounding leaves
	# both ends where they are and the drone sets off the way the way does.
	for i in range(1, pad + 1):
		var near := mini(i, m - 1)
		across[pad - i] = -across[pad + near]
		down[pad - i] = -down[pad + near]
		across[pad + m - 1 + i] = -across[pad + m - 1 - near]
		down[pad + m - 1 + i] = -down[pad + m - 1 - near]
	for pass_i in ROUND_PASSES:
		across = _box_blur(across, half)
		down = _box_blur(down, half)
	var out := PackedVector2Array()
	for i in m:
		out.append(a.lerp(b, float(i) / (m - 1)) + Vector2(across[i + pad], down[i + pad]))
	return _resample_2d(out, SPACING)


## How far down into the level part the flight is at time t: 0 at either play
## view, 1 on the level part. The gaze goes with it.
static func dip_at(t: float, share: float = DIP_SHARE) -> float:
	return _smoother(t / share) * _smoother((1.0 - t) / share)


## The camera's transform in board space at time t (0 to 1).
func frame(t: float) -> Transform3D:
	var ground := _ground_at(_track_points, t)
	var pos := Vector3(ground.x, _height(t), ground.y)
	var dip := dip_at(t, _share)
	var step := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(floori(step), STEPS - 1)
	var gaze := lerpf(_gaze[i], _gaze[i + 1], step - i)
	var pitch := lerpf(lerpf(_pitch_from, _pitch_to, _smoother(t)), gaze, dip)
	pitch += _sample(_tilt, t)
	return Transform3D(Basis(Vector3.UP, _yaw_at(t)) * Basis(Vector3.RIGHT, pitch), pos)


## How far round the view is turned at time t (0 to 1), in radians.
func _yaw_at(t: float) -> float:
	if not _turns.is_empty():
		return _sample(_turns, t)
	var at := along_at(t) * (_yaw.size() - 1)
	var j := clampi(floori(at), 0, _yaw.size() - 2)
	var yaw := lerpf(_yaw[j], _yaw[j + 1], at - j)
	return lerpf(_home, yaw * _smoother(t / TURN_SHARE), _smoother((_turned - t) / TURN_SHARE))


## How far a view turned by yaw looks back south: 0 north, 1 straight south.
static func _southness(yaw: float) -> float:
	return (1.0 - cos(yaw)) * 0.5


## Turns a flight sideways or back south less, or not at all, when facing its way would show
## mostly empty sky: the widest turn that keeps the lands in the picture.
func _keep_off_the_void(tan_v: float, aspect: float) -> void:
	if turn_sky >= 1.0:
		return
	var whole := 0.0
	for y in _yaw:
		whole = maxf(whole, absf(y))
	if whole <= deg_to_rad(NORTHWARD):
		return
	var full := _yaw
	# Nearly straight back: turned all the way or not at all, never sideways.
	var tries := 1 if whole > deg_to_rad(STRAIGHT_BACK) else TURN_TRIES
	for k in tries + 1:
		if k > 0:
			_yaw = full.duplicate()
			for i in _yaw.size():
				_yaw[i] *= 1.0 - float(k) / tries
		if _lands_in_view(tan_v, aspect):
			return


## Whether the low part of the flight shows enough of the lands, however far
## down the view may look. Facing straight back it may be empty for turn_sky of
## the picture; the further north it faces, the more sky belongs there.
func _lands_in_view(tan_v: float, aspect: float) -> bool:
	for k in range(6, 15):
		var t := k / 20.0
		var yaw := _yaw_at(t)
		if absf(yaw) <= deg_to_rad(NORTHWARD):
			continue
		var south := _southness(yaw)
		var g := _ground_at(_track_points, t)
		var pitch := deg_to_rad(lerpf(look, steepest, south))
		var tops := _skyline(Vector3(g.x, _height(t), g.y), yaw, tan_v, aspect, _terrain)
		if _empty_share(tops, pitch, tan_v) > lerpf(1.0, turn_sky, south):
			return false
	return true


## Works out the gaze of the low part: at `look`, or further down where too
## much of the picture would be empty sky past the board's edge.
func _look_over_land(tan_v: float, aspect: float) -> void:
	var level := deg_to_rad(look)
	var steps := STEPS / SKY_EVERY
	var marks := PackedFloat32Array()
	for k in steps + 1:
		var t := float(k) / steps
		var yaw := _yaw_at(t)
		var south := _southness(yaw)
		var pitch := level
		if sky < 1.0 and south > 0.001:
			var g := _ground_at(_track_points, t)
			var eye := Vector3(g.x, _height(t), g.y)
			var lo := deg_to_rad(steepest)
			var hi := level
			var tops := _skyline(eye, yaw, tan_v, aspect, _terrain)
			if _empty_share(tops, hi, tan_v) > sky:
				for pass_i in 6:
					var mid := (lo + hi) * 0.5
					if _empty_share(tops, mid, tan_v) > sky:
						hi = mid
					else:
						lo = mid
				pitch = lerpf(level, lo, south)
		marks.append(pitch)
	_gaze = PackedFloat32Array()
	for i in STEPS + 1:
		var at := float(i) / SKY_EVERY
		var k := mini(floori(at), steps - 1)
		_gaze.append(lerpf(marks[k], marks[k + 1], at - k))
	for pass_i in ROUND_PASSES:
		_gaze = _box_blur(_gaze, SKY_ROUND)


## The top of the land at each of SKY_COLUMNS places across the picture, facing
## yaw from eye: how far ahead it stands and how high over the eye. That is the
## board's edge, or whatever on the way there or on the rim just past it stands
## higher in the picture. Infinitely low where there is no land that way.
static func _skyline(eye: Vector3, yaw: float, tan_v: float, aspect: float,
		terrain: XoriaTerrainHeights) -> PackedVector2Array:
	var tops := PackedVector2Array()
	for k in SKY_COLUMNS:
		var off := atan(tan_v * aspect * (2.0 * (k + 0.5) / SKY_COLUMNS - 1.0))
		var to := yaw - off
		var far := _to_edge(eye, to)
		var best := Vector2(1.0, -INF)
		if far > 0.0:
			best = Vector2(far, -eye.y)
		if terrain:
			var dir := Vector2(-sin(to), -cos(to))
			var d := SKY_LOOK
			while d < far + terrain.MARGIN:
				var h := terrain.height_at(eye.x + dir.x * d, eye.z + dir.y * d)
				if h > 0.0 and (h - eye.y) * best.x > best.y * d:
					best = Vector2(d, h - eye.y)
				d += SKY_LOOK
		tops.append(Vector2(best.x * cos(off), best.y))
	return tops


## The share of the picture above the land's top, looking up or down by pitch.
static func _empty_share(tops: PackedVector2Array, pitch: float, tan_v: float) -> float:
	var sum := 0.0
	var c := cos(pitch)
	var s := sin(pitch)
	for top in tops:
		if is_inf(top.y):
			sum += 1.0
			continue
		# The top in the camera's own axes: how far ahead, how high.
		var depth := top.x * c + top.y * s
		var up := top.y * c - top.x * s
		sum += clampf(0.5 - 0.5 * up / (maxf(depth, 0.001) * tan_v), 0.0, 1.0)
	return sum / tops.size()


## How far it is over the ground to the board's edge from eye, facing yaw: 0
## when the board is not that way at all.
static func _to_edge(eye: Vector3, yaw: float) -> float:
	var near := 0.0
	var far := INF
	var from := Vector2(eye.x, eye.z)
	var dir := Vector2(-sin(yaw), -cos(yaw))
	for axis in 2:
		if absf(dir[axis]) < 0.0001:
			if absf(from[axis]) > EDGE:
				return 0.0
			continue
		var one := (-EDGE - from[axis]) / dir[axis]
		var two := (EDGE - from[axis]) / dir[axis]
		near = maxf(near, minf(one, two))
		far = minf(far, maxf(one, two))
	return far if far > near else 0.0


## The point at distance s along the way.
func position_at(s: float) -> Vector3:
	if s <= 0.0:
		return points[0]
	if s >= length:
		return points[points.size() - 1]
	var i := _index(s)
	var span := maxf(along[i + 1] - along[i], 0.000001)
	return points[i].lerp(points[i + 1], (s - along[i]) / span)


## The highest the way gets above the ground under it, and the lowest, for
## tests: [lowest clearance, its distance along].
func lowest_over(terrain: XoriaTerrainHeights, radius: float) -> Array:
	var worst := INF
	var at := 0.0
	for i in points.size():
		var gap := points[i].y - terrain.highest_near(points[i].x, points[i].z, radius)
		if gap < worst:
			worst = gap
			at = along[i]
	return [worst, at]


func _index(s: float) -> int:
	var lo := 0
	var hi := along.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if along[mid] <= s:
			lo = mid
		else:
			hi = mid
	return lo


func _measure() -> void:
	along = PackedFloat32Array()
	along.resize(points.size())
	along[0] = 0.0
	for i in range(1, points.size()):
		along[i] = along[i - 1] + points[i].distance_to(points[i - 1])
	length = along[along.size() - 1]


## The heading at each point: the way the track runs there (looking
## HEADING_REACH either side, so a bend turns the view softly), or on a drawn
## route toward where it is that far on, so every bend is looked into; at most
## turn_limit from north. A way that runs back south turns through the side it
## leans to, and never flips from one side to the other on a bend.
## A drawn route (any_way) may double back, so there each heading carries on
## from the one before instead of wrapping round.
func _headings(track: PackedVector2Array, any_way: bool = false) -> void:
	var n := track.size()
	var reach := maxi(1, roundi(HEADING_REACH / SPACING))
	var limit := deg_to_rad(turn_limit)
	var whole := heading_of(track[n - 1] - track[0])
	_turned = lerpf(1.0, south_turned, _smoother((_southness(whole) - 0.5) * 3.0))
	# So does one to the bottom row, whose play views stand past the south edge.
	if track[n - 1].y > EDGE:
		_turned = south_turned
	_yaw = PackedFloat32Array()
	_yaw.resize(n)
	for i in n:
		var d := _way_at(track, i, any_way)
		var here := whole
		if d.length() > 0.0001:
			var near := _yaw[i - 1] if any_way and i > 0 else whole
			here = near + wrapf(heading_of(d) - near, -PI, PI)
		_yaw[i] = clampf(here, -limit, limit) if limit < PI else here
	_yaw = _box_blur(_yaw, roundi(HEADING_REACH / SPACING / 3.0))


## Which way the drone is heading at point i of the track. A drawn route looks
## toward where it is heading; the drone's own way, which only weaves round
## things, along where it is.
func _way_at(track: PackedVector2Array, i: int, any_way: bool) -> Vector2:
	var n := track.size()
	var reach := maxi(1, roundi(HEADING_REACH / SPACING))
	var lo := 0
	var hi := n - 1
	# With a stretch in reverse, each looks along itself only, never past a
	# point where the route turns back.
	if not _backward.is_empty():
		for place in dot_places:
			var at := roundi(place * (n - 1))
			if at < i:
				lo = at
			else:
				hi = at
				break
	if not any_way:
		return track[mini(i + reach, hi)] - track[maxi(i - reach, lo)]
	var from := clampi(i, lo, maxi(hi - reach, lo))
	return track[mini(from + reach, hi)] - track[from]


## On the stretches flown in reverse, faces back the way the drone came. It
## swings round gently between a stretch flown forward and one in reverse; where
## the route doubles back there it already faces the right way and only backs
## up, with no turn at all.
func _face_back(track: PackedVector2Array) -> void:
	if _backward.is_empty():
		return
	var n := _yaw.size()
	var blur := roundi(HEADING_REACH / SPACING / 3.0)
	var back := PackedByteArray()
	var stretch := 0
	var forward := _yaw.duplicate()
	for i in n:
		while stretch < dot_places.size() and i > roundi(dot_places[stretch] * (n - 1)):
			stretch += 1
		back.append(_backward[stretch])
		var near := _yaw[i - 1] if i > 0 else 0.0
		var h := forward[i]
		if back[i] == 1:
			var d := -_way_at(track, i, true)
			h = heading_of(d) if d.length() > 0.0001 else near
		var here := near + wrapf(h - near, -PI, PI)
		# Where it has to swing into or out of reverse it goes round by the
		# north, where the lands are, not by the empty south.
		if (i == 0 or back[i] != back[i - 1]) and absf(here - near) > PI * 0.5:
			here = wrapf(h, -PI, PI)
		_yaw[i] = here
	var half := roundi(SWING_EASE * n)
	for k in range(1, n):
		if back[k] == back[k - 1]:
			continue
		var lo := maxi(k - half, 0)
		var hi := mini(k + half, n - 1)
		var from := _yaw[lo]
		var to := _yaw[hi]
		if absf(to - from) > PI * 0.5:
			for i in range(lo, hi):
				_yaw[i] = lerpf(from, to, _smoother(float(i - lo) / (hi - lo)))
	_yaw = _box_blur(_yaw, blur)
	var last := _yaw[n - 1]
	_home = last - wrapf(last, -PI, PI) if absf(last) > PI + 0.01 else 0.0


## Notes which stretches are flown in reverse, facing where the drone came from.
func _mark_reverse(legs: PackedVector3Array) -> void:
	if legs.size() != dot_places.size() + 1:
		return
	var back := PackedByteArray()
	for l in legs:
		back.append(1 if int(l.z) & XoriaFlightRoutes.REVERSE != 0 else 0)
	if back.has(1):
		_backward = back


## Between a stretch flown forward and one in reverse, swings round gently. Where
## the route doubles back there the drone already faces the right way and only
## backs up, with no turn at all.
func _swing_round(starts: PackedInt32Array) -> void:
	var n := _yaw.size()
	var half := roundi(SWING_EASE * n)
	for k in range(1, starts.size() - 1):
		if _backward[k] == _backward[k - 1]:
			continue
		var lo := maxi(starts[k] - half, 0)
		var hi := mini(starts[k] + half, n - 1)
		var from := _yaw[lo]
		var to := _yaw[hi]
		if hi > lo and absf(to - from) > PI * 0.5:
			for i in range(lo, hi):
				_yaw[i] = lerpf(from, to, _smoother(float(i - lo) / (hi - lo)))


## The heading (radians about up) that faces along d on the ground. Facing -z
## is 0; turning toward +x is a negative turn.
static func heading_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## The ground track through the waypoints: straight for two, a centripetal
## Catmull-Rom curve for more.
static func _track(ctrl: PackedVector2Array) -> PackedVector2Array:
	var n := ctrl.size()
	if n == 2:
		return ctrl
	var ext := PackedVector2Array([ctrl[0] * 2.0 - ctrl[1]])
	ext.append_array(ctrl)
	ext.append(ctrl[n - 1] * 2.0 - ctrl[n - 2])
	var out := PackedVector2Array()
	for i in range(1, ext.size() - 2):
		for k in PIECE_STEPS:
			out.append(_catmull(ext[i - 1], ext[i], ext[i + 1], ext[i + 2], float(k) / PIECE_STEPS))
	out.append(ctrl[n - 1])
	return out


static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t1 := pow(maxf(p0.distance_to(p1), 0.0001), 0.5)
	var t2 := t1 + pow(maxf(p1.distance_to(p2), 0.0001), 0.5)
	var t3 := t2 + pow(maxf(p2.distance_to(p3), 0.0001), 0.5)
	var tt := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - tt) / t1) + p1 * (tt / t1)
	var a2 := p1 * ((t2 - tt) / (t2 - t1)) + p2 * ((tt - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - tt) / (t3 - t2)) + p3 * ((tt - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - tt) / t2) + a2 * (tt / t2)
	var b2 := a2 * ((t3 - tt) / (t3 - t1)) + a3 * ((tt - t1) / (t3 - t1))
	return b1 * ((t2 - tt) / (t2 - t1)) + b2 * ((tt - t1) / (t2 - t1))


## Evenly spaced points along a polyline, about `step` apart (the last gap
## may be shorter).
static func _resample_2d(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := cum[cum.size() - 1]
	var count := maxi(3, ceili(total / step) + 1)
	var out := PackedVector2Array()
	var j := 0
	for k in count:
		var s := total * k / (count - 1)
		while j < pts.size() - 2 and cum[j + 1] < s:
			j += 1
		var span := maxf(cum[j + 1] - cum[j], 0.000001)
		out.append(pts[j].lerp(pts[j + 1], clampf((s - cum[j]) / span, 0.0, 1.0)))
	return out


## How high to fly at each step of the flight's time to follow the land: just
## over whatever stands within `radius` (`clearance` above it, and at least eye
## height over the ground), rising with it and sinking back after it at up to
## `climb` metres a second, rounded over ROUND_SECONDS.
func _follow_land(track: PackedVector2Array, terrain: XoriaTerrainHeights, low: float,
		eye: float, clearance: float, radius: float, climb: float,
		seconds: float) -> PackedFloat32Array:
	var n := STEPS + 1
	var step := seconds / STEPS
	var need := PackedFloat32Array()
	need.resize(n)
	for i in n:
		var g := _ground_at(track, float(i) / STEPS)
		need[i] = maxf(low, maxf(terrain.highest_near(g.x, g.y, radius + LOOK_SPARE) + clearance + CLEAR_SPARE,
			terrain.height_at(g.x, g.y) + eye))
	return _eased_over(need, climb, step)


## The heights asked for at each step, rising and sinking no faster than climb
## and well rounded, never under them.
static func _eased_over(need: PackedFloat32Array, climb: float, step: float) -> PackedFloat32Array:
	var n := need.size()
	for i in range(1, n):
		need[i] = maxf(need[i], need[i - 1] - climb * step)
	for i in range(n - 2, -1, -1):
		need[i] = maxf(need[i], need[i + 1] - climb * step)
	# Hold every height a little to either side first, so rounding never cuts
	# a top off.
	var half := _round_steps(step)
	var reach := half * ROUND_PASSES
	var held := need.duplicate()
	for i in n:
		# need changes by at most climb a second, so it is highest at the ends
		# of the stretch or at a top inside it.
		for k in range(maxi(0, i - reach), mini(n, i + reach + 1)):
			held[i] = maxf(held[i], need[k])
	for pass_i in ROUND_PASSES:
		held = _box_blur(held, half)
	return held


static func _round_steps(step: float) -> int:
	return maxi(1, roundi(ROUND_SECONDS / step / (2.0 * ROUND_PASSES)))


## How high each step may be so that the drone is down in time for what it goes
## under, and not up again before it is out (SKY where nothing is near).
func _low_in_time(climb: float, step: float) -> PackedFloat32Array:
	var n := _roofs.size()
	var cap := PackedFloat32Array()
	cap.resize(n)
	cap.fill(XoriaDroneRoom.SKY)
	var reach := _round_steps(step) * ROUND_PASSES * 2
	for k in n:
		if _roofs[k] < XoriaDroneRoom.SKY:
			for i in range(maxi(k - reach, 0), mini(k + reach, n - 1) + 1):
				cap[i] = minf(cap[i], _roofs[k] - _headroom)
	for i in range(1, n):
		cap[i] = minf(cap[i], cap[i - 1] + climb * step)
	for i in range(n - 2, -1, -1):
		cap[i] = minf(cap[i], cap[i + 1] + climb * step)
	return cap


## Under a bridge or a branch the drone keeps at least this far from what is over
## it (at the very least the second), and looks this far to each side for what
## stands there (metres).
const HEADROOM := 0.3
const LEAST_HEADROOM := 0.26
const ASIDE := 0.3
## A drawn route goes through whatever the drone fits through, however close
## (the room keeps the drone's own size free already).
const TIGHT := 0.05
const TIGHT_ASIDE := 0.0
const TIGHT_HEADROOM := 0.05
const TIGHT_LEAST := 0.0
## More room than this over it is as good as open sky (metres), and the steps it
## takes to get used to less.
const MOST_SPARE := 4.0
const SPARE_EASE := 4
## The times the way is worked out again, each time going over what it turned out
## not to fit under.
const TRIES := 8


## Follows the land through the gaps between things: under a bridge or the
## branches of a tree where the whole way in and out fits, else over them.
func _go_through(track: PackedVector2Array, own: bool, eye: float, clearance: float,
		climb: float, seconds: float, tweaks: PackedVector3Array) -> void:
	var room := _terrain.room
	if not own:
		_headroom = TIGHT_HEADROOM
		_least_headroom = TIGHT_LEAST
		_aside = TIGHT_ASIDE
	var n := STEPS + 1
	var over := PackedByteArray()
	over.resize(n)
	_floors.resize(n)
	_roofs.resize(n)
	var grounds := PackedFloat32Array()
	grounds.resize(n)
	for i in n:
		_find_room(room, _ground_at(track, float(i) / STEPS), XoriaDroneRoom.ROOMY if own else TIGHT, false, i, grounds)
	# A height asked for that is more than there is room for means over it.
	for k in tweaks.size():
		var i := clampi(roundi(time_at(dot_places[k]) * STEPS), 0, STEPS)
		if tweaks[k].x > XoriaFlightRoutes.AUTO and grounds[i] + tweaks[k].x > _roofs[i] - _least_headroom:
			_over_it(i, over)
	for tried in TRIES + 1:
		var need := PackedFloat32Array()
		need.resize(n)
		for i in n:
			if over[i] == 1 or (tried == TRIES and _roofs[i] < XoriaDroneRoom.SKY):
				_find_room(room, _ground_at(track, float(i) / STEPS), 0.0, true, i, grounds)
				over[i] = 0
		var cap := _low_in_time(climb, seconds / STEPS)
		for i in n:
			var least := _floors[i] + clearance - XoriaDroneRoom.APART + CLEAR_SPARE
			need[i] = minf(maxf(_low, maxf(least, grounds[i] + eye)), maxf(cap[i], least if own else _floors[i]))
		_follow = _eased_over(need, climb, seconds / STEPS)
		var fits := true
		for i in n:
			var y := _height(float(i) / STEPS)
			if _roofs[i] < XoriaDroneRoom.SKY and over[i] == 0 and (y > _roofs[i] - _least_headroom or y < _floors[i]):
				_over_it(i, over)
				fits = false
		if fits:
			return


## The track of a flight that dips under the cove's water on its way, and the
## heights along it: the best way through the bay that it fits. Empty if none.
func _find_dive(line: PackedVector2Array, terrain: XoriaTerrainHeights, sea: XoriaSeaRoom,
		eye: float, clearance: float, climb: float, seconds: float) -> PackedVector2Array:
	for way in XoriaFlightDive.ways(sea, line[0], line[line.size() - 1]):
		var track := _between_things(line, terrain, way)
		var into := _nearest(track, way[0], 0)
		var out := _nearest(track, way[1], into)
		var a := float(into) / (track.size() - 1)
		var b := float(out) / (track.size() - 1)
		var at := XoriaFlightDive.times(a, b)
		_share = minf(at.x, 1.0 - at.y) - XoriaFlightDive.SPARE
		_paced = XoriaFlightDive.pace(a, b, at, STEPS)
		if not _paced.is_empty() and _go_under(track, into, out, sea, eye, clearance, climb, seconds) \
				and _is_calm(track, seconds):
			return track
	return PackedVector2Array()


## The ground it passes while it is under the water and just before and after.
func way_under() -> PackedVector2Array:
	var way := PackedVector2Array()
	for i in range(floori(under.x * STEPS) - 8, ceili(under.y * STEPS) + 9, 2):
		way.append(Vector2(points[i].x, points[i].z))
	return way


static func _nearest(track: PackedVector2Array, to: Vector2, from: int) -> int:
	var best := from
	for i in range(from, track.size()):
		if track[i].distance_squared_to(to) < track[best].distance_squared_to(to):
			best = i
	return best


## Whether the whole flight runs without a jolt.
func _is_calm(track: PackedVector2Array, seconds: float) -> bool:
	# A frame apart, as it is seen.
	var frames := roundi(seconds * 60.0)
	var last := Vector3.ZERO
	var pace := Vector3.ZERO
	for i in frames + 1:
		var t := float(i) / frames
		var g := _ground_at(track, t)
		var at := Vector3(g.x, _height(t), g.y)
		var now := (at - last) * 60.0
		if i > 1 and (now - pace).length() * 60.0 > XoriaFlightDive.MOST_PULL:
			return false
		pace = now
		last = at
	return true


## Follows the land over everything on it, and dips under the water from point
## `into` of the track to point `out`. Whether the whole dip fits: clear of the
## rafts and the sea floor, in and out through open water, and long enough.
func _go_under(track: PackedVector2Array, into: int, out: int, sea: XoriaSeaRoom,
		eye: float, clearance: float, climb: float, seconds: float) -> bool:
	var n := STEPS + 1
	var need := PackedFloat32Array()
	var grounds := PackedFloat32Array()
	need.resize(n)
	grounds.resize(n)
	_floors.resize(n)
	_roofs.resize(n)
	var lead := roundi(XoriaFlightDive.LEAD / SPACING)
	for i in n:
		var t := float(i) / STEPS
		var g := _ground_at(track, t)
		var k := roundi(along_at(t) * (track.size() - 1))
		var near := k >= into - lead and k <= out + lead
		if (k >= into and k <= out) or (near and sea.is_open(g.x, g.y)):
			var here := sea.at(g.x, g.y)
			if here.x > here.y:
				return false
			need[i] = XoriaSeaRoom.DEPTH
			_floors[i] = here.x
			# The sea's room keeps the drone well clear already.
			_roofs[i] = here.y if here.y >= XoriaDroneRoom.SKY else here.y + _least_headroom
		else:
			_find_room(_terrain.room, g, 0.0, true, i, grounds)
			# Just before and after it skims what it passes, to be down in time.
			need[i] = _floors[i] + CLEAR_SPARE if near \
				else maxf(_low, maxf(_floors[i] + clearance - XoriaDroneRoom.APART + CLEAR_SPARE, grounds[i] + eye))
	_follow = _eased_over(need, climb, seconds / STEPS)
	under = Vector2.ZERO
	var deep := 0
	for i in n:
		var t := float(i) / STEPS
		var y := _height(t)
		if y < XoriaSeaRoom.SURFACE:
			under = Vector2(t if under == Vector2.ZERO else under.x, t)
		if y < XoriaFlightDive.WELL_UNDER:
			deep += 1
		if y < _floors[i] or y > _roofs[i] - _least_headroom + 0.001:
			return false
	return deep * seconds / STEPS >= XoriaFlightDive.LEAST_UNDER


## Under water the drone looks along its way, a little down as it goes in and up
## as it comes out.
func _look_under_water() -> void:
	var looks := _gaze.duplicate()
	for i in _gaze.size():
		var a := points[maxi(i - 2, 0)]
		var b := points[mini(i + 2, STEPS)]
		var flat := Vector2(b.x - a.x, b.z - a.z).length()
		var slope := atan2(b.y - a.y, maxf(flat, 0.001))
		looks[i] = lerpf(_gaze[i], deg_to_rad(XoriaFlightDive.LOOK) + slope * XoriaFlightDive.LOOKS_ALONG,
			1.0 - smoothstep(XoriaSeaRoom.SURFACE, _low, points[i].y))
	_gaze = looks
	for pass_i in ROUND_PASSES:
		_gaze = _box_blur(_gaze, roundi(SKY_ROUND / 3.0))


## How far up the drone can go before it meets what is over it, eased in before
## and out after, so rising less there is as soft as rising.
func _find_spares() -> void:
	if _roofs.is_empty() or Array(_roofs).min() >= XoriaDroneRoom.SKY:
		return
	var n := _roofs.size()
	var spare := PackedFloat32Array()
	spare.resize(n)
	for i in n:
		spare[i] = clampf(_roofs[i] - _least_headroom - _height(float(i) / STEPS), 0.0, MOST_SPARE)
	var least := PackedFloat32Array()
	least.resize(n)
	for i in n:
		least[i] = MOST_SPARE
		for k in range(maxi(i - SPARE_EASE * 2, 0), mini(i + SPARE_EASE * 2, n - 1) + 1):
			least[i] = minf(least[i], spare[k])
	_spares = _box_blur(_box_blur(least, SPARE_EASE), SPARE_EASE)


## How much of a lift at t there is room for under what is over the drone there.
func room_for(lift: float, t: float) -> float:
	if _spares.is_empty() or lift <= 0.0:
		return lift
	var at := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(int(at), STEPS - 1)
	var spare := lerpf(_spares[i], _spares[i + 1], at - i)
	return lift * spare / pow(pow(lift, 4.0) + pow(spare, 4.0), 0.25) if spare > 0.0 else 0.0


## Marks the whole stretch under the thing over step i to be flown over.
func _over_it(i: int, over: PackedByteArray) -> void:
	var a := i
	while a >= 0 and _roofs[a] < XoriaDroneRoom.SKY:
		over[a] = 1
		a -= 1
	var b := i + 1
	while b < over.size() and _roofs[b] < XoriaDroneRoom.SKY:
		over[b] = 1
		b += 1


## The room at a spot and just round it, for step i: under what is over it if
## that leaves `high`, or over everything.
func _find_room(room: XoriaDroneRoom, g: Vector2, high: float, over: bool, i: int, grounds: PackedFloat32Array) -> void:
	var here := Vector2(room.tops[XoriaDroneRoom.cell_of(g.x, g.y)], XoriaDroneRoom.SKY) if over \
		else room.lowest(g.x, g.y, high)
	grounds[i] = here.x - XoriaDroneRoom.APART
	var low := here.x
	var roof := here.y
	var looks := 1 if _aside > 0.0 else 0
	# The steps lie close together: near ones and far ones in turn miss nothing.
	var apart := _aside if i % 2 == 0 else _aside * 0.5
	for iz in range(-looks, looks + 1):
		for ix in range(-looks, looks + 1):
			var x := ix * apart
			var z := iz * apart
			var top: float = room.tops[XoriaDroneRoom.cell_of(g.x + x, g.y + z)]
			if here.y >= XoriaDroneRoom.SKY and over:
				low = maxf(low, top)
				continue
			var near := room.on_from(here, g.x + x, g.y + z, here.x + LOW_LOOK)
			if near == XoriaDroneRoom.SHUT:
				low = maxf(low, top)
			else:
				low = maxf(low, near.x)
				roof = minf(roof, near.y)
	if low > roof - _headroom:
		# No room between what is beside it and what is over it.
		_find_room(room, g, 0.0, true, i, grounds)
		return
	_floors[i] = low
	_roofs[i] = roof


## About how high over the ground the drone looks for the gap to go on in.
const LOW_LOOK := 0.6


static func _box_blur(v: PackedFloat32Array, half: int) -> PackedFloat32Array:
	var n := v.size()
	var prefix := PackedFloat64Array([0.0])
	for i in n:
		prefix.append(prefix[i] + v[i])
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var lo := maxi(0, i - half)
		var hi := mini(n, i + half + 1)
		out[i] = (prefix[hi] - prefix[lo]) / (hi - lo)
	return out


## 0 below 0, 1 above 1, and a smootherstep between (no jolt at either end).
static func _smoother(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
