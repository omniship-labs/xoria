class_name XoriaCameraMath
extends RefCounted
## Plain maths for the camera rig, tested headless.

## How far a camera looking straight down must be from the ground so a square
## of the given side fits on screen, with a margin, at this vertical field of
## view (degrees) and aspect (width / height).
static func distance_to_fit(side: float, vfov_deg: float, aspect: float, margin: float = 1.12) -> float:
	var half := side * 0.5 * margin
	var tv := tan(deg_to_rad(vfov_deg) * 0.5)
	var th := tv * maxf(aspect, 0.0001)
	return maxf(half / tv, half / th)


## The camera position for a pose: looking at target from distance, pitched
## down by pitch_deg (-90 is straight down), with north at the top of the
## screen, or turned yaw_deg from north (positive turns left, toward the west).
static func pose_position(target: Vector3, distance: float, pitch_deg: float,
		yaw_deg: float = 0.0) -> Vector3:
	return target - pose_basis(pitch_deg, yaw_deg) * Vector3.FORWARD * distance


static func pose_basis(pitch_deg: float, yaw_deg: float = 0.0) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0))


## The half-size of the ground a straight-down camera sees, as (x, z).
static func visible_half_extent(distance: float, vfov_deg: float, aspect: float) -> Vector2:
	var tv := tan(deg_to_rad(vfov_deg) * 0.5)
	return Vector2(distance * tv * aspect, distance * tv)


## Like distance_to_fit, but keeps bands along the bottom and top of the
## screen free for the controls: share and top_share are those bands' parts of
## the screen height. pitch_deg is how far down the camera looks (-90 is
## straight down). Returns (distance, shift): how far away the camera goes, and
## how far south of the square's centre it looks, so the square sits centred
## in the space between the bands.
static func fit_above_band(side: float, vfov_deg: float, aspect: float, margin: float, share: float,
		top_share: float = 0.0, pitch_deg: float = -90.0) -> Vector2:
	var half := side * 0.5 * margin
	var tv := tan(deg_to_rad(vfov_deg) * 0.5)
	var th := tv * maxf(aspect, 0.0001)
	var down := deg_to_rad(-pitch_deg)
	var s := sin(down)
	var c := cos(down)
	var top := clampf(1.0 - 2.0 * top_share, 0.2, 1.0) * tv
	var bottom := clampf(1.0 - 2.0 * share, 0.0, 1.0) * tv
	# Ground north and south of the target that reaches those screen heights,
	# per metre of camera distance.
	var north := top / maxf(s - top * c, 0.05)
	var south := bottom / (s + bottom * c)
	var centred := (north - south) * 0.5
	# The south edge is the nearest and so the widest on screen.
	var d := maxf(side * margin / (north + south),
		half * (1.0 / th + c) / (1.0 + centred * c))
	return Vector2(d, d * centred)


## Where a point lands on screen from a camera at `eye` pitched down by
## pitch_deg (north up): x and y from -1 to 1 across the screen's width and
## height, up positive. Points behind the camera come out far off screen.
static func screen_point(p: Vector3, eye: Vector3, pitch_deg: float, vfov_deg: float, aspect: float) -> Vector2:
	var local := pose_basis(pitch_deg).inverse() * (p - eye)
	var depth := -local.z
	if depth <= 0.01:
		return Vector2(INF, INF)
	var tv := tan(deg_to_rad(vfov_deg) * 0.5)
	return Vector2(local.x / (depth * tv * maxf(aspect, 0.0001)), local.y / (depth * tv))


## Like fit_above_band, but for any points in 3D, such as the tops of fields
## that stand at different heights: the pose (target, distance) at this pitch
## that keeps every point on screen with the margin, centred in the space
## between the bottom and top bands. The target sits at the points' mean height.
static func fit_points(points: PackedVector3Array, vfov_deg: float, aspect: float, margin: float,
		share: float, top_share: float, pitch_deg: float) -> Dictionary:
	var centre := Vector3.ZERO
	for p in points:
		centre += p
	centre /= maxf(points.size(), 1)
	var top := clampf(1.0 - 2.0 * top_share, 0.2, 1.0)
	var bottom := -clampf(1.0 - 2.0 * share, 0.0, 1.0)
	var band := (top - bottom) * 0.5
	var target := centre
	var distance := 10.0
	var tv := tan(deg_to_rad(vfov_deg) * 0.5)
	var th := tv * maxf(aspect, 0.0001)
	var to_cam := pose_basis(pitch_deg).inverse()
	for round_i in 6:
		# The points as the camera sees them from the target itself. Backing
		# off by a distance only adds it to every point's depth.
		var seen := Transform3D(to_cam, -(to_cam * target)) * points
		# The nearest distance at which the points fit the screen's width...
		var lo := 1.0
		for v in seen:
			lo = maxf(lo, v.z + maxf(absf(v.x) * margin / th, 0.01))
		var hi := lo
		if _half_height(seen, hi, tv) * margin > band:
			# ...and, when that is too near for the band's height, the nearest
			# at which they fit that too, found by halving.
			hi = 400.0
			while hi - lo > 0.00001:
				var mid := (lo + hi) * 0.5
				if mid <= lo or mid >= hi:
					break
				if _half_height(seen, mid, tv) * margin <= band:
					hi = mid
				else:
					lo = mid
		distance = hi
		# Then slide the target north or south so they sit in the band's middle.
		var off := _vertical_centre(points, target, distance, pitch_deg, vfov_deg, aspect) \
			- (top + bottom) * 0.5
		target.z -= off * distance * tv / sin(deg_to_rad(-pitch_deg))
	return {"target": target, "distance": distance, "pitch": pitch_deg}


## Half the points' height on screen from this far off. seen holds them as the
## camera would see them from its target.
static func _half_height(seen: PackedVector3Array, distance: float, tv: float) -> float:
	var lo := INF
	var hi := -INF
	for v in seen:
		var y := v.y / ((distance - v.z) * tv)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return (hi - lo) * 0.5


static func _vertical_centre(points: PackedVector3Array, target: Vector3, distance: float,
		pitch_deg: float, vfov_deg: float, aspect: float) -> float:
	var eye := pose_position(target, distance, pitch_deg)
	var lo := INF
	var hi := -INF
	for p in points:
		var s := screen_point(p, eye, pitch_deg, vfov_deg, aspect)
		lo = minf(lo, s.y)
		hi = maxf(hi, s.y)
	return (lo + hi) * 0.5
