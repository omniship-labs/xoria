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
## A flight sets off that dips under the water along this way (board space, x and z).
signal dives(way: PackedVector2Array)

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
## the menu and the round buttons this much of the bottom, in UI pixels. The map
## ends at about 210; the rest is a gap, so the far fields never touch it on a
## short screen (a closed iPhone Duo).
@export var portrait_top_px := 224.0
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
## Room left (x) and right (y) of the world, UI pixels: on a book half open, or
## on two screens, the world is centred on one side and the UI has the other.
var fold_sides_px := Vector2.ZERO
## Room above and below the world on its own side, where no controls sit.
const FOLD_SIDE_BAND_PX := 24.0
## What the clock, the camera hole and the home bar cover at the top and the
## bottom (UI pixels): the controls sit in from them, so their bands do too.
var safe_top_px := 0.0
var safe_bottom_px := 0.0

## The flight routes drawn by hand (XoriaFlightRoutes), loaded at the start.
var routes: XoriaFlightRoutes

@onready var camera: Camera3D = $Camera3D
@onready var fade_rect: ColorRect = $Fade/Rect

## Drone flights between turns (issue #16, feature 3). Off cuts straight to the
## next view; reduced motion fades instead of flying.
@export var flights_enabled := true
@export var reduced_motion := false
## How long a flight between neighbouring lands takes, in seconds. Corner to
## corner takes about a third longer. The one setting to tune the flights by.
@export var flight_seconds := 3.4
## How high the drone flies over the ground on the level part, in metres. It is
## smaller than the people living there, who stand 1 m tall, so it looks at the
## lands from below their eyes.
@export var eye_height := 0.8
## How close the drone passes over and beside things on a flight between lands,
## in metres: only what is in its own path lifts it, so it fits between houses.
@export var drone_clearance := 0.35
@export var drone_radius := 0.25
## How far above the land the camera keeps on every other move (the title, to
## and from the whole world), and how far round it looks, in metres.
@export var terrain_clearance := 1.2
@export var terrain_radius := 1.0
## How fast the drone climbs to get over them, in metres a second, so it
## starts rising well before it gets there and comes back down after.
@export var terrain_climb := 5.0
## Where the camera looks on the way. Try them while the game runs: pick the
## camera rig in the Remote scene tree; each new flight uses what is set.
@export_group("Flight camera")
## The furthest the view turns from north to face the way it flies, in degrees
## (180 always faces forward, 0 keeps facing straight up the board).
@export_range(0.0, 180.0, 5.0) var flight_turn := XoriaFlightPath.TURN_LIMIT
## Where the view looks on the level part of a flight, in degrees (0 is level,
## negative is down): the horizon shows near the top of the picture.
@export_range(-60.0, 0.0, 1.0) var flight_look := XoriaFlightPath.LOOK_PITCH
## On flights back down the board: how much of the picture may be empty sky
## past the board's edge. Less looks further down at the lands, 1 never does.
@export_range(0.0, 1.0, 0.01) var flight_sky := XoriaFlightPath.SKY
## The steepest it looks down for that, in degrees.
@export_range(-85.0, 0.0, 1.0) var flight_steepest := XoriaFlightPath.STEEPEST
## Where a flight would face mostly empty sky however far it looks down, it
## keeps facing the lands and backs away instead. This is how much of the
## picture may be empty before it does (1 always turns to face the way).
@export_range(0.0, 1.0, 0.01) var flight_turn_sky := XoriaFlightPath.TURN_SKY
## On flights back down the board: by what share of the flight the view has
## turned back to north. Less turns back sooner, 1 only at the very end.
@export_range(0.5, 1.0, 0.01) var flight_turned_back := XoriaFlightPath.SOUTH_TURNED
## How low the level part lies, as a share of the lower play view's height
## (never below eye_height).
@export_range(0.0, 1.0, 0.01) var flight_low_share := XoriaFlightPath.LOW_SHARE
@export_group("")
## A tap, click or key eases the flight into its stop over this long.
@export var skip_seconds := 0.3
@export var fade_seconds := 0.22

var view: View = View.WORLD
var land := -1
## The pose: what the camera looks at (board space), how far, how pitched.
var target := Vector3.ZERO
var distance := 60.0
var pitch := -60.0
## How far the view is turned from north, in degrees (positive turns left,
## toward the west). Every view the game asks for faces north (0), except the
## phone's title shot and free flight.
var yaw := 0.0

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
## The way a level flight takes, built when it starts.
var _path: XoriaFlightPath
## Set when a game starts: its first flight to cross the pirate cove's bay dips
## under the water for a moment.
var dip_next := false
## Easing out of a skipped flight: from this camera transform, over skip_seconds.
var _skipping := false
var _skip_t := 0.0
var _skip_from := Transform3D()
var _skip_len := 0.3
var _from := {}
var _to := {}
## The lens from and to while the launch glide changes it (x is 0 otherwise).
var _glide_fov := Vector2.ZERO
## Set while a glide to the title keeps the camera clear of the ground.
var _clear_ground := false
## How long the flight from the title into a game takes, in seconds: a glide
## as unhurried as the launch's, so the title runs on into play.
@export var title_leave_seconds := 2.4
var _fade: Tween

## Free flight (issue #47): Explore mode's drone. Whoever drives it sets
## free_move every frame (x right, y up, z forward, each -1 to 1) and adds
## turns with add_free_look; the rig steps the drone and moves the camera.
var free := XoriaFreeFlight.new()
var free_move := Vector3.ZERO
## The villagers and animals the drone rises over, on flights and in Explore.
var passers := XoriaPassers.new()
## How far over its own way the drone is for them now (board space, metres).
var _lifted := 0.0
## How fast the drone moves in Explore, by whatever moves it (metres a second).
var _free_pace := Vector3.ZERO
var _free_was := Vector3.INF
var _free_look := Vector2.ZERO
## How far past the board's edge the drone may fly, in metres (Technical design,
## Camera: Default, to confirm): well out past the rim, so it can look back at
## the island and go down beside its cliffs.
@export var free_edge_margin := 24.0
## Where Explore starts: low over the south edge, looking north over the
## whole board, inside the drone's limits.
const FREE_START := {"target": Vector3(0, 0, -2), "distance": 28.0, "pitch": -24.0}
## Set while the camera glides to FREE_START, to hand over on arrival.
var _free_pending := false


