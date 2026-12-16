class_name XoriaCameraRig
extends Node3D
## The camera rig (issue #14): a target, a distance and a pitch, and the views
## the game asks for. The game never moves the camera itself: GameSession says
## the turn changed, and the play view asks the rig for a view.
##
## Views: play (one land, seen from the south at a slight slant) and world (the
## whole board from high above, at the same slant). The player can pan and zoom within limits that keep the board
## on screen, and recentre.

signal arrived
signal flight_started

const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")
const R = preload("res://core/rules.gd")

enum View { PLAY, WORLD, FREE, TITLE }

@export var world: XoriaWorld
@export var vfov := 50.0
var _fov_tween: Tween
## How far down the play view looks: -90 is straight down. Decision (15 Dec):
## 60 degrees off straight down (-30), so the land fills the screen and reads
## as a place; it was 30 degrees off (-60) from 14 Dec.
@export var play_pitch := -30.0
## The whole-world view keeps the 30 degree slant, so all nine lands stay in
## view at once.
@export var world_pitch := -60.0
## In phone portrait (UX spec, Layout; canvas board PhoneTop) the player
## chips and the overview map take this much of the top, and the confirm bar,
## the menu and the round buttons this much of the bottom, in UI pixels.
@export var portrait_top_px := 212.0
@export var portrait_bottom_px := 196.0
## In landscape and on desktop the controls bar along the bottom edge is about
## this tall (UI pixels); the land and the world sit above it, never under it.
@export var landscape_controls_px := 104.0
## The player chips and the overview map along the top edge are about this
## tall (UI pixels) in landscape and on desktop.
@export var top_controls_px := 172.0
## Room kept free at the bottom (UI pixels) while a taller panel sits there in
## place of the controls, such as Game over, so the lands stay in view above it.
var extra_bottom_px := 0.0
## The same along the top, such as Game over's headline.
var extra_top_px := 0.0
## Room under a half-open fold (tabletop), UI pixels: the world sits above
## the fold, and the controls below it leave the top free.
var fold_bottom_px := 0.0

@onready var camera: Camera3D = $Camera3D
@onready var fade_rect: ColorRect = $Fade/Rect

## Drone flights between turns (issue #16, feature 3). Off cuts straight to the
## next view; reduced motion fades instead of flying.
@export var flights_enabled := true
@export var reduced_motion := false
## How long a flight between neighbouring lands takes, in seconds. Corner to
## corner takes about a third longer. The one setting to tune the flights by.
@export var flight_seconds := 3.0
## How high the drone flies over the ground on the level part, in metres:
## about the eye height of the people living there.
@export var eye_height := 2.4
## How far above the land the drone keeps when it has to rise over a hill, a
## pillar or a tree crown, and how far round it looks for them, in metres.
@export var terrain_clearance := 1.2
@export var terrain_radius := 1.0
## How steeply the drone climbs to get over them (metres up per metre on), so
## it starts rising well before it gets there and comes back down after.
@export var terrain_climb := 0.3
## A tap, click or key eases the flight into its stop over this long.
@export var skip_seconds := 0.3
@export var fade_seconds := 0.22

var view: View = View.WORLD
var land := -1
## The pose: what the camera looks at (board space), how far, how pitched.
var target := Vector3.ZERO
var distance := 60.0
var pitch := -60.0

## The pose the last view asked for, for recentre.
var _home_target := Vector3.ZERO
var _home_distance := 60.0

## The flight in progress: from and to poses, progress 0..1, its length.
var _flying := false
var _flight_t := 0.0
var _flight_len := 2.0
## Level flights (between lands) dip down and fly at eye height; direct flights
## (to or from the whole world) rise or drop straight.
var _level := false
## How far the level flight rises over the land on its way, sampled evenly
## over the flight's time (see terrain_lift).
var _lift := PackedFloat32Array()
## Easing out of a skipped flight: from this camera transform, over skip_seconds.
var _skipping := false
var _skip_t := 0.0
var _skip_from := Transform3D()
var _skip_len := 0.3
var _from := {}
var _to := {}
var _fade: Tween

