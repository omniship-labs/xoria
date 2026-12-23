class_name XoriaFlightPath
extends RefCounted
## The drone's way from one land's play view to the next (issue #16, made calm
## on 16 Dec): it glides down from the view of the land just played to about
## eye height, flies low and level toward the next land, rises gently over
## whatever stands in its way, and glides up into the next play view.
##
## Built once when the flight starts, so each frame only looks up where the
## drone is. Calm by design:
## - the ground track runs straight from one view's spot to the next (or
##   smoothly through flight_route's waypoints), so the drone never doubles
##   back on itself;
## - the height glides down and up on long, soft S-curves; over hills it rises
##   on a gentle, well-rounded slope, never stepping;
## - the drone moves along the way at one steady speed, easing in and out
##   (XoriaCameraRig.ease_travel), so it never rushes or stalls;
## - the view never tilts with the ground: it keeps facing the way the play
##   views face and only leans a little toward the way ahead (at most
##   YAW_LIMIT to the side, less the more the way runs straight ahead or
##   back), looking a little down, and eases back into the next play view
##   as it arrives. It never rolls or swings round.
##
## Everything is in board space (metres, the board's own axes).

const M = preload("res://game/camera/camera_math.gd")

## Spacing of the sampled way, in metres.
const SPACING := 0.1
## Points per piece of a curved ground track, before resampling.
const PIECE_STEPS := 48
## How sharply the glide down and up may bend (1/m): a bigger drop takes a
## longer stretch of track, up to DIP_MAX_SHARE of it. On a short hop the two
## overlap and the drone doesn't get all the way down.
const DIP_BEND := 0.2
const DIP_MAX_SHARE := 0.6
## A short hop doesn't dive: the low part sits at most this many metres below
## the lower view per metre of track.
const DIP_PER_METRE := 0.25
## How the view looks on the low part: degrees below level, and the furthest
## it leans to either side of the play views' heading. Decision (17 Dec): a
## steady gaze; turning up to 110 degrees toward the way ahead and back again
## made the arrival swing round.
const CRUISE_PITCH := -8.0
const YAW_LIMIT := 30.0
## Decision (17 Dec): between turns the view shows the lands only, never the
## plain ring round them or the sky. On the way the view looks down at least
## so far that the top of the picture meets the ground inside the board, less
## LANDS_MARGIN metres.
const LANDS_MARGIN := 1.0
## The share of the time spent turning toward the way ahead, and as much
## turning back into the next play view.
const TURN_SHARE := 0.42
## Swerves tried round tall things in the way: up to BOW_STEPS * BOW_STEP
## metres to either side, each metre of swerve weighed like BOW_COST metres
## of climbing.
const BOW_STEPS := 5
const BOW_STEP := 2.0
const BOW_COST := 0.35
## How softly the drone's own height and the floor over the land are joined,
## in metres.
const SOFT := 2.5
## Things lower than this (metres) count for less: they ease in from flat
## ground, which needs no lift.
const RAMP := 2.0
## Within this many metres of either play view, what is in the way counts
## less, down to nothing at the view itself.
const END_EASE := 5.0
## How far round the rise over an obstacle is rounded, in metres.
const SMOOTH_RADIUS := 4.0
## How far either side the heading looks along a curved track, in metres.
const HEADING_REACH := 6.0

var points := PackedVector3Array()
## Distance along the way to each point, in metres.
var along := PackedFloat32Array()
var length := 0.0
var _pitch_from := 0.0
var _pitch_to := 0.0
## The heading (radians about up, 0 = the play views' own) at each point.
var _yaw := PackedFloat32Array()
var _end_dir := Vector3.FORWARD
## The camera's vertical field of view (degrees), and half the board's side
## (metres), for keeping the view on the lands.
var vfov := 50.0
var board_half := 18.0
## The furthest the view leans toward the way ahead (degrees), and how far in
## from the board's edge the top of the picture stays (metres). Default to
## YAW_LIMIT and LANDS_MARGIN; the rig sets them from its Inspector settings.
var lean := YAW_LIMIT
var lands_margin := LANDS_MARGIN