## Whether the in-game controls are stacked, as on a phone held upright, and
## need its taller bands: 1 yes, 0 no (a tablet held upright has them as on a
## wide screen), -1 goes by the screen's shape. Main sets it from the screens.
var stacked_controls := -1


func _phone_bands() -> bool:
	return aspect() < 0.8 if stacked_controls < 0 else stacked_controls == 1


func _ready() -> void:
	arrived.connect(func() -> void:
		if _free_pending:
			_free_pending = false
			start_free())
	camera.fov = vfov
	camera.near = NEAR
	camera.far = 800.0
	if routes == null:
		routes = XoriaFlightRoutes.load_saved()
	get_viewport().size_changed.connect(_on_resize)
	view_world(true)


## The shape, width over height, of the part of the screen the world is centred
## in: all of it, or one side of a fold.
func aspect() -> float:
	var s := get_viewport().get_visible_rect().size
	return s.x * (1.0 - _side_shares().x - _side_shares().y) / maxf(s.y, 1.0)


## The shares of the screen's width kept free left and right of the world.
func _side_shares() -> Vector2:
	if fold_sides_px == Vector2.ZERO:
		return Vector2.ZERO
	var w := maxf(get_viewport().get_visible_rect().size.x, 1.0)
	return (fold_sides_px / w).clampf(0.0, 0.7)


## Where the middle of the view sits across the screen, from -1 (left edge) to
## 1: off centre beside a fold. Flying free looks straight ahead.
func view_centre() -> float:
	if fold_sides_px == Vector2.ZERO or is_free():
		return 0.0
	var s := _side_shares()
	return s.x - s.y


## Slides the picture sideways without turning the camera, so the view's middle
## falls on the world's side of a fold. The lens keeps camera.fov.
func _aim_lens() -> void:
	var c := view_centre()
	if is_zero_approx(c):
		if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		return
	var tall := 2.0 * camera.near * tan(deg_to_rad(camera.fov) * 0.5)
	var s := get_viewport().get_visible_rect().size
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.size = tall
	camera.frustum_offset = Vector2(-c * tall * 0.5 * s.x / maxf(s.y, 1.0), 0.0)


## The share of the screen height kept free at the bottom for the controls.
func bottom_share() -> float:
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var band := portrait_bottom_px if _phone_bands() else landscape_controls_px
	if fold_bottom_px > 0.0:
		return clampf(fold_bottom_px / maxf(h, 1.0), 0.0, 0.6)
	if fold_sides_px != Vector2.ZERO:
		return clampf((FOLD_SIDE_BAND_PX + safe_bottom_px) / maxf(h, 1.0), 0.0, 0.4)
	if extra_bottom_px > 0.0:
		band = extra_bottom_px
	else:
		band += safe_bottom_px
	return clampf(band / maxf(h, 1.0), 0.0, 0.5)


## The share of the screen height kept free at the top for the controls.
func top_share() -> float:
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var band := portrait_top_px if _phone_bands() else top_controls_px
	if fold_bottom_px > 0.0:
		return 0.04
	if fold_sides_px != Vector2.ZERO:
		return clampf((FOLD_SIDE_BAND_PX + safe_top_px) / maxf(h, 1.0), 0.0, 0.4)
	if extra_top_px > 0.0:
		band = extra_top_px
	else:
		band += safe_top_px
	return clampf(band / maxf(h, 1.0), 0.0, 0.4)


## The pose that looks down at the play slant on a square of the board, centred
## in the space above the controls.
func _fit_pose(center: Vector3, side: float, margin: float, pitch_deg: float = NAN) -> Dictionary:
	if is_nan(pitch_deg):
		pitch_deg = play_pitch
	var fit := M.fit_above_band(side, vfov, aspect(), margin, bottom_share(), top_share(), pitch_deg)
	return {"target": center + Vector3(0, 0, fit.y), "distance": fit.x, "pitch": pitch_deg}


## The play view of one land: the land's own slant (land_pitch), framed on
## its field tops where they really are (cliff falls' pillars stand high), and
## centred between the top bar and the controls.
func land_pose(l: int) -> Dictionary:
	var corners := land_corners(l)
	# Worked out once per land and screen shape: a turn asks for it more than
	# once, and on a tall screen the search below takes many tries.
	var change := routes.for_view(aspect() < 1.0, l).view_of(l) if routes \
		else XoriaFlightRoutes.PLAIN_VIEW
	var asked := [corners, land_pitch(l), vfov, aspect(), bottom_share(), top_share(), change]
	if _land_poses.has(l) and _land_poses[l][0] == asked:
		return (_land_poses[l][1] as Dictionary).duplicate()
	var pitch_deg := land_pitch(l)
	var pose := M.fit_points(corners, vfov, aspect(), 1.06, bottom_share(), top_share(), pitch_deg)
	# On a tall screen (phone portrait) a land seen at a low slant is a thin
	# strip, with the land in front of it filling the screen. Look further
	# down until the land fills a good share of the space between the controls.
	while aspect() < 1.0 and pitch_deg > STEEPEST_PLAY_PITCH \
			and land_fill(corners, pose) < MIN_LAND_FILL:
		pitch_deg = maxf(pitch_deg - 2.5, STEEPEST_PLAY_PITCH)
		pose = M.fit_points(corners, vfov, aspect(), 1.06, bottom_share(), top_share(), pitch_deg)
	pose["land"] = l
	# Moved by hand in the flight editor, if at all.
	pose["target"] += Vector3(change.x, 0.0, change.y)
	pose["distance"] *= change.z
	pose["pitch"] = clampf(pose["pitch"] - change.w, -88.0, -10.0)
	_land_poses[l] = [asked, pose.duplicate()]
	return pose


## The last play view worked out for each land: land -> [what it was worked
## out from, pose].
var _land_poses := {}