## Free flight (issue #47): Explore mode's drone. Whoever drives it sets
## free_move every frame (x right, y up, z forward, each -1 to 1) and adds
## turns with add_free_look; the rig steps the drone and moves the camera.
var free := XoriaFreeFlight.new()
var free_move := Vector3.ZERO
var _free_look := Vector2.ZERO
## How far past the board's edge the drone may fly, over the outer ring, in
## metres (Technical design, Camera: Default, to confirm).
@export var free_edge_margin := 8.0
## Where Explore starts: low over the south edge, looking north over the
## whole board, inside the drone's limits.
const FREE_START := {"target": Vector3(0, 0, -2), "distance": 28.0, "pitch": -24.0}
## Set while the camera glides to FREE_START, to hand over on arrival.
var _free_pending := false


func _ready() -> void:
	arrived.connect(func() -> void:
		if _free_pending:
			_free_pending = false
			start_free())
	camera.fov = vfov
	camera.near = 0.3
	camera.far = 800.0
	get_viewport().size_changed.connect(_on_resize)
	view_world(true)


func aspect() -> float:
	var s := get_viewport().get_visible_rect().size
	return s.x / maxf(s.y, 1.0)


## The share of the screen height kept free at the bottom for the controls.
func bottom_share() -> float:
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var band := portrait_bottom_px if aspect() < 0.8 else landscape_controls_px
	if fold_bottom_px > 0.0:
		return clampf(fold_bottom_px / maxf(h, 1.0), 0.0, 0.6)
	return clampf(maxf(band, extra_bottom_px) / maxf(h, 1.0), 0.0, 0.5)


## The share of the screen height kept free at the top for the controls.
func top_share() -> float:
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var band := portrait_top_px if aspect() < 0.8 else top_controls_px
	if fold_bottom_px > 0.0:
		return 0.04
	return clampf(maxf(band, extra_top_px) / maxf(h, 1.0), 0.0, 0.4)


## The pose that looks down at the play slant on a square of the board, centred
## in the space above the controls.
func _fit_pose(center: Vector3, side: float, margin: float, pitch_deg: float = NAN) -> Dictionary:
	if is_nan(pitch_deg):
		pitch_deg = play_pitch
	var fit := M.fit_above_band(side, vfov, aspect(), margin, bottom_share(), top_share(), pitch_deg)
	return {"target": center + Vector3(0, 0, fit.y), "distance": fit.x, "pitch": pitch_deg}


## The play view of one land. When its fields stand at different heights
## (cliff falls' pillars), the view frames the field tops where they are, so
## the tall ones near the top of the screen don't slide under the controls.
func land_pose(l: int) -> Dictionary:
	var tops := field_tops(l)
	var highest := 0.0
	for p in tops:
		highest = maxf(highest, p.y)
	if highest < RAISED_FIELDS:
		return _fit_pose(G.land_center(l), G.LAND_SIZE, 1.06)
	var corners := PackedVector3Array()
	var half := G.FIELD_SIZE * 0.5
	for p in tops:
		for dx in [-half, half]:
			for dz in [-half, half]:
				corners.append(p + Vector3(dx, 0.0, dz))
	return M.fit_points(corners, vfov, aspect(), 1.06, bottom_share(), top_share(), play_pitch)


## Fields whose tops stand higher than this (metres) are framed where they are.
const RAISED_FIELDS := 0.5


