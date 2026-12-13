class_name XoriaCameraRig
extends Node3D
## The camera rig (issue #14): a target, a distance and a pitch, and the views
## the game asks for. The game never moves the camera itself: GameSession says
## the turn changed, and the play view asks the rig for a view.
##
## Views: play (straight down on one land) and world (the whole board from
## high above). The player can pan and zoom within limits that keep the board
## on screen, and recentre.

signal arrived

const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")

enum View { PLAY, WORLD, FREE }

@export var world: XoriaWorld
@export var vfov := 50.0
## Gap below the land, as a share of the screen height, kept free for the
## controls in phone portrait (UX spec, Layout).
@export var portrait_bottom_share := 0.22
## In landscape and on desktop the controls bar along the bottom edge is about
## this tall (UI pixels); the land and the world sit above it, never under it.
@export var landscape_controls_px := 110.0

@onready var camera: Camera3D = $Camera3D

var view: View = View.WORLD
var land := -1
## The pose: what the camera looks at (board space), how far, how pitched.
var target := Vector3.ZERO
var distance := 60.0
var pitch := -90.0

## The pose the last view asked for, for recentre.
var _home_target := Vector3.ZERO
var _home_distance := 60.0


func _ready() -> void:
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
	if aspect() < 0.8:
		return portrait_bottom_share
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 720.0
	return clampf(landscape_controls_px / maxf(h, 1.0), 0.0, 0.3)


## The pose that looks straight down on a square of the board, centred in the
## space above the controls.
func _fit_pose(center: Vector3, side: float, margin: float) -> Dictionary:
	var fit := M.fit_above_band(side, vfov, aspect(), margin, bottom_share())
	return {"target": center + Vector3(0, 0, fit.y), "distance": fit.x, "pitch": -90.0}


## The pose that looks straight down on one land.
func land_pose(l: int) -> Dictionary:
	return _fit_pose(G.land_center(l), G.LAND_SIZE, 1.06)


## The pose that shows the whole world: the board from high above.
func world_pose() -> Dictionary:
	return _fit_pose(Vector3.ZERO, G.BOARD_SIZE, 1.04)


func view_land(l: int, instant: bool = true) -> void:
	view = View.PLAY
	land = l
	_go(land_pose(l), instant)


func view_world(instant: bool = true) -> void:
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


func _go(pose: Dictionary, _instant: bool) -> void:
	_home_target = pose["target"]
	_home_distance = pose["distance"]
	set_pose(pose)
	arrived.emit()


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


func _on_resize() -> void:
	match view:
		View.PLAY:
			_go(land_pose(land), true)
		View.WORLD:
			_go(world_pose(), true)


# --- Moving the camera yourself ----------------------------------------------

## Pans by a screen drag in pixels, within limits that keep the board on screen.
func pan_pixels(relative: Vector2) -> void:
	var h := get_viewport().get_visible_rect().size.y
	var metres_per_px := 2.0 * distance * tan(deg_to_rad(vfov) * 0.5) / maxf(h, 1.0)
	target.x -= relative.x * metres_per_px
	target.z -= relative.y * metres_per_px
	_clamp_free()
	_apply()


func zoom_steps(steps: float) -> void:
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
