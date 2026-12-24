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
## - the ground track runs straight from one view's spot to the next, swerves
##   round a tall rock, or runs smoothly through flight_route's waypoints, at
##   one steady speed over the ground that eases in and out
##   (XoriaCameraRig.ease_travel);
## - the swoop and the climb are eased over the flight's time, not over the
##   ground, so a tall drop on a short hop (a phone's high play views, cliff
##   falls next to the pirate cove) is as soft as any other;
## - on the low part it rises over houses, trees and hills and sinks back after
##   them on well-rounded slopes, never stepping;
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
const STEEPEST := -60.0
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
## Swerves tried round tall things in the way: up to BOW_STEPS * BOW_STEP
## metres to either side, each metre of swerve weighed like BOW_COST metres
## of climbing.
const BOW_STEPS := 5
const BOW_STEP := 2.0
const BOW_COST := 0.35
## Climbing counts double: a bird goes round, not over.
const LIFT_COST := 2.0
## A swerve is also worth it to keep something tall from filling the picture:
## for the share of the time a tall thing stands within these
## distances ahead (metres), weighed like BLOCK_COST metres of climbing.
const BLOCK_AHEAD: Array[float] = [2.5, 5.0, 7.5]
const BLOCK_COST := 60.0
## Tall is at least this high (metres; a rock spire, not a palm or a roof), with
## its top less than BLOCK_SLOPE metres per metre ahead under the drone.
const BLOCK_TALL := 9.0
const BLOCK_SLOPE := 0.6
## No swerve goes further than this from the middle of the board (metres,
## either axis): past it lies only the rim.
const BOW_LIMIT := 24.0
## Within this many metres of either play view, what is in the way counts
## less, down to nothing at the view itself; on a short track within this share
## of it.
const END_EASE := 5.0
const END_EASE_SHARE := 0.25
## How long the rise over an obstacle takes to round off, in seconds.
const ROUND_SECONDS := 0.5
const ROUND_PASSES := 3
## A little room on top of the clearance, against rounding errors (metres).
const CLEAR_SPARE := 0.05
## And a little further round, for what shows only between two steps (metres).
const LOOK_SPARE := 0.2
## How far either side the heading looks along a curved track, in metres.
const HEADING_REACH := 3.0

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
## The gaze on the low part (radians) at each step of the flight's time.
var _gaze := PackedFloat32Array()


## Builds the path between two rig poses (target, distance, pitch). route is a
## list of ground waypoints between the two views, in flying order (only x and
## z count; empty for a straight track). eye is the height of the low part
## over the ground. terrain may be null (flat). climb is how fast the drone rises
## over things in its way (metres a second) on a flight of `seconds`.
static func build(from: Dictionary, to: Dictionary, route: PackedVector3Array,
		terrain: XoriaTerrainHeights = null, eye: float = 2.4, clearance: float = 1.2,
		radius: float = 1.0, climb: float = 5.0, seconds: float = 3.0,
		turn_limit: float = TURN_LIMIT,
		look: float = LOOK_PITCH, low_share: float = LOW_SHARE,
		sky: float = SKY, steepest: float = STEEPEST, south_turned: float = SOUTH_TURNED,
		turn_sky: float = TURN_SKY, vfov: float = 50.0, aspect: float = 16.0 / 9.0) -> XoriaFlightPath:
	var path := XoriaFlightPath.new()
	path.turn_limit = turn_limit
	path.look = look
	path.sky = sky
	path.steepest = minf(steepest, look)
	path.south_turned = south_turned
	path.turn_sky = turn_sky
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
	var base := PackedFloat32Array()
	for i in STEPS + 1:
		base.append(path._height(float(i) / STEPS))
	if terrain:
		# Step round anything tall in the way rather than over it, when a
		# small swerve to one side does it.
		var best := INF
		for i in 2 * BOW_STEPS + 1:
			# The straight way first, then each wider swerve to either side.
			var k := (i + 1) / 2 * (-1 if i % 2 == 1 else 1)
			var bow := float(k) * BOW_STEP
			if absf(bow) * BOW_COST >= best - 0.001:
				break  # the swerve alone costs more than the best way so far
			var tried := _bowed(line, bow) if k != 0 else line
			var middle := tried[tried.size() / 2]
			if k != 0 and maxf(absf(middle.x), absf(middle.y)) > BOW_LIMIT:
				continue
			var cost := _way_cost(tried, base, terrain, eye, clearance, radius) \
				+ absf(bow) * BOW_COST
			if cost < best - 0.001:
				best = cost
				track = tried
		path._follow = _follow_land(track, terrain, path._low, eye, clearance, radius, climb, seconds)
	path._track_points = track
	for i in STEPS + 1:
		var g := _ground_at(track, float(i) / STEPS)
		path.points.append(Vector3(g.x, path._height(float(i) / STEPS), g.y))
	path._measure()
	path._headings(track)
	var tan_v := tan(deg_to_rad(vfov) * 0.5)
	path._keep_off_the_void(tan_v, aspect)
	path._look_over_land(tan_v, aspect)
	return path