## The middle of each field's top in board space: where the land's field
## marker is, at the height of the land there.
func field_tops(l: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if world == null or not world.is_inside_tree():
		for field in 9:
			out.append(G.field_center(R.move_of(l, field)))
		return out
	for c in world.field_centres(l):
		out.append(Vector3(c.x, maxf(c.y, world.terrain.height_at(c.x, c.z)), c.z))
	return out


## The pose that shows the whole world: the board from high above.
func world_pose() -> Dictionary:
	return _fit_pose(Vector3.ZERO, G.BOARD_SIZE, 1.04, world_pitch)


## The title view, framed like the key art: a long lens from far off and low,
## so the board sits flat under the title with the clouds and the
## mountains behind it. Fits the board's width on a narrow screen.
const TITLE_FOV := 30.0
const TITLE_PITCH := -22.0
const TITLE_DISTANCE := 90.0
const TITLE_TARGET := Vector3(0, 0, -12)


func title_pose() -> Dictionary:
	var widen := maxf(1.0, (16.0 / 9.0) / maxf(aspect(), 0.1))
	return {"target": TITLE_TARGET, "distance": TITLE_DISTANCE * widen, "pitch": TITLE_PITCH}


func view_title() -> void:
	_free_pending = false
	view = View.TITLE
	land = -1
	_set_fov(TITLE_FOV, true)
	_go(title_pose(), true)


## Moves the lens to `fov`, in a short glide unless `instant`.
func _set_fov(fov: float, instant: bool) -> void:
	if _fov_tween:
		_fov_tween.kill()
	if instant or not is_inside_tree() or is_equal_approx(camera.fov, fov):
		camera.fov = fov
		return
	_fov_tween = create_tween()
	_fov_tween.tween_property(camera, "fov", fov, 0.9).set_trans(Tween.TRANS_SINE)


func view_land(l: int, instant: bool = false) -> void:
	_free_pending = false
	_set_fov(vfov, instant)
	view = View.PLAY
	land = l
	_go(land_pose(l), instant)


func view_world(instant: bool = false) -> void:
	_free_pending = false
	_set_fov(vfov, instant)
	view = View.WORLD
	land = -1
	_go(world_pose(), instant)


func current_pose() -> Dictionary:
	return {"target": target, "distance": distance, "pitch": pitch}


func set_pose(pose: Dictionary) -> void:
	target = pose["target"]
	distance = pose["distance"]
	pitch = pose["pitch"]
	_apply()


func _go(pose: Dictionary, instant: bool) -> void:
	_home_target = pose["target"]
	_home_distance = pose["distance"]
	var was_drifting := drifting
	drifting = false
	if was_drifting and not instant and flights_enabled and not reduced_motion and is_inside_tree():
		_ease_back(pose)
		return
	if instant or not flights_enabled or not is_inside_tree():
		_end_flight_state()
		set_pose(pose)
		arrived.emit()
	elif reduced_motion:
		_fade_to(pose)
	else:
		_start_flight(pose)


# --- Flights -----------------------------------------------------------------

func is_flying() -> bool:
	return _flying


## The flight's length: flight_seconds between neighbouring lands, about a
## third longer corner to corner, a short rise or drop to or from the whole
## world, and none when the next land is the same land.
func flight_length(from: Dictionary, to: Dictionary) -> float:
	var travel: float = (from["target"] as Vector3).distance_to(to["target"])
	var climb: float = absf(from["distance"] - to["distance"])
	if travel < 0.5 and climb < 0.5:
		return 0.0
	if not _is_level(from, to):
		return clampf(flight_seconds * 0.45, 0.6, flight_seconds)
	return flight_seconds * clampf(0.82 + travel * 0.015, 1.0, 1.45)


## A level flight goes from one land's play view to another's; anything to or
## from the whole world rises or drops straight.
func _is_level(from: Dictionary, to: Dictionary) -> bool:
	var travel: float = (from["target"] as Vector3).distance_to(to["target"])
	var d0: float = from["distance"]
	var d1: float = to["distance"]
	return travel >= 0.5 and maxf(d0, d1) / maxf(minf(d0, d1), 0.01) < 1.3


func _start_flight(pose: Dictionary) -> void:
	_from = current_pose()
	_to = pose
	_flight_len = flight_length(_from, _to)
	if _flight_len <= 0.0:
		set_pose(pose)
		arrived.emit()
		return
	_level = _is_level(_from, _to)
	_lift = PackedFloat32Array()
	if _level and world:
		_lift = terrain_lift(_from, _to, eye_height, flight_route(_from, _to), world.terrain,
			terrain_clearance, terrain_radius, terrain_climb)
	_flying = true
	_skipping = false
	_flight_t = 0.0
	flight_started.emit()


## A tap or click during the flight eases it into its stop in about 0.3 s,
## ending on exactly the view a finished flight lands on.
func skip_flight() -> void:
	if not _flying:
		return
	if _fade and _fade.is_valid():
		_end_flight_state()
		set_pose(_to)
		arrived.emit()
	elif not _skipping:
		_skipping = true
		_skip_t = 0.0
		_skip_len = skip_seconds
		_skip_from = camera.global_transform


func advance_flight(delta: float) -> void:
	if not _flying:
		return
	if _skipping:
		_skip_t = minf(1.0, _skip_t + delta / maxf(_skip_len, 0.001))
		if _skip_t >= 1.0:
			_finish_flight()
			return
		var end := _final_transform()
		var k := smoothstep(0.0, 1.0, _skip_t)
		var origin := _skip_from.origin.lerp(end.origin, k)
		# Never cut through the land on the way up.
		if world:
			var board_xf := world.board.global_transform
			var p := board_xf.affine_inverse() * origin
			p.y = maxf(p.y, world.terrain.highest_near(p.x, p.z, terrain_radius) + terrain_clearance * 0.5)
			origin = board_xf * p
		camera.global_transform = Transform3D(
			Basis(_skip_from.basis.get_rotation_quaternion().slerp(
				end.basis.get_rotation_quaternion(), k)).scaled(_skip_from.basis.get_scale()),
			origin)
		return
	_flight_t = minf(1.0, _flight_t + delta / _flight_len)
	if _flight_t >= 1.0:
		_finish_flight()
		return
	_apply_flight(_flight_t)


func _finish_flight() -> void:
	_end_flight_state()
	set_pose(_to)
	arrived.emit()


## The camera transform of the pose the flight ends on.
func _final_transform() -> Transform3D:
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var pos := M.pose_position(_to["target"], _to["distance"], _to["pitch"])
	return Transform3D(board_xf.basis.orthonormalized() * M.pose_basis(_to["pitch"]), board_xf * pos)


func _process(delta: float) -> void:
	advance_flight(delta)
	# The drone keeps real time, so it still flies while photo mode has the
	# world paused (time scale 0).
	advance_free(_real_delta())
	_update_weather()


## How near the drone must be to the ground in the middle of its view, in
## free flight, for that land's weather to run, in metres.
const FREE_WEATHER_REACH := 20.0


## The land whose weather runs (see XoriaLandWeather): the land in play, from
## the moment the drone sets off for it; in free flight the land under the
## middle of the view when the drone is low; none in the whole-board view or
## the title.
func weather_land() -> int:
	match view:
		View.PLAY:
			return land
		View.FREE:
			var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
			var xf := board_xf.affine_inverse() * camera.global_transform
			return XoriaLandWeather.land_near(xf.origin, -xf.basis.z.normalized(), FREE_WEATHER_REACH)
	return -1


func _update_weather() -> void:
	if world != null and world.is_inside_tree():
		world.weather.set_active(weather_land())


var _last_usec := 0


## Seconds since the last frame, whatever the time scale (at most 0.1 s).
func _real_delta() -> float:
	var now := Time.get_ticks_usec()
	var d := 0.0 if _last_usec == 0 else float(now - _last_usec) / 1e6
	_last_usec = now
	return minf(d, 0.1)


# --- Free flight (Explore) ---------------------------------------------------

## Drift (issue #49): while the other side takes its turn, a drag drifts the
## camera round the land in play (or the whole board when the other side may
## play anywhere), held inside it, and the next view the game asks for eases
## back from wherever it drifted to along a short curve.
var drifting := false
## How long the ease back from a drift takes, in seconds.
@export var drift_return_seconds := 0.9


## Drifts by a screen drag in pixels: the world follows the finger.
func drift_pixels(relative: Vector2) -> void:
	if is_flying():
		return
	if not drifting:
		_start_drift()
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var above := maxf(free.position.y - free.floor_at(free.position.x, free.position.z), 2.0)
	var reach := maxf(above / maxf(sin(-free.pitch), 0.3), 4.0)
	var metres_per_px := 2.0 * reach * tan(deg_to_rad(vfov) * 0.5) / maxf(h, 1.0)
	free.move_to(free.position - free.right() * relative.x * metres_per_px
		+ free.forward() * relative.y * metres_per_px)
	_apply_free()


## Drifts closer (positive steps) or further away along the view.
func drift_zoom(steps: float) -> void:
	if is_flying():
		return
	if not drifting:
		_start_drift()
	free.move_to(free.position - free.basis().z * steps * 1.2)
	_apply_free()


func _start_drift() -> void:
	var l := land
	start_free()
	land = l
	var top := free.position.y
	if l >= 0:
		var c := G.land_center(l)
		free.centre = Vector2(c.x, c.z)
		free.edge = G.LAND_SIZE * 0.5
	else:
		free.edge = G.HALF_BOARD
	# Never higher than the view it started from.
	free.ceiling = top
	drifting = true


## Eases from wherever the camera drifted to into pose along a short curve,
## over drift_return_seconds, rising over anything in the way.
func _ease_back(pose: Dictionary) -> void:
	_end_flight_state()
	_to = pose
	_flying = true
	_skipping = true
	_skip_t = 0.0
	_skip_len = drift_return_seconds
	_skip_from = camera.global_transform
	flight_started.emit()

## Opens Explore: glides (or fades, with reduced motion) to the start of free
## flight, then hands the camera to the drone.
func enter_free() -> void:
	_set_fov(vfov, false)
	_free_pending = true
	_go(FREE_START, false)


## Hands the camera to the drone, starting from wherever the camera is now.
func start_free() -> void:
	_free_pending = false
	_end_flight_state()
	_set_fov(vfov, false)
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	free.terrain = world.terrain if world else null
	free.ceiling = free_ceiling()
	free.edge = G.HALF_BOARD + free_edge_margin
	free.centre = Vector2.ZERO
	drifting = false
	free.start_at(board_xf.affine_inverse() * camera.global_transform)
	free_move = Vector3.ZERO
	_free_look = Vector2.ZERO
	view = View.FREE
	land = -1
	_apply_free()


func is_free() -> bool:
	return view == View.FREE


## The ceiling: as high as the whole-world view, so all nine lands and the
## horizon fit in one view from the top.
func free_ceiling() -> float:
	var pose := world_pose()
	var top: float = M.pose_position(pose["target"], pose["distance"], pose["pitch"]).y
	return maxf(top, 40.0)


## Turns the drone (radians: x right, y up). Mouse moves and sticks add here.
func add_free_look(look: Vector2) -> void:
	_free_look += look


func advance_free(delta: float) -> void:
	if view != View.FREE:
		return
	free.turn(_free_look)
	_free_look = Vector2.ZERO
	free.step(delta, free_move)
	_apply_free()


func _apply_free() -> void:
	if not is_inside_tree():
		return
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var basis := free.basis()
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * basis,
		board_xf * free.position)
	# Keep the pose in step, so a flight from here starts where the drone is.
	target = free.position - basis.z * 10.0
	distance = 10.0
	pitch = rad_to_deg(free.pitch)