## Extra degrees down for each land's play view, on top of play_pitch: lands
## crowded with tall trees or raised fields look a little further down, so
## what stands in front hides less of the fields. Index = land (0 pine wood,
## 1 snowy ridge, 2 cliff falls, 3 rust wastes, 4 village green, 5 pirate
## cove, 6 blossom hills, 7 jungle falls, 8 standing stones).
@export var land_tilt: PackedFloat32Array = [8.0, 0.0, 10.0, 0.0, 4.0, 0.0, 8.0, 12.0, 4.0]
## The share of the space between the top bar and the controls a land should
## fill at least, top to bottom, before its view looks further down. A square
## land on a phone held upright fills this at about 50 degrees down.
const MIN_LAND_FILL := 0.6
## The steepest a play view may look, however tall the screen.
const STEEPEST_PLAY_PITCH := -70.0


## The slant of a land's play view, before any steepening for a tall screen.
func land_pitch(l: int) -> float:
	var tilt := land_tilt[l] if l >= 0 and l < land_tilt.size() else 0.0
	return clampf(play_pitch - tilt, -90.0, -5.0)


## The corners of a land's field tops, in board space.
func land_corners(l: int) -> PackedVector3Array:
	var corners := PackedVector3Array()
	var half := G.FIELD_SIZE * 0.5
	for p in field_tops(l):
		for dx in [-half, half]:
			for dz in [-half, half]:
				corners.append(p + Vector3(dx, 0.0, dz))
	return corners


## How much of the space between the bands the points fill, top to bottom.
func land_fill(points: PackedVector3Array, pose: Dictionary) -> float:
	var eye := M.pose_position(pose["target"], pose["distance"], pose["pitch"])
	var lo := INF
	var hi := -INF
	for p in points:
		var s := M.screen_point(p, eye, pose["pitch"], vfov, aspect())
		lo = minf(lo, s.y)
		hi = maxf(hi, s.y)
	var band := (1.0 - 2.0 * top_share()) + (1.0 - 2.0 * bottom_share())
	return (hi - lo) * 1.06 / maxf(band, 0.01)


## Fields whose tops stand higher than this (metres) count as raised (cliff falls).
const RAISED_FIELDS := 0.5