## Builds the path between two rig poses (target, distance, pitch). route is a
## list of ground waypoints between the two views, in flying order (only x and
## z count; empty for a straight track). eye is the height of the low part
## over the ground. terrain may be null (flat).
static func build(from: Dictionary, to: Dictionary, route: PackedVector3Array,
		terrain: XoriaTerrainHeights = null, eye: float = 2.4, clearance: float = 1.2,
		radius: float = 1.0, climb: float = 0.3, vfov: float = 50.0,
		board_half: float = 18.0, lean: float = YAW_LIMIT,
		lands_margin: float = LANDS_MARGIN) -> XoriaFlightPath:
	var path := XoriaFlightPath.new()
	path.vfov = vfov
	path.board_half = board_half
	path.lean = lean
	path.lands_margin = lands_margin
	var a := M.pose_position(from["target"], from["distance"], from["pitch"])
	var b := M.pose_position(to["target"], to["distance"], to["pitch"])
	path._pitch_from = deg_to_rad(from["pitch"])
	path._pitch_to = deg_to_rad(to["pitch"])
	var ctrl := PackedVector2Array([Vector2(a.x, a.z)])
	for p in route:
		ctrl.append(Vector2(p.x, p.z))
	ctrl.append(Vector2(b.x, b.z))
	var line := _resample_2d(_track(ctrl), SPACING)
	var heights := PackedFloat32Array()
	var track := line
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
			var base := _base_heights(tried, a.y, b.y, eye)
			var cost := _worst_lift(tried, base, terrain, eye, clearance, radius) \
				+ absf(bow) * BOW_COST
			if cost < best - 0.001:
				best = cost
				track = tried
				heights = base
		heights = _clear_terrain(track, heights, terrain, eye, clearance, radius, climb)
	else:
		heights = _base_heights(track, a.y, b.y, eye)
	var n := track.size()
	path.points = PackedVector3Array()
	for i in n:
		path.points.append(Vector3(track[i].x, heights[i], track[i].y))
	path._measure()
	path._headings(track)
	path._end_dir = (path.points[n - 1] - path.points[n - 2]).normalized()
	return path


## The heights without the land: down from the first view, low and level,
## up into the next.
static func _base_heights(track: PackedVector2Array, h0: float, h1: float,
		eye: float) -> PackedFloat32Array:
	var n := track.size()
	var total := float(n - 1) * SPACING
	var low := maxf(eye, minf(h0, h1) - total * DIP_PER_METRE)
	var heights := PackedFloat32Array()
	heights.resize(n)
	# A smootherstep over D metres bends at most 5.77 * drop / D^2.
	var down := clampf(sqrt(5.77 * (h0 - low) / DIP_BEND), SPACING, total * DIP_MAX_SHARE)
	var up := clampf(sqrt(5.77 * (h1 - low) / DIP_BEND), SPACING, total * DIP_MAX_SHARE)
	for i in n:
		var d := float(i) * SPACING
		var fall := _smoother(d / down)
		var rise := _smoother((d - (total - up)) / up)
		heights[i] = low + (h0 - low) * (1.0 - fall) + (h1 - low) * rise
	return heights


## The most the heights would have to rise anywhere to clear the land.
static func _worst_lift(track: PackedVector2Array, heights: PackedFloat32Array,
		terrain: XoriaTerrainHeights, eye: float, clearance: float, radius: float) -> float:
	var worst := 0.0
	var n := track.size()
	# Every few points is enough: the look-round radius covers the gaps.
	for i in range(0, n, maxi(1, floori(radius / SPACING * 0.5))):
		var d := float(i) * SPACING
		var near_end := _smoother(d / END_EASE) * _smoother((float(n - 1) * SPACING - d) / END_EASE)
		var need := maxf(terrain.highest_near(track[i].x, track[i].y, radius) + clearance,
			terrain.height_at(track[i].x, track[i].y) + eye)
		worst = maxf(worst, (need - heights[i]) * near_end)
	return worst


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


## Where along the way (metres) the drone is at time t (0 to 1).
func distance_at(t: float) -> float:
	return length * XoriaCameraRig.ease_travel(t)


## The camera's transform in board space at time t (0 to 1).
func frame(t: float) -> Transform3D:
	var s := distance_at(t)
	var turn := _smoother(t / TURN_SHARE) * _smoother((1.0 - t) / TURN_SHARE)
	var view_pitch := lerpf(_pitch_from, _pitch_to, smoothstep(0.0, 1.0, t))
	var yaw := _sample(_yaw, s) * turn
	var pos := position_at(s)
	var cruise := _soft_min(deg_to_rad(CRUISE_PITCH), lands_pitch(pos, yaw), 0.08)
	var pitch := lerpf(view_pitch, cruise, turn)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis, pos)