func _end_flight_state() -> void:
	_flying = false
	_skipping = false
	if _fade and _fade.is_valid():
		_fade.kill()
	if fade_rect:
		fade_rect.color.a = 0.0


## The drone's path (MJ, 12 Dec): it dips down from above the land just played,
## turning to face the next land, flies level at eye height so you see the land
## as the people living there do, then rises over the next land and turns back
## to the play view, north up. To or from the whole world it rises or
## drops straight. The path is one smooth curve that slows to a stop exactly
## on the play view, so nothing snaps on arrival.
func _apply_flight(t: float) -> void:
	var pos: Vector3
	var pitch_deg := play_pitch
	var yaw := 0.0
	if _level:
		var f := flight_frame(_from, _to, eye_height, t, flight_route(_from, _to), _lift)
		pos = f["position"]
		pitch_deg = f["pitch"]
		yaw = f["yaw"]
	else:
		var a: Vector3 = M.pose_position(_from["target"], _from["distance"], _from["pitch"])
		var b: Vector3 = M.pose_position(_to["target"], _to["distance"], _to["pitch"])
		pos = a.lerp(b, smoothstep(0.0, 1.0, t))
		pitch_deg = lerpf(_from["pitch"], _to["pitch"], smoothstep(0.0, 1.0, t))
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var basis := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), yaw, 0.0))
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * basis, board_xf * pos)
	var forward := -basis.z
	target = pos + forward * 10.0
	distance = 10.0