## The middle of each field's top in board space: where the land's field
## marker is, at the height of the land there.
func field_tops(l: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if world == null or not world.is_inside_tree():
		for field in 9:
			out.append(G.field_center(R.move_of(l, field)))
		return out
	for field in 9:
		# At rest, so the view doesn't depend on where the swell is just now.
		var c := world.fields.rest_pose(R.move_of(l, field)).origin
		out.append(Vector3(c.x, maxf(c.y, world.terrain.height_at(c.x, c.z)), c.z))
	return out


## Under Game over's headline on an upright phone there is height to spare, so
## the camera stands further back and shows the island whole.
const PHONE_OVER_MARGIN := 1.42
## With less room than this (height over width), as with the largest text on
## a short phone, the lands come first and the island's rim may run under the
## panel.
const PHONE_OVER_ROOM := 0.75


## The pose that shows the whole world: the board from high above.
func world_pose() -> Dictionary:
	var margin := 1.04
	# The free space between the bands, as height over width.
	var room := (1.0 - top_share() - bottom_share()) / maxf(aspect(), 0.01)
	if extra_top_px > 0.0 and aspect() < 0.8 and room > PHONE_OVER_ROOM:
		margin = PHONE_OVER_MARGIN
	return _fit_pose(Vector3.ZERO, G.BOARD_SIZE, margin, world_pitch)


## The title view, framed like the key art: a long lens from far off and low,
## so the board sits flat under the title with the clouds and the
## sky behind it. Fits the board's width on a narrow screen.
const TITLE_FOV := 30.0
const TITLE_DISTANCE := 90.0
const TITLE_TARGET := Vector3(0, 0, -12)


## The title view comes closer to the land and looks further down
## (decision, 17 Dec), so the land fills the screen behind the menus and the
## sky stays out of the picture, on wide screens (the website) and phones
## alike. On a phone held upright the island's sides may run off the edges.
@export var title_zoom := 0.78
@export var title_pitch := -30.0
@export var title_phone_zoom := 0.55
@export var title_phone_pitch := -30.0

## The launch opens on the title view above (the start) and glides from there
## to the title's resting shot (the end), where the title rests from then on
## (decisions, 19 Dec: phones first, then wide screens too). The end is a
## drone's view, low over the south edge where the blossom hills meet the
## jungle, looking north across the village to the snowy ridge and its falls,
## turned a little east, with the play lens. A phone held upright sits lower
## and closer; a wide screen a little higher and further back, so the ridge
## still shows under the logo.
@export var title_phone_end_eye := Vector3(-8.0, 5.5, 19.0)
@export var title_phone_end_pitch := -14.0
@export var title_phone_end_yaw := -10.0
@export var title_wide_end_eye := Vector3(-9.0, 7.0, 24.0)
@export var title_wide_end_pitch := -14.0
@export var title_wide_end_yaw := -12.0
## How long the launch glide takes, in seconds.
@export var title_glide_seconds := 3.0
## How long the glide back to the title takes, such as leaving Explore.
@export var title_return_seconds := 2.2
## Which title framing to use: -1 follows the screen's shape (a phone held
## upright gets the phone framing), 0 always the wide one, 1 always the
## phone one (tests and screenshots).
var title_layout := -1


## True when the title uses the phone framing (a narrow, upright screen).
## A phone held sideways uses the wide framing.
func phone_title() -> bool:
	if title_layout >= 0:
		return title_layout == 1
	return phone_framing(aspect())


## Which title framing a screen of this shape (width over height) gets.
static func phone_framing(screen_aspect: float) -> bool:
	return screen_aspect < 0.8


## Where the launch starts: the title view as it was before the glide, the
## board under the title through the long lens.
func title_start_pose() -> Dictionary:
	var widen := maxf(1.0, (16.0 / 9.0) / maxf(aspect(), 0.1))
	var phone := phone_title()
	var zoom := title_phone_zoom if phone else title_zoom
	return {"target": TITLE_TARGET, "distance": TITLE_DISTANCE * widen * zoom,
		"pitch": title_phone_pitch if phone else title_pitch}


## Where the title rests: on a phone, the end of the launch glide; on a wide
## screen, the same as the start.
func title_pose() -> Dictionary:
	var phone := phone_title()
	var eye := title_phone_end_eye if phone else title_wide_end_eye
	var p := title_phone_end_pitch if phone else title_wide_end_pitch
	var y := title_phone_end_yaw if phone else title_wide_end_yaw
	var reach := 20.0
	var ahead := M.pose_basis(p, y) * Vector3.FORWARD
	return {"target": eye + ahead * reach, "distance": reach, "pitch": p, "yaw": y}


## The lens of the title's resting shot: the play lens, so going into a game
## keeps it. Only the launch's first view uses the long lens.
func title_fov() -> float:
	return vfov


## True when the launch should glide: the start and the end differ, and
## flights are on without reduced motion.
func has_title_glide() -> bool:
	if not flights_enabled or reduced_motion:
		return false
	var a := title_start_pose()
	var b := title_pose()
	return (a["target"] as Vector3).distance_to(b["target"]) > 0.01 \
		or absf(a["distance"] - b["distance"]) > 0.01 or absf(a["pitch"] - b["pitch"]) > 0.01 \
		or absf(a.get("yaw", 0.0) - b.get("yaw", 0.0)) > 0.01


func view_title() -> void:
	_free_pending = false
	view = View.TITLE
	land = -1
	_set_fov(title_fov(), true)
	_go(title_pose(), true)


## Puts the camera on the start of the launch glide at once (the title view
## as it was), ready for glide_to_title.
func view_title_start() -> void:
	_free_pending = false
	view = View.TITLE
	land = -1
	_set_fov(TITLE_FOV, true)
	_home_target = title_pose()["target"]
	_home_distance = title_pose()["distance"]
	_end_flight_state()
	set_pose(title_start_pose())


## Glides from wherever the camera is to the title's resting shot over
## `seconds` (title_glide_seconds unless given): the spot looked at slides
## across, the distance closes evenly in scale and the slant and turn ease
## between the two, speeding up and slowing down gently, never dipping into
## the ground. A tap eases it into its stop, as with any flight. Flights off
## cut there; reduced motion fades.
func glide_to_title(seconds: float = -1.0) -> void:
	_free_pending = false
	view = View.TITLE
	land = -1
	var pose := title_pose()
	_home_target = pose["target"]
	_home_distance = pose["distance"]
	drifting = false
	if not is_inside_tree() or not flights_enabled:
		_end_flight_state()
		_set_fov(title_fov(), true)
		set_pose(pose)
		arrived.emit()
		return
	if reduced_motion or _down_beside_cliffs():
		_set_fov(title_fov(), true)
		_fade_to(pose)
		return
	_end_flight_state()
	_from = current_pose()
	_to = pose
	_glide_fov = Vector2(camera.fov, title_fov())
	_clear_ground = true
	_flight_len = maxf(seconds if seconds > 0.0 else title_glide_seconds, 0.1)
	_level = false
	_path = null
	_flying = true
	_skipping = false
	_flight_t = 0.0
	flight_started.emit()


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
	var leave := _leaving_title(instant)
	_set_fov(vfov, instant)
	view = View.PLAY
	land = l
	_go(land_pose(l), instant)
	if leave:
		_stretch_flight(title_leave_seconds)


func view_world(instant: bool = false) -> void:
	_free_pending = false
	var leave := _leaving_title(instant)
	_set_fov(vfov, instant)
	view = View.WORLD
	land = -1
	_go(world_pose(), instant)
	if leave:
		_stretch_flight(title_leave_seconds)


## True when a view asked for now flies out of the title.
func _leaving_title(instant: bool) -> bool:
	return view == View.TITLE and not instant and not drifting


## Gives the flight just started from the title this length, and eases the
## lens along with it rather than in its own quicker glide.
func _stretch_flight(seconds: float) -> void:
	if not _flying or _skipping or _level or (_fade and _fade.is_valid()):
		return
	_flight_len = maxf(seconds, 0.1)
	if not is_equal_approx(camera.fov, vfov):
		if _fov_tween:
			_fov_tween.kill()
		_glide_fov = Vector2(camera.fov, vfov)


func current_pose() -> Dictionary:
	var pose := {"target": target, "distance": distance, "pitch": pitch}
	if _pose_land >= 0:
		pose["land"] = _pose_land
	if not is_zero_approx(yaw):
		pose["yaw"] = yaw
	return pose


## The land whose play view the camera last settled on, or -1.
var _pose_land := -1


func set_pose(pose: Dictionary) -> void:
	target = pose["target"]
	distance = pose["distance"]
	pitch = pose["pitch"]
	yaw = pose.get("yaw", 0.0)
	_pose_land = pose.get("land", -1)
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
	# A long way down and up again (a phone's high play views) or a wide turn
	# takes a little longer, whichever asks for more, so it stays unhurried.
	var h := minf(_pose_height(from), _pose_height(to))
	var drop := h * (1.0 - flight_low_share)
	return flight_seconds * clampf(0.82 + travel * 0.015, 1.0, 1.45) * _route_stretch(from, to) * _speed_stretch(from, to) \
		+ maxf(clampf((drop - LONG_DROP) * LONG_DROP_SECONDS, 0.0, 1.3), _turn_seconds(from, to))


## Turning to face the way and back again takes this much longer for a flight
## straight back south, less for a smaller turn.
const TURN_SECONDS := 2.2


func _turn_seconds(from: Dictionary, to: Dictionary) -> float:
	var a := M.pose_position(from["target"], from["distance"], from["pitch"])
	var b := M.pose_position(to["target"], to["distance"], to["pitch"])
	var turn := absf(XoriaFlightPath.heading_of(Vector2(b.x - a.x, b.z - a.z)))
	return TURN_SECONDS * minf(turn, deg_to_rad(flight_turn)) / PI


## Sinking further than this (metres) lengthens a flight, by this many seconds
## per metre more.
const LONG_DROP := 10.0
const LONG_DROP_SECONDS := 0.08


static func _pose_height(pose: Dictionary) -> float:
	return M.pose_position(pose["target"], pose["distance"], pose["pitch"]).y


## A level flight goes from one land's play view to another's; anything to or
## from the whole world rises or drops straight.
func _is_level(from: Dictionary, to: Dictionary) -> bool:
	var travel: float = (from["target"] as Vector3).distance_to(to["target"])
	# Both ends are play views. Each land has its own slant and distance, and
	# the flight eases from one to the next, however different they are.
	return travel >= 0.5 and from.has("land") and to.has("land")


func _start_flight(pose: Dictionary) -> void:
	_from = current_pose()
	_to = pose
	_flight_len = flight_length(_from, _to)
	if _flight_len <= 0.0:
		set_pose(pose)
		arrived.emit()
		return
	_level = _is_level(_from, _to)
	_path = null
	if _level:
		if dip_next and world and world.sea:
			_path = flight_path(_from, _to, world.sea)
			if _path:
				dip_next = false
				_flight_len += XoriaFlightDive.SECONDS
				dives.emit(_path.way_under())
		if _path == null:
			_path = flight_path(_from, _to)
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
	elif depth() > 0.0 or (world and world.room
			and world.room.at(_drone_at().x, _drone_at().z, _drone_at().y).y < XoriaDroneRoom.SKY):
		# Under water, a bridge or a tree the short way up goes through things.
		_fade_to(_to, false)
	elif not _skipping:
		_skipping = true
		_skip_t = 0.0
		_skip_len = skip_seconds
		_skip_from = _without_lift()


## How far the drone is under the water on a flight that dips (metres; 0 over it),
## and whether it is on one that has still to come up for good.
func depth() -> float:
	return maxf(XoriaSeaRoom.SURFACE - _drone_at().y, 0.0) if is_dipping() else 0.0


func is_dipping() -> bool:
	return _flying and _level and _path != null and _path.under != Vector2.ZERO


## Where the camera is, in board space.
func _drone_at() -> Vector3:
	var at := camera.global_position
	return world.board.global_transform.affine_inverse() * at if world else at


func advance_flight(delta: float) -> void:
	# A fade (reduced motion) sets the new view itself, half way.
	if not _flying or (_fade and _fade.is_valid()):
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
			p.y = maxf(p.y, world.terrain.highest_near(p.x, p.z, drone_radius) + drone_clearance)
			_lifted = passers.lift(p, (board_xf.affine_inverse() * end.origin - p) / maxf(_skip_len, 0.1))
			origin = board_xf * (p + Vector3.UP * _lifted)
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
	var y: float = _to.get("yaw", 0.0)
	var pos := M.pose_position(_to["target"], _to["distance"], _to["pitch"], y)
	return Transform3D(board_xf.basis.orthonormalized() * M.pose_basis(_to["pitch"], y), board_xf * pos)


func _process(delta: float) -> void:
	advance_flight(delta)
	# The drone keeps real time, so it still flies while photo mode has the
	# world paused (time scale 0).
	advance_free(_real_delta())
	_aim_lens()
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
		world.detail.set_active(detail_land())
		world.show_mist(mist_spots())
		world.show_mist_around(_mist_land(), surround_mist(), routes.surround_radius if routes else 0.0)


## Brings the mist to what this view calls for at once, with no fading.
func settle_mist() -> void:
	if world != null and routes != null and world.is_inside_tree():
		world.show_mist(mist_spots(), true)
		world.show_mist_around(_mist_land(), surround_mist(), routes.surround_radius, true)


## A land to show the mist of although another camera is looked through (the
## flight editor's picture at the end of a flight); -1 for none.
var arrival_land := -1


## The mist placed over the land in play, once the camera has got there; none
## anywhere else, nor while another camera is looked through (the flight
## editor's map).
func mist_spots() -> PackedVector4Array:
	var l := _mist_land()
	return routes.mist_of(l) if l >= 0 else PackedVector4Array()


## How thick the mist round the land in play is; none anywhere else.
func surround_mist() -> float:
	return routes.surround if _mist_land() >= 0 else 0.0


## Whose mist to show (-1: none). On the way to a land there is none: it comes
## in when the flight ends.
func _mist_land() -> int:
	if routes == null:
		return -1
	if arrival_land >= 0:
		return arrival_land
	return land if view == View.PLAY and camera.current and not _flying else -1


## The land that keeps all its small props now (XoriaLandDetail).
func detail_land() -> int:
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var xf := board_xf.affine_inverse() * camera.global_transform
	return XoriaLandDetail.land_for(land, view == View.PLAY, xf.origin, -xf.basis.z.normalized())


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


## Turns the view by angle radians (positive right) round the ground spot in
## the middle of the screen, as a two-finger twist does in play.
func drift_twist(angle: float) -> void:
	if is_flying():
		return
	if not drifting:
		_start_drift()
	# The drone circles the middle of the view: let the drift's edge hold the
	# whole circle, so a twist never pushes the view off the spot.
	var pivot := _view_pivot()
	var arm := Vector2(free.position.x - pivot.x, free.position.z - pivot.z).length()
	var off := Vector2(pivot.x - free.centre.x, pivot.z - free.centre.y)
	free.edge = maxf(free.edge, maxf(absf(off.x), absf(off.y)) + arm + 0.5)
	free_twist(angle)


func _start_drift() -> void:
	var l := land
	start_free()
	free.rim = null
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
	if free.under_cover():
		_fade_to(pose)
		return
	_end_flight_state()
	_to = pose
	_flying = true
	_skipping = true
	_skip_t = 0.0
	_skip_len = drift_return_seconds
	_skip_from = _without_lift()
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
	free.room = world.room if world else null
	free.rim = world.rim if world else null
	free.ceiling = free_ceiling()
	free.edge = G.HALF_BOARD + free_edge_margin
	free.centre = Vector2.ZERO
	drifting = false
	free.start_at(board_xf.affine_inverse() * _without_lift())
	_free_pace = Vector3.ZERO
	_free_was = Vector3.INF
	free_move = Vector3.ZERO
	_free_look = Vector2.ZERO
	view = View.FREE
	land = -1
	_apply_free()


## True while Explore walks as one of the lands' people (XoriaExploreWalk):
## the drone waits, and the camera goes where the walk puts it.
var walking := false


## Glides from the drone's view to a pose behind whoever the player walks as.
func enter_walk(pose: Dictionary) -> void:
	stop_glide()
	free_move = Vector3.ZERO
	walking = true
	if flights_enabled and _down_beside_cliffs():
		_fade_to(pose)
		return
	_go(pose, false)


## True while the camera is below the ground's level, out beside the cliffs:
## no glide from there gets back over the island without going through it, so
## the view fades instead.
func _down_beside_cliffs() -> bool:
	if not is_inside_tree():
		return false
	var at := camera.global_position
	return (world.board.global_transform.affine_inverse() * at if world else at).y < 0.0


## Puts the camera at a spot in board space, looking along yaw and pitch
## (radians). The drone goes along, so it flies on from there afterwards.
func follow_walk(at: Vector3, look_yaw: float, look_pitch: float) -> void:
	free.position = at
	free.yaw = look_yaw
	free.pitch = look_pitch
	free.velocity = Vector3.ZERO
	_free_look = Vector2.ZERO
	_apply_free()


## Hands the camera back to the drone, where it is.
func leave_walk() -> void:
	if not walking:
		return
	walking = false
	if view == View.FREE:
		start_free()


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
	if view != View.FREE or walking:
		return
	free.turn(_free_look)
	_free_look = Vector2.ZERO
	if is_gliding() and free_move == Vector3.ZERO:
		_advance_glide(delta)
	else:
		stop_glide()
		free.step(delta, free_move)
	_measure_pace(delta)
	_apply_free()


## Drags, pinches and glides move the drone too, so its speed is taken from
## where it has been, evened out over a moment.
func _measure_pace(delta: float) -> void:
	if delta <= 0.0:
		return
	if _free_was != Vector3.INF:
		_free_pace = _free_pace.lerp((free.position - _free_was) / delta, 1.0 - exp(-8.0 * delta))
	_free_was = free.position


## Where the camera would be with nobody in the way.
func _without_lift() -> Transform3D:
	var xf := camera.global_transform
	var board_basis := world.board.global_basis if world else Basis.IDENTITY
	xf.origin -= board_basis * Vector3.UP * _lifted
	return xf


# --- Explore's gestures, like a maps app -------------------------------------
# Decision (23 Dec): Explore moves like a maps app rather than by invisible
# thumb sticks. A drag holds the ground and slides it, a pinch or the scroll
# wheel goes closer or further toward the point under the fingers or the
# pointer, a twist turns the view round the spot in the middle, and a
# two-finger drag up or down tilts it.

## The nearest the drone glides to the ground point it zooms toward, metres.
const FREE_ZOOM_NEAREST := 1.0
## How far a ground point is taken to be when the view looks at the sky.
const FREE_SKY_DISTANCE := 40.0


## The board-space ray through a point on the screen (the screen's middle if
## none is given), from the drone.
func free_ray(screen_pos: Vector2 = Vector2(-1, -1)) -> Vector3:
	var basis := free.basis()
	if not is_inside_tree() or screen_pos.x < 0.0:
		return -basis.z
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var global_ray := camera.project_ray_normal(screen_pos)
	return (board_xf.basis.orthonormalized().inverse() * global_ray).normalized()


## How far along the ray the ground is, in metres (FREE_SKY_DISTANCE when it
## looks up or along the ground).
func free_ground_distance(ray: Vector3) -> float:
	if _beside_island():
		return free.distance_to_island(ray, FREE_SKY_DISTANCE)
	var ground := free.ground_below()
	if ray.y > -0.05:
		return FREE_SKY_DISTANCE
	return minf((free.position.y - ground) / -ray.y, FREE_SKY_DISTANCE * 2.0)


## True while the drone is out past the rim and level with the cliffs, where
## what it looks at is the rock beside it, not the ground below.
func _beside_island() -> bool:
	return free.position.y < 1.0 and free.off_island()


## A drag of relative pixels: the ground under the finger moves with it.
func free_pan_pixels(relative: Vector2) -> void:
	if view != View.FREE:
		return
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	var d := free_ground_distance(free_ray())
	var metres_per_px := 2.0 * d * tan(deg_to_rad(vfov) * 0.5) / maxf(h, 1.0)
	# Looking at a slant, a pixel up the screen covers more ground.
	var stretch := 1.0 / maxf(sin(-free.pitch), 0.35)
	var p := free.position - free.right() * relative.x * metres_per_px
	if _beside_island():
		# The rock stands up in front of the drone: slide it up and down.
		p += free.basis().y * relative.y * metres_per_px
	else:
		p += free.forward() * relative.y * metres_per_px * stretch
	free.move_to(p)
	_apply_free()


## Goes closer (factor over 1) or further (under 1) toward the ground point
## under screen_pos, as a pinch or a scroll step does.
func free_zoom_at(factor: float, screen_pos: Vector2 = Vector2(-1, -1)) -> void:
	if view != View.FREE or factor <= 0.0:
		return
	var ray := free_ray(screen_pos)
	var d := free_ground_distance(ray)
	var step := d * (1.0 - 1.0 / factor)
	# Never right onto the ground.
	step = minf(step, d - FREE_ZOOM_NEAREST)
	if factor > 1.0 and step <= 0.0:
		return
	free.move_to(free.position + ray * step)
	_apply_free()


## Turns the view by angle radians (positive turns right) round the ground
## spot in the middle of the screen, which stays where it is.
func free_twist(angle: float) -> void:
	if view != View.FREE:
		return
	var pivot := _view_pivot()
	var arm := free.position - pivot
	arm = arm.rotated(Vector3.UP, -angle)
	free.turn(Vector2(angle, 0.0))
	free.move_to(pivot + arm)
	_apply_free()


## A double tap or double click glides there: most of the way to the ground
## point under screen_pos, over FREE_GLIDE_SECONDS, easing in and out.
const FREE_GLIDE_SECONDS := 0.8
const FREE_GLIDE_SHARE := 0.6
var _glide_from := Vector3.ZERO
var _glide_to := Vector3.ZERO
var _glide_t := -1.0


func free_glide_to(screen_pos: Vector2) -> void:
	if view != View.FREE:
		return
	var ray := free_ray(screen_pos)
	var d := free_ground_distance(ray)
	var step := minf(d * FREE_GLIDE_SHARE, d - FREE_ZOOM_NEAREST)
	if step <= 0.0:
		return
	_glide_from = free.position
	_glide_to = free.position + ray * step
	_glide_t = 0.0


func is_gliding() -> bool:
	return _glide_t >= 0.0


## Any other gesture or key stops a glide where it is.
func stop_glide() -> void:
	_glide_t = -1.0


func _advance_glide(delta: float) -> void:
	if _glide_t < 0.0:
		return
	_glide_t = minf(1.0, _glide_t + delta / FREE_GLIDE_SECONDS)
	free.move_to(_glide_from.lerp(_glide_to, ease_travel(_glide_t)))
	if _glide_t >= 1.0:
		_glide_t = -1.0


## The spot a twist turns round: where the middle of the view meets the
## board (its base level, so a tree or a roof in the middle doesn't pull the
## spot toward the camera), or FREE_SKY_DISTANCE ahead when it looks up.
func _view_pivot() -> Vector3:
	var ray := free_ray()
	if _beside_island():
		return free.position + ray * free.distance_to_island(ray, FREE_SKY_DISTANCE)
	var d := FREE_SKY_DISTANCE if ray.y > -0.05 else minf(free.position.y / -ray.y,
		FREE_SKY_DISTANCE * 2.0)
	return free.position + ray * d


## Tilts the view by angle radians (positive looks up).
func free_tilt(angle: float) -> void:
	if view != View.FREE:
		return
	free.turn(Vector2(0.0, angle))
	_apply_free()


func _apply_free() -> void:
	if not is_inside_tree():
		return
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var basis := free.basis()
	_lifted = 0.0 if walking else minf(passers.lift(free.position, _free_pace), free.headroom())
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * basis,
		board_xf * (free.position + Vector3.UP * _lifted))
	# Close to the ground the small drone gets close to walls too: draw them
	# from nearer, so none is cut open. Higher up, the usual depth precision.
	# Behind someone on foot it keeps only XoriaExploreWalk.LENS from walls,
	# however high up they are.
	var near := WALK_NEAR if walking else clampf(free.position.y * 0.1, 0.1, 0.3)
	if near > 0.1 and not walking and world and world.room and not free.off_island() \
			and world.room.gap_round(free.position, near) < near:
		near = 0.1  # right beside a tree's crown or a tower, or under something
	camera.near = near * board_xf.basis.get_scale().x
	# Keep the pose in step, so a flight from here starts where the drone is.
	_pose_land = -1
	target = free.position - basis.z * 10.0
	distance = 10.0
	pitch = rad_to_deg(free.pitch)
	yaw = rad_to_deg(free.yaw)


