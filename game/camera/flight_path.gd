class_name XoriaFlightPath
extends RefCounted
## The drone's way from one land's play view to the next (issue #16, made calm
## on 16 Dec, a bird's glide since 23 Dec): it swoops down from the view of the
## land just played, lifting its gaze to the horizon, glides low and level with
## the ground toward the next land, goes round or gently over whatever stands
## in its way, and climbs into the next play view.
##
## Built once when the flight starts, so each frame only looks up where the
## drone is. Calm by design:
## - the ground track runs straight from one view's spot to the next (or
##   smoothly through flight_route's waypoints), so the drone never doubles
##   back on itself, at one steady speed over the ground that eases in and out
##   (XoriaCameraRig.ease_travel);
## - the sinking and the climbing are eased over the flight's time, not over
##   the ground, so a tall drop on a short hop (a phone's high play views,
##   cliff falls next to the pirate cove) is as soft as any other;
## - over hills it rises on a gentle, well-rounded slope, never stepping;
## - the gaze lifts and sinks together with the drone, so the lands fill the
##   picture whenever it is high. It keeps facing the way the play views face
##   and only leans a little toward the way ahead (at most YAW_LIMIT to the
##   side, less the more the way runs straight ahead or back). It never rolls
##   or swings round.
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
## The level part clears this share of the land under it outright; the drone
## rises over the rest.
const LEVEL_SHARE := 0.7
## How the view looks on the level part: degrees below level, so the horizon
## sits near the top of the picture, and the furthest it leans to either side
## of the play views' heading (decision, 17 Dec: a steady gaze; turning
## further toward the way ahead and back made the arrival swing round).
const LOOK_PITCH := -7.0
const YAW_LIMIT := 30.0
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
## How softly the drone's own height and the floor over the land are joined,
## in metres.
const SOFT := 1.5
## Things lower than this (metres) count for less: they ease in from flat
## ground, which needs no lift.
const RAMP := 2.0
## Within this many metres of either play view, what is in the way counts
## less, down to nothing at the view itself; on a short track within this share
## of it.
const END_EASE := 5.0
const END_EASE_SHARE := 0.25
## How long the rise over an obstacle takes to round off, in seconds.
const ROUND_SECONDS := 0.6
## The lift over things in the way eases in over this share of the time after a
## play view, and out before the next.
const LIFT_SHARE := 0.2
## How far either side the heading looks along a curved track, in metres.
const HEADING_REACH := 6.0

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
## How far the land lifts the drone at each step of the flight's time.
var _lift := PackedFloat32Array()
## At each point of the ground track: where it is, and the heading (radians
## about up, 0 = the play views' own).
var _track_points := PackedVector2Array()
var _yaw := PackedFloat32Array()
## The furthest the view leans toward the way ahead, and how it looks on the
## level part (degrees). The rig sets them from its Inspector settings.
var lean := YAW_LIMIT
var look := LOOK_PITCH


## Builds the path between two rig poses (target, distance, pitch). route is a
## list of ground waypoints between the two views, in flying order (only x and
## z count; empty for a straight track). eye is the height of the low part
## over the ground. terrain may be null (flat). climb is how fast the drone rises
## over things in its way (metres a second) on a flight of `seconds`.
static func build(from: Dictionary, to: Dictionary, route: PackedVector3Array,
		terrain: XoriaTerrainHeights = null, eye: float = 2.4, clearance: float = 1.2,
		radius: float = 1.0, climb: float = 4.0, seconds: float = 3.0,
		lean: float = YAW_LIMIT,
		look: float = LOOK_PITCH, low_share: float = LOW_SHARE) -> XoriaFlightPath:
	var path := XoriaFlightPath.new()
	path.lean = lean
	path.look = look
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
		base.append(path._base_height(float(i) / STEPS))
	var heights := base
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
			var cost := _way_cost(tried, base, terrain, eye, clearance, radius, lean) \
				+ absf(bow) * BOW_COST
			if cost < best - 0.001:
				best = cost
				track = tried
		# Fly level at the height most of the land under the low part asks for,
		# rather than dipping to the ground and bobbing back up over it.
		path._low = clampf(_level_height(track, terrain, eye, clearance, radius),
			path._low, maxf(path._low, minf(a.y, b.y)))
		for i in STEPS + 1:
			base[i] = path._base_height(float(i) / STEPS)
		heights = _clear_terrain(track, base, terrain, eye, clearance, radius, climb, seconds)
	path._track_points = track
	for i in STEPS + 1:
		var g := _ground_at(track, float(i) / STEPS)
		path.points.append(Vector3(g.x, heights[i], g.y))
		path._lift.append(heights[i] - base[i])
	path._measure()
	path._headings(track)
	return path


## The height without the land at time t (0 to 1): down from the first view,
## low and level, up into the next.
func _base_height(t: float) -> float:
	return _low + (_h_from - _low) * (1.0 - _smoother(t / DIP_SHARE)) \
		+ (_h_to - _low) * _smoother((t - 1.0 + DIP_SHARE) / DIP_SHARE)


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