## The waypoints of the level part of a flight, at eye height, in board space.
## Today a straight line between the two lands; once the land models exist, a
## land can give its own route in and out (along lanes, rivers, over bridges),
## read from its .glb (see docs/import-format.md). Override or extend here.
func flight_route(from: Dictionary, to: Dictionary) -> PackedVector3Array:
	return straight_route(from["target"], to["target"], eye_height)


## A straight level route: from a little past the land just played to a little
## short of the next land's centre, at eye height.
static func straight_route(a: Vector3, b: Vector3, eye: float) -> PackedVector3Array:
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var dir := flat.normalized()
	var lead := minf(4.0, flat.length() * 0.2)
	return PackedVector3Array([
		Vector3(a.x, eye, a.z) + dir * lead,
		Vector3(b.x, eye, b.z) - dir * lead * 1.5])


## One moment of a level flight, in board space: the camera's position, its
## pitch in degrees (never above level) and its yaw in radians (0 is north up).
## Position runs along one smooth curve through the route, at a steady speed
## that eases in and out to a stop; the turn down to the play view happens on
## the last fifth. Plain maths, so the tests can check the whole path.
static func flight_frame(from: Dictionary, to: Dictionary, eye: float, t: float,
		route: PackedVector3Array = PackedVector3Array(),
		lift: PackedFloat32Array = PackedFloat32Array()) -> Dictionary:
	if route.is_empty():
		route = straight_route(from["target"], to["target"], eye)
	var pts := PackedVector3Array()
	pts.append(M.pose_position(from["target"], from["distance"], from["pitch"]))
	pts.append_array(route)
	pts.append(M.pose_position(to["target"], to["distance"], to["pitch"]))
	var times := _knot_times(pts)
	var pos := _along(pts, times, t)
	# Over the land the drone looks a little along its climb or descent, so it
	# looks down onto the land past a pillar rather than into its face.
	var cruise := -4.0
	if lift.size() > 1:
		var h0 := _along(pts, times, t - 0.01)
		var h1 := _along(pts, times, t + 0.01)
		var run := Vector2(h1.x - h0.x, h1.z - h0.z).length()
		var rise := sample_lift(lift, t + 0.01) - sample_lift(lift, t - 0.01)
		cruise = clampf(-4.0 + rad_to_deg(atan2(rise, maxf(run, 0.01))) * 0.6, -24.0, 0.0)
	# Rise softly over the low walls between lands, only when flying low.
	pos.y += wall_lift(pos) * (1.0 - smoothstep(eye + 1.0, eye + 4.0, pos.y))
	pos.y = maxf(pos.y, 0.5) + sample_lift(lift, t)
	var b: Vector3 = to["target"]
	var a: Vector3 = from["target"]
	var travel_yaw := atan2(-(b.x - a.x), -(b.z - a.z))
	var pitch := cruise
	var yaw := travel_yaw
	if t < 0.25:
		var k := smoothstep(0.0, 1.0, t / 0.25)
		pitch = lerpf(from["pitch"], cruise, k)
		yaw = lerp_angle(0.0, travel_yaw, smoothstep(0.0, 0.7, t / 0.25))
	elif t > 0.78:
		var k := smoothstep(0.0, 1.0, (t - 0.78) / 0.22)
		pitch = lerpf(cruise, to["pitch"], k)
		yaw = lerp_angle(travel_yaw, 0.0, smoothstep(0.25, 1.0, k))
	return {"position": pos, "pitch": minf(pitch, 0.0), "yaw": yaw}