func _end_flight_state() -> void:
	if _glide_fov.x > 0.0:
		camera.fov = _glide_fov.y
		_glide_fov = Vector2.ZERO
	_clear_ground = false
	_flying = false
	_skipping = false
	if _fade and _fade.is_valid():
		_fade.kill()
	if fade_rect:
		fade_rect.color.a = 0.0


## The drone's flight between two play views (decision 12 Dec, made calm on
## 16 Dec, a bird's flight since 23 Dec): it swoops down from above the land
## just played, faces the way it flies, follows the land closely, and climbs and
## turns back into the next play view, north up (XoriaFlightPath). To or from the whole world it
## pulls back or closes in (_pull_frame), easing the same way.
func _apply_flight(t: float) -> void:
	var board_xf := world.board.global_transform if world else Transform3D.IDENTITY
	var xf: Transform3D
	if _level and _path:
		xf = _path.frame(t)
	else:
		xf = _pull_frame(_from, _to, ease_travel(t))
		if _glide_fov.x > 0.0:
			camera.fov = lerpf(_glide_fov.x, _glide_fov.y, ease_travel(t))
		if _clear_ground and world:
			var floor_y := world.terrain.highest_near(xf.origin.x, xf.origin.z, terrain_radius) \
				+ terrain_clearance * 0.5
			if xf.origin.y < floor_y:
				xf.origin.y = floor_y
	# On foot the camera ends up among people, right behind one of them.
	_lifted = 0.0 if walking else passers.lift(xf.origin, _flight_pace(t))
	if _path:
		_lifted = _path.room_for(_lifted, t)
		if is_dipping():
			# Whoever swims has been told to make way (dives), and the rest are up there.
			_lifted *= smoothstep(XoriaSeaRoom.SURFACE - 0.3, XoriaSeaRoom.SURFACE + 0.5, xf.origin.y)
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * xf.basis,
		board_xf * (xf.origin + Vector3.UP * _lifted))
	# Low between things, near walls must not be cut open.
	if _level and _path:
		var up := world.terrain.height_at(xf.origin.x, xf.origin.z) if world else 0.0
		camera.near = lerpf(NEAR_LOW, NEAR, smoothstep(1.0, 5.0, xf.origin.y - up)) \
			* board_xf.basis.get_scale().x
	target = xf.origin - xf.basis.z * 10.0
	distance = 10.0