## The height at time t (0 to 1): down from the first view onto the height the
## land asks for, along with it, and up into the next view.
func _height(t: float) -> float:
	var low := _low
	if not _follow.is_empty():
		var step := clampf(t, 0.0, 1.0) * STEPS
		var i := mini(floori(step), STEPS - 1)
		low = lerpf(_follow[i], _follow[i + 1], step - i)
	return low + (_h_from - low) * (1.0 - _smoother(t / DIP_SHARE)) \
		+ (_h_to - low) * _smoother((t - 1.0 + DIP_SHARE) / DIP_SHARE)


## Where on the ground track the drone is at time t (0 to 1).
static func _ground_at(track: PackedVector2Array, t: float) -> Vector2:
	var at := XoriaCameraRig.ease_travel(t) * (track.size() - 1)
	var i := clampi(floori(at), 0, track.size() - 2)
	return track[i].lerp(track[i + 1], at - i)


## How much what is in the way counts at time t: nothing right at a play view,
## where the drone is where that view's camera already stands, all of it
## END_EASE metres away (nearer on a short track).
static func _end_weight(track: PackedVector2Array, t: float) -> float:
	var total := float(track.size() - 1) * SPACING
	var d := XoriaCameraRig.ease_travel(t) * total
	var reach := minf(END_EASE, total * END_EASE_SHARE)
	return _smoother(d / reach) * _smoother((total - d) / reach)


## What a way costs: the most the heights would have to rise anywhere to clear
## the land, and how long something tall blocks the view.
static func _way_cost(track: PackedVector2Array, heights: PackedFloat32Array,
		terrain: XoriaTerrainHeights, eye: float, clearance: float, radius: float) -> float:
	var worst := 0.0
	var blocked := 0
	var looks := 0
	# The view looks along the way.
	var ahead := (track[track.size() - 1] - track[0]).normalized()
	var side := ahead.orthogonal()
	# Every few steps is enough: the look-round radius covers the gaps.
	for i in range(0, STEPS + 1, 8):
		var t := float(i) / STEPS
		var g := _ground_at(track, t)
		var need := maxf(terrain.highest_near(g.x, g.y, radius) + clearance,
			terrain.height_at(g.x, g.y) + eye)
		var lift := maxf((need - heights[i]) * _end_weight(track, t), 0.0)
		worst = maxf(worst, lift)
		looks += 1
		for d in BLOCK_AHEAD:
			var limit := maxf(heights[i] + lift - d * BLOCK_SLOPE, BLOCK_TALL)
			var at := g + ahead * d
			if terrain.height_at(at.x, at.y) > limit \
					or terrain.height_at(at.x + side.x, at.y + side.y) > limit \
					or terrain.height_at(at.x - side.x, at.y - side.y) > limit:
				blocked += 1
				break
	return worst * LIFT_COST + BLOCK_COST * blocked / looks


## The track swerved sideways by up to `bow` metres in the middle (to the left
## of the way for positive bow), on a half sine, keeping both ends in place.
static func _bowed(line: PackedVector2Array, bow: float) -> PackedVector2Array:
	var n := line.size()
	var dir := (line[n - 1] - line[0]).normalized()
	var side := Vector2(dir.y, -dir.x)
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var u := float(i) / (n - 1)
		out[i] = line[i] + side * bow * sin(PI * u)
	return _resample_2d(out, SPACING)