## How many points along a flight terrain_lift looks at.
const LIFT_SAMPLES := 120


## How far the drone must rise above its level path at each moment of a flight
## (LIFT_SAMPLES + 1 values, evenly over its time) to stay `clearance` above
## the land under it (`terrain`, an XoriaTerrainHeights): over a pillar, a
## ridge or a tall tree. It climbs at most `climb` metres per metre flown, so
## it rises before the obstacle and glides back down to eye height after it,
## and it is 0 where the path is already high enough (the dip and the rise at
## the ends), so the flight still starts and ends on the play views.
static func terrain_lift(from: Dictionary, to: Dictionary, eye: float, route: PackedVector3Array,
		terrain: XoriaTerrainHeights, clearance: float = 1.2, radius: float = 1.0,
		climb: float = 0.3) -> PackedFloat32Array:
	var n := LIFT_SAMPLES + 1
	var lift := PackedFloat32Array()
	lift.resize(n)
	lift.fill(0.0)
	if terrain == null:
		return lift
	var base := PackedVector3Array()
	var along := PackedFloat32Array()
	var floor_y := PackedFloat32Array()
	base.resize(n)
	along.resize(n)
	floor_y.resize(n)
	var need := false
	for i in n:
		var p: Vector3 = flight_frame(from, to, eye, float(i) / LIFT_SAMPLES, route)["position"]
		base[i] = p
		along[i] = 0.0 if i == 0 else along[i - 1] + Vector2(p.x - base[i - 1].x, p.z - base[i - 1].z).length()
		floor_y[i] = terrain.highest_near(p.x, p.z, radius) + clearance
		need = need or floor_y[i] > p.y
	if not need:
		return lift
	# The lowest the drone may fly at each point: over every obstacle, with
	# slopes that start climbing early enough (a cone round each one).
	var safe := PackedFloat32Array()
	safe.resize(n)
	for i in n:
		var h := 0.0
		for j in n:
			h = maxf(h, floor_y[j] - climb * absf(along[i] - along[j]))
		safe[i] = h
	# Round off the cones' corners, never dipping below a floor.
	for pass_i in 4:
		var soft := safe.duplicate()
		for i in range(1, n - 1):
			soft[i] = maxf(floor_y[i], (safe[i - 1] + 2.0 * safe[i] + safe[i + 1]) * 0.25)
		safe = soft
	for i in n:
		lift[i] = maxf(0.0, safe[i] - base[i].y)
	lift[0] = 0.0
	lift[n - 1] = 0.0
	return lift