## How fast the flight moves at time t (0 to 1), in metres a second.
func _flight_pace(t: float) -> Vector3:
	if not _level or _path == null:
		return Vector3.ZERO
	var step := 5.0 / XoriaFlightPath.STEPS  # the track is made of short straight pieces
	var a := maxf(t - step, 0.0)
	var b := minf(t + step, 1.0)
	return (_path.frame(b).origin - _path.frame(a).origin) / ((b - a) * maxf(_flight_len, 0.001))


## How near the camera draws from, in metres, and when it flies low.
const NEAR := 0.3
const NEAR_LOW := 0.1
## And behind someone on foot.
const WALK_NEAR := 0.07


## A flight to or from the whole world (such as Game over) at k (0 to 1 along
## the way): the pose itself glides, the spot looked at across the board, the
## distance evenly in scale, the slant between the two. The camera keeps
## looking at the board all the way, so the lands shrink away (or grow) in the
## middle of the view, and the mountains behind come into view only as the
## whole world does. Decision (17 Dec): gliding the camera's position in a
## straight line instead aimed it past the board half way, and the mountains
## filled the screen.
static func _pull_frame(from: Dictionary, to: Dictionary, k: float) -> Transform3D:
	var tgt := (from["target"] as Vector3).lerp(to["target"], k)
	var d0 := maxf(from["distance"], 0.01)
	var d1 := maxf(to["distance"], 0.01)
	var dist := d0 * pow(d1 / d0, k)
	var p := lerpf(from["pitch"], to["pitch"], k)
	var y := rad_to_deg(lerp_angle(deg_to_rad(from.get("yaw", 0.0)), deg_to_rad(to.get("yaw", 0.0)), k))
	return Transform3D(M.pose_basis(p, y), M.pose_position(tgt, dist, p, y))