## The highest pitch (radians, negative is down) at which a camera at pos,
## heading yaw, sees only the lands: the top edge of its picture meets the
## ground inside the board, LANDS_MARGIN in from its edge.
func lands_pitch(pos: Vector3, yaw: float) -> float:
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var half := board_half - lands_margin
	# How far ahead the board's far edge is (where the look leaves the board).
	var reach := INF
	for axis in 2:
		var p := pos.x if axis == 0 else pos.z
		var d := dir.x if axis == 0 else dir.y
		if absf(d) > 0.0001:
			reach = minf(reach, maxf((-half - p) / d, (half - p) / d))
	reach = maxf(reach, 0.5)
	return -(atan2(maxf(pos.y, 0.1), reach) + deg_to_rad(vfov) * 0.5)


## A smooth minimum of a and b, rounded over about k.
static func _soft_min(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


## The point at distance s along the way; past the end, on along its last
## direction.
func position_at(s: float) -> Vector3:
	if s <= 0.0:
		return points[0]
	if s >= length:
		return points[points.size() - 1] + _end_dir * (s - length)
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


func _sample(values: PackedFloat32Array, s: float) -> float:
	if s <= 0.0:
		return values[0]
	if s >= length:
		return values[values.size() - 1]
	var i := _index(s)
	var span := maxf(along[i + 1] - along[i], 0.000001)
	return lerpf(values[i], values[i + 1], (s - along[i]) / span)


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
## `climb` metres per metre, rounded over SMOOTH_RADIUS, joined to the heights
## softly, so the drone starts to rise smoothly. Where nothing is
## in the way the heights stay as they were.
static func _clear_terrain(track: PackedVector2Array, heights: PackedFloat32Array,
		terrain: XoriaTerrainHeights, eye: float, clearance: float, radius: float,
		climb: float) -> PackedFloat32Array:
	var n := track.size()
	var last := float(n - 1) * SPACING
	var half := maxi(1, roundi(SMOOTH_RADIUS / SPACING / 2.0))
	# Rounding a sloped rise lowers its top by up to this; aim that much higher.
	var spare := climb * SMOOTH_RADIUS * 0.5
	var floor_h := PackedFloat32Array()
	floor_h.resize(n)
	var any := false
	for i in n:
		# Clear of whatever stands near, and on raised ground about eye height
		# over it. Both ease in from nothing over flat ground, where the
		# drone's own low height is already right.
		var ground := terrain.height_at(track[i].x, track[i].y)
		var near := terrain.highest_near(track[i].x, track[i].y, radius)
		var need := maxf(near + clearance + spare - RAMP + minf(near, RAMP),
			ground + eye - SOFT + minf(ground, SOFT))
		# Right beside a play view the drone is where that view's camera
		# already stands, so what is in the way there counts less.
		var d := float(i) * SPACING
		var w := _smoother(d / END_EASE) * _smoother((last - d) / END_EASE)
		floor_h[i] = lerpf(minf(need, heights[i] - SOFT), need, w)
		any = any or floor_h[i] > heights[i] - SOFT
	if not any:
		return heights
	for i in range(1, n):
		floor_h[i] = maxf(floor_h[i], floor_h[i - 1] - climb * SPACING)
	for i in range(n - 2, -1, -1):
		floor_h[i] = maxf(floor_h[i], floor_h[i + 1] - climb * SPACING)
	for pass_i in 3:
		floor_h = _box_blur(floor_h, half)
	# Once more after shaping, so slopes running up to a view fade out gently
	# instead of being cut off at the view.
	for i in n:
		var d := float(i) * SPACING
		var w := _smoother(d / END_EASE) * _smoother((last - d) / END_EASE)
		floor_h[i] = lerpf(minf(floor_h[i], heights[i] - SOFT), floor_h[i], w)
	var out := heights.duplicate()
	for i in n:
		# How far the floor is above the heights, eased in over SOFT either
		# side (0 below -SOFT, equal above SOFT, a parabola between).
		var x := floor_h[i] - heights[i]
		var lift := 0.0
		if x >= SOFT:
			lift = x
		elif x > -SOFT:
			lift = (x + SOFT) * (x + SOFT) / (4.0 * SOFT)
		# The ends stay exactly on the play views.
		var d := float(i) * SPACING
		out[i] = heights[i] + lift * _smoother(d / 2.0) * _smoother((last - d) / 2.0)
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