## The lift at time t, between the samples.
static func sample_lift(lift: PackedFloat32Array, t: float) -> float:
	if lift.size() < 2:
		return 0.0
	var x := clampf(t, 0.0, 1.0) * (lift.size() - 1)
	var i := mini(floori(x), lift.size() - 2)
	return lerpf(lift[i], lift[i + 1], x - i)


## When the drone reaches each point (0 to 1): the dip down takes the first
## quarter, the rise and turn down the last fifth, and the level part shares
## the time between by distance, so it flies at a steady speed.
static func _knot_times(pts: PackedVector3Array) -> PackedFloat32Array:
	var n := pts.size()
	var times := PackedFloat32Array()
	times.resize(n)
	times[0] = 0.0
	times[n - 1] = 1.0
	var level := 0.0
	for i in range(1, n - 2):
		level += pts[i].distance_to(pts[i + 1])
	var at := 0.0
	times[1] = 0.25
	for i in range(1, n - 2):
		at += pts[i].distance_to(pts[i + 1])
		times[i + 1] = lerpf(0.25, 0.8, at / maxf(level, 0.001))
	return times


## The point at time t on a smooth curve through pts, reached at the given
## times. Hermite pieces with velocities per unit of time, so the speed carries
## on smoothly from one piece to the next; it starts and ends at rest, so the
## drone eases off and glides to a stop. Level at the inner points, so it
## doesn't sink below eye height after the dip or bob up before the rise.
static func _along(pts: PackedVector3Array, times: PackedFloat32Array, t: float) -> Vector3:
	var n := pts.size()
	t = clampf(t, 0.0, 1.0)
	var i := 0
	while i < n - 2 and t > times[i + 1]:
		i += 1
	var dt := maxf(times[i + 1] - times[i], 0.0001)
	var tau := clampf((t - times[i]) / dt, 0.0, 1.0)
	var m0 := _velocity(pts, times, i) * dt
	var m1 := _velocity(pts, times, i + 1) * dt
	var h := tau * tau
	var c := h * tau
	return pts[i] * (2 * c - 3 * h + 1) + m0 * (c - 2 * h + tau) \
		+ pts[i + 1] * (-2 * c + 3 * h) + m1 * (c - h)