## The way of a level flight between two play views, through flight_route,
## clear of the painted lands.
## With a sea, the way that dips under its water, or null if this flight can't.
func flight_path(from: Dictionary, to: Dictionary, sea: XoriaSeaRoom = null) -> XoriaFlightPath:
	return XoriaFlightPath.build(from, to, flight_route(from, to),
		world.terrain if world else null, eye_height, drone_clearance, drone_radius,
		terrain_climb, flight_length(from, to) + (XoriaFlightDive.SECONDS if sea else 0.0), flight_turn, flight_look, flight_low_share,
		flight_sky, flight_steepest, flight_turned_back, flight_turn_sky, vfov, aspect(),
		flight_tweaks(from, to), _flight_book(from, to).aim(from.get("land", 0), to.get("land", 0)),
		flight_legs(from, to), sea)


## How much of the flight's time goes to speeding up, and as much to slowing
## down; in between it moves at one steady speed.
const EASE_SHARE := 0.3
const _EASE_STEPS := 256
static var _ease_table := PackedFloat32Array()


## How far along its way (0 to 1) a flight is at time t (0 to 1): it speeds
## up gently, holds one steady speed, and slows gently to a stop, with no jerk
## at either end. Speed is smoothstep up over the first EASE_SHARE of the time
## and down over the last, integrated.
static func ease_travel(t: float) -> float:
	if _ease_table.is_empty():
		var acc := PackedFloat32Array()
		acc.resize(_EASE_STEPS + 1)
		acc[0] = 0.0
		var total := 0.0
		for i in _EASE_STEPS:
			var u := (i + 0.5) / _EASE_STEPS
			total += smoothstep(0.0, EASE_SHARE, u) * smoothstep(0.0, EASE_SHARE, 1.0 - u)
			acc[i + 1] = total
		for i in acc.size():
			acc[i] /= total
		_ease_table = acc
	var x := clampf(t, 0.0, 1.0) * _EASE_STEPS
	var i := mini(floori(x), _EASE_STEPS - 1)
	var f := x - i
	var a := _ease_table[i]
	var b := _ease_table[i + 1]
	return lerpf(a, b, f)