## The height that clears LEVEL_SHARE of what lies under the low part.
static func _level_height(track: PackedVector2Array, terrain: XoriaTerrainHeights,
		eye: float, clearance: float, radius: float) -> float:
	var needs := PackedFloat32Array()
	for i in range(roundi(STEPS * 0.3), roundi(STEPS * 0.7) + 1, 3):
		var g := _ground_at(track, float(i) / STEPS)
		needs.append(maxf(terrain.highest_near(g.x, g.y, radius) + clearance,
			terrain.height_at(g.x, g.y) + eye))
	needs.sort()
	return needs[floori((needs.size() - 1) * LEVEL_SHARE)]


## What a way costs: the most the heights would have to rise anywhere to clear
## the land, and how long something tall blocks the view.
static func _way_cost(track: PackedVector2Array, heights: PackedFloat32Array,
		terrain: XoriaTerrainHeights, eye: float, clearance: float, radius: float,
		lean: float) -> float:
	var worst := 0.0
	var blocked := 0
	var looks := 0
	# Which way the view leans on this track, on the ground.
	var way := (track[track.size() - 1] - track[0]).normalized()
	var ahead := Vector2(0.0, -1.0).rotated(deg_to_rad(lean) * way.x)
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
	var step := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(floori(step), STEPS - 1)
	var lift := lerpf(_lift[i], _lift[i + 1], step - i)
	var pos := Vector3(ground.x, _base_height(t) + lift, ground.y)
	var dip := dip_at(t)
	var at := XoriaCameraRig.ease_travel(t) * (_yaw.size() - 1)
	var j := clampi(floori(at), 0, _yaw.size() - 2)
	var yaw := lerpf(_yaw[j], _yaw[j + 1], at - j) * dip
	var pitch := lerpf(lerpf(_pitch_from, _pitch_to, _smoother(t)), deg_to_rad(look), dip)
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos)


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


## The lean toward the way ahead at each point: along the track (looking
## HEADING_REACH either side, so a bend leans the view softly), YAW_LIMIT
## times the sideways share of the way. Flying straight across, the view leans
## the most; flying away or back toward the viewer, it keeps looking ahead
## over the lands, so it never has to turn round.
func _headings(track: PackedVector2Array) -> void:
	var n := track.size()
	var reach := maxi(1, roundi(HEADING_REACH / SPACING))
	var limit := deg_to_rad(lean)
	_yaw = PackedFloat32Array()
	_yaw.resize(n)
	for i in n:
		var d := track[mini(i + reach, n - 1)] - track[maxi(i - reach, 0)]
		if d.length() < 0.0001:
			continue
		# Facing -z is heading 0; turning toward +x is a negative turn.
		_yaw[i] = -limit * d.normalized().x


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


## Raises the heights to stay `clearance` above the land within `radius` (and
## at least eye height over the ground): a safe floor that climbs at most
## `climb` metres a second, rounded over ROUND_SECONDS, joined to the heights
## softly, so the drone starts to rise smoothly. Where nothing is
## in the way the heights stay as they were.
static func _clear_terrain(track: PackedVector2Array, heights: PackedFloat32Array,
		terrain: XoriaTerrainHeights, eye: float, clearance: float, radius: float,
		climb: float, seconds: float) -> PackedFloat32Array:
	var n := heights.size()
	var step := seconds / (n - 1)
	var half := maxi(1, roundi(ROUND_SECONDS / step / 2.0))
	# Rounding a sloped rise lowers its top by up to this; aim that much higher.
	var spare := climb * ROUND_SECONDS * 0.5
	var floor_h := PackedFloat32Array()
	floor_h.resize(n)
	var any := false
	for i in n:
		# Clear of whatever stands near, and on raised ground about eye height
		# over it. Both ease in from nothing over flat ground, where the
		# drone's own low height is already right.
		var g := _ground_at(track, float(i) / (n - 1))
		var ground := terrain.height_at(g.x, g.y)
		var near := terrain.highest_near(g.x, g.y, radius)
		var need := maxf(near + clearance + spare * minf(near / RAMP, 1.0) - RAMP + minf(near, RAMP),
			ground + eye - SOFT + minf(ground, SOFT))
		floor_h[i] = lerpf(minf(need, heights[i] - SOFT), need, _end_weight(track, float(i) / (n - 1)))
		any = any or floor_h[i] > heights[i] - SOFT
	if not any:
		return heights
	for i in range(1, n):
		floor_h[i] = maxf(floor_h[i], floor_h[i - 1] - climb * step)
	for i in range(n - 2, -1, -1):
		floor_h[i] = maxf(floor_h[i], floor_h[i + 1] - climb * step)
	for pass_i in 3:
		floor_h = _box_blur(floor_h, half)
	var lift := PackedFloat32Array()
	lift.resize(n)
	for i in n:
		# How far the floor is above the heights, eased in over SOFT either
		# side (0 below -SOFT, equal above SOFT, a parabola between).
		var x := floor_h[i] - heights[i]
		if x >= SOFT:
			lift[i] = x
		elif x > -SOFT:
			lift[i] = (x + SOFT) * (x + SOFT) / (4.0 * SOFT)
	# Where a long climb takes over from the floor the two can still meet
	# sharply; round that off too.
	for pass_i in 2:
		lift = _box_blur(lift, maxi(1, half / 3))
	var out := heights.duplicate()
	for i in n:
		# The ends stay exactly on the play views.
		var t := float(i) / (n - 1)
		out[i] += lift[i] * _smoother(t / LIFT_SHARE) * _smoother((1.0 - t) / LIFT_SHARE)
	return out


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