static func _velocity(pts: PackedVector3Array, times: PackedFloat32Array, i: int) -> Vector3:
	var n := pts.size()
	if i == 0 or i == n - 1:
		return Vector3.ZERO
	var v := ((pts[i] - pts[i - 1]) / maxf(times[i] - times[i - 1], 0.0001)
		+ (pts[i + 1] - pts[i]) / maxf(times[i + 1] - times[i], 0.0001)) * 0.5
	v.y = 0.0
	return v


## A soft rise over the low walls along the land borders (x or z at -6 or 6).
static func wall_lift(p: Vector3) -> float:
	var lift := 0.0
	for edge in [-6.0, 6.0]:
		for d in [absf(p.x - edge), absf(p.z - edge)]:
			lift = maxf(lift, 0.6 * (1.0 - smoothstep(0.0, 2.5, d)))
	return lift


func _fade_to(pose: Dictionary) -> void:
	_end_flight_state()
	_flying = true
	_to = pose
	flight_started.emit()
	_fade = create_tween()
	_fade.tween_property(fade_rect, "color:a", 1.0, fade_seconds)
	_fade.tween_callback(func() -> void: set_pose(_to))
	_fade.tween_property(fade_rect, "color:a", 0.0, fade_seconds)
	_fade.tween_callback(func() -> void:
		_flying = false
		arrived.emit())


func _apply() -> void:
	if not is_inside_tree():
		return
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var s := board_xf.basis.get_scale().x
	var pos := M.pose_position(target, distance, pitch)
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * M.pose_basis(pitch),
		board_xf * pos)
	# Keep near/far sensible if a headset build scales the board.
	camera.near = 0.3 * s
	camera.far = 800.0 * s


## Reframes the current view, such as when a fold opens or closes.
func reframe() -> void:
	_on_resize()


func _on_resize() -> void:
	skip_flight()
	match view:
		View.PLAY:
			_go(land_pose(land), true)
		View.WORLD:
			_go(world_pose(), true)
		View.TITLE:
			_go(title_pose(), true)


# --- Moving the camera yourself ----------------------------------------------

## Pans by a screen drag in pixels, within limits that keep the board on screen.
func pan_pixels(relative: Vector2) -> void:
	skip_flight()
	var h := get_viewport().get_visible_rect().size.y
	var metres_per_px := 2.0 * distance * tan(deg_to_rad(vfov) * 0.5) / maxf(h, 1.0)
	target.x -= relative.x * metres_per_px
	target.z -= relative.y * metres_per_px / sin(deg_to_rad(-pitch))
	_clamp_free()
	_apply()


func zoom_steps(steps: float) -> void:
	skip_flight()
	distance *= pow(0.88, steps)
	_clamp_free()
	_apply()


func _clamp_free() -> void:
	var near_limit := M.distance_to_fit(G.FIELD_SIZE * 2.0, vfov, aspect(), 1.0)
	var far_limit: float = world_pose()["distance"] * 1.25
	distance = clampf(distance, near_limit, far_limit)
	target.x = clampf(target.x, -G.HALF_BOARD, G.HALF_BOARD)
	target.z = clampf(target.z, -G.HALF_BOARD, G.HALF_BOARD)


## Back to the view the game last asked for.
func recentre() -> void:
	set_pose({"target": _home_target, "distance": _home_distance, "pitch": -90.0})