## The ground waypoints of a level flight between the two play views' spots,
## in flying order, in board space (only x and z count): the route drawn for it
## in the flight editor, which the drone follows as a smooth curve. Empty if
## none was drawn: it then finds its own way.
func flight_route(from: Dictionary, to: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	if routes and from.has("land") and to.has("land"):
		var book := routes.for_flight(aspect() < 1.0, from["land"], to["land"])
		for p in book.route(from["land"], to["land"]):
			out.append(Vector3(p.x, 0.0, p.y))
	return out


## A drawn route with stretches slowed down takes longer, and sped up less.
func _speed_stretch(from: Dictionary, to: Dictionary) -> float:
	var route := flight_route(from, to)
	if route.is_empty():
		return 1.0
	var last := M.pose_position(from["target"], from["distance"], from["pitch"])
	var places := PackedFloat32Array()
	var length := 0.0
	for p in route:
		length += Vector2(last.x, last.z).distance_to(Vector2(p.x, p.z))
		places.append(length)
		last = p
	var b := M.pose_position(to["target"], to["distance"], to["pitch"])
	length = maxf(length + Vector2(last.x, last.z).distance_to(Vector2(b.x, b.z)), 0.001)
	for i in places.size():
		places[i] /= length
	return XoriaFlightPath.time_share(places, flight_legs(from, to))


## The height and tilt set for each point of flight_route.
func flight_tweaks(from: Dictionary, to: Dictionary) -> PackedVector3Array:
	if from.has("land") and to.has("land"):
		return _flight_book(from, to).tweak(from["land"], to["land"])
	return PackedVector3Array()


## The speed and turning set for each stretch of flight_route.
func flight_legs(from: Dictionary, to: Dictionary) -> PackedVector3Array:
	if from.has("land") and to.has("land"):
		return _flight_book(from, to).leg(from["land"], to["land"])
	return PackedVector3Array()


## Where this flight's route is read on this screen (empty if not a flight
## between lands).
func _flight_book(from: Dictionary, to: Dictionary) -> XoriaFlightRoutes:
	if routes and from.has("land") and to.has("land"):
		return routes.for_flight(aspect() < 1.0, from["land"], to["land"])
	return XoriaFlightRoutes.new()


## A drawn route longer than the straight way takes longer, so the drone does
## not rush along it (at most LONGEST_ROUTE times as long).
const LONGEST_ROUTE := 2.5


func _route_stretch(from: Dictionary, to: Dictionary) -> float:
	var route := flight_route(from, to)
	if route.is_empty():
		return 1.0
	var a := M.pose_position(from["target"], from["distance"], from["pitch"])
	var b := M.pose_position(to["target"], to["distance"], to["pitch"])
	var last := Vector2(a.x, a.z)
	var length := 0.0
	for p in route:
		length += last.distance_to(Vector2(p.x, p.z))
		last = Vector2(p.x, p.z)
	length += last.distance_to(Vector2(b.x, b.z))
	var straight := maxf(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)), 1.0)
	return clampf(length / straight, 1.0, LONGEST_ROUTE)


func _fade_to(pose: Dictionary, sets_off := true) -> void:
	_end_flight_state()
	_flying = true
	_to = pose
	if sets_off:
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
	var pos := M.pose_position(target, distance, pitch, yaw)
	_lifted = 0.0
	camera.global_transform = Transform3D(board_xf.basis.orthonormalized() * M.pose_basis(pitch, yaw),
		board_xf * pos)
	# Keep near/far sensible if a headset build scales the board.
	camera.near = NEAR * s
	camera.far = 800.0 * s


## Fits the whole-world view to new room at the top or bottom. A flight on its
## way there carries on to the new view instead of cutting short.
func refit_world() -> void:
	if view != View.WORLD:
		return
	if _flying and not _skipping:
		_to = world_pose()
		_home_target = _to["target"]
		_home_distance = _to["distance"]
	else:
		_go(world_pose(), true)


## Reframes the current view, such as when a fold opens or closes.
func reframe() -> void:
	_on_resize()


func _on_resize() -> void:
	# Turned mid-glide to the title (a phone rotated, a window resized): the
	# glide carries on to the new screen's framing of the shot.
	if view == View.TITLE and _flying and _clear_ground and not _skipping:
		_to = title_pose()
		_home_target = _to["target"]
		_home_distance = _to["distance"]
		return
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