## How far down into the level part the flight is at time t: 0 at either play
## view, 1 on the level part. The gaze goes with it.
static func dip_at(t: float) -> float:
	return _smoother(t / DIP_SHARE) * _smoother((1.0 - t) / DIP_SHARE)


## The camera's transform in board space at time t (0 to 1).
func frame(t: float) -> Transform3D:
	var ground := _ground_at(_track_points, t)
	var pos := Vector3(ground.x, _height(t), ground.y)
	var dip := dip_at(t)
	var step := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(floori(step), STEPS - 1)
	var gaze := lerpf(_gaze[i], _gaze[i + 1], step - i)
	var pitch := lerpf(lerpf(_pitch_from, _pitch_to, _smoother(t)), gaze, dip)
	return Transform3D(Basis(Vector3.UP, _yaw_at(t)) * Basis(Vector3.RIGHT, pitch), pos)


## How far round the view is turned at time t (0 to 1), in radians.
func _yaw_at(t: float) -> float:
	var at := XoriaCameraRig.ease_travel(t) * (_yaw.size() - 1)
	var j := clampi(floori(at), 0, _yaw.size() - 2)
	var yaw := lerpf(_yaw[j], _yaw[j + 1], at - j)
	return yaw * _smoother(t / TURN_SHARE) * _smoother((_turned - t) / TURN_SHARE)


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
		if _empty_share(Vector3(g.x, _height(t), g.y), yaw, pitch, tan_v, aspect) \
				> lerpf(1.0, turn_sky, south):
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
			if _empty_share(eye, yaw, hi, tan_v, aspect) > sky:
				for pass_i in 6:
					var mid := (lo + hi) * 0.5
					if _empty_share(eye, yaw, mid, tan_v, aspect) > sky:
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


## The share of the picture above the board's edge, looking from eye.
static func _empty_share(eye: Vector3, yaw: float, pitch: float, tan_v: float,
		aspect: float) -> float:
	var sum := 0.0
	var c := cos(pitch)
	var s := sin(pitch)
	for k in SKY_COLUMNS:
		var off := atan(tan_v * aspect * (2.0 * (k + 0.5) / SKY_COLUMNS - 1.0))
		var far := _to_edge(eye, yaw - off)
		if far <= 0.0:
			sum += 1.0
			continue
		# The edge there in the camera's own axes: how far ahead, how high.
		var ahead := far * cos(off)
		var depth := ahead * c - eye.y * s
		var up := -eye.y * c - ahead * s
		sum += clampf(0.5 - 0.5 * up / (maxf(depth, 0.001) * tan_v), 0.0, 1.0)
	return sum / SKY_COLUMNS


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
## HEADING_REACH either side, so a bend turns the view softly), at most
## turn_limit from north. A way that runs back south turns through the side it
## leans to, and never flips from one side to the other on a bend.
func _headings(track: PackedVector2Array) -> void:
	var n := track.size()
	var reach := maxi(1, roundi(HEADING_REACH / SPACING))
	var limit := deg_to_rad(turn_limit)
	var whole := heading_of(track[n - 1] - track[0])
	_turned = lerpf(1.0, south_turned, _smoother((_southness(whole) - 0.5) * 3.0))
	_yaw = PackedFloat32Array()
	_yaw.resize(n)
	for i in n:
		var d := track[mini(i + reach, n - 1)] - track[maxi(i - reach, 0)]
		var here := whole
		if d.length() > 0.0001:
			here = whole + wrapf(heading_of(d) - whole, -PI, PI)
		_yaw[i] = clampf(here, -limit, limit) if limit < PI else here
	_yaw = _box_blur(_yaw, roundi(HEADING_REACH / SPACING / 3.0))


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
static func _follow_land(track: PackedVector2Array, terrain: XoriaTerrainHeights, low: float,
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
	for i in range(1, n):
		need[i] = maxf(need[i], need[i - 1] - climb * step)
	for i in range(n - 2, -1, -1):
		need[i] = maxf(need[i], need[i + 1] - climb * step)
	# Hold every height a little to either side first, so rounding never cuts
	# a top off.
	var half := maxi(1, roundi(ROUND_SECONDS / step / (2.0 * ROUND_PASSES)))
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
