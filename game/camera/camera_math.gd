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
## down by pitch_deg (-90 is straight down), with north at the top of the screen.
static func pose_position(target: Vector3, distance: float, pitch_deg: float) -> Vector3:
	var p := deg_to_rad(pitch_deg)
	var forward := Vector3(0.0, sin(p), -cos(p))
	return target - forward * distance


static func pose_basis(pitch_deg: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(pitch_deg), 0.0, 0.0))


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
