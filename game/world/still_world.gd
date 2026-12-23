class_name XoriaStillWorld
extends CanvasLayer
## Holds the world still behind a menu on a phone (issue #71). A menu's dimmed
## screen hardly shows the world, yet drawing it takes nearly the whole frame,
## so the menu's own small movements stuttered. While a menu is open the world
## is drawn once, into a picture that stands in for it, and the menu has the
## phone to itself at 60 frames a second.
##
## The picture is taken through a copy of the camera once the launch screen has
## gone, and taken again when the light changes. A camera flight goes on behind
## it, unseen. Closing the menu brings the world back in the same frame.

## Frames a second while the world is held.
const MENU_FPS := 60
## Frames to wait after the window changes, for the camera to be set for it.
const SETTLE_FRAMES := 3
## Frames to wait after a change of light: the engine redraws the sky's
## reflections over the seven that follow.
const LIGHT_FRAMES := 9

## The world was held or let go: the frame cap follows.
signal changed

## Phones only: a computer draws both at full speed. Tests set it.
var enabled := XoriaPhoneTier.is_phone()
## A menu covers the world. The picture is taken as soon as it can be, and
## goes at once when the menu does.
var covered := false:
	set(v):
		covered = v
		if not covered:
			let_go()
## Whether the world may be held now (main.gd: not at launch).
var may_hold: Callable = func() -> bool: return true
## Nodes with nothing to do while nobody sees them (the villagers).
var resting: Array[Node] = []
## True while the picture stands in for the world.
var holding := false
var _modes: Array = []
var _wait := 0
var _shot: SubViewport
var _camera: Camera3D
var _picture: TextureRect


func _init() -> void:
	name = "StillWorld"
	layer = -1  # over the world, under every screen
	visible = false
	_shot = SubViewport.new()
	_shot.size = Vector2i(2, 2)
	_shot.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_shot)
	_camera = Camera3D.new()
	_shot.add_child(_camera)
	_picture = TextureRect.new()
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture = _shot.get_texture()
	add_child(_picture)


func _ready() -> void:
	get_viewport().size_changed.connect(wait.bind(SETTLE_FRAMES))


func _process(_delta: float) -> void:
	if _wait > 0:
		_wait -= 1
	elif enabled and covered and not holding and may_hold.call():
		_hold()


## Shows the living world again for this many frames, then holds it anew.
func wait(frames: int) -> void:
	let_go()
	_wait = maxi(_wait, frames)


func _hold() -> void:
	if get_viewport().get_camera_3d() == null:
		return
	holding = true
	_take()
	visible = true
	get_viewport().disable_3d = true
	_modes = resting.map(func(n: Node) -> int: return n.process_mode)
	for n in resting:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	changed.emit()


func let_go() -> void:
	if not holding:
		return
	holding = false
	visible = false
	get_viewport().disable_3d = false
	for i in resting.size():
		resting[i].process_mode = _modes[i]
	_shot.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_shot.size = Vector2i(2, 2)  # gives its memory back
	changed.emit()


## Draws the world once, as the window's own camera sees it.
func _take() -> void:
	var vp := get_viewport()
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	for what in ["projection", "fov", "size", "near", "far", "keep_aspect", "h_offset", "v_offset",
			"frustum_offset", "cull_mask", "environment", "attributes"]:
		_camera.set(what, cam.get(what))
	_camera.global_transform = cam.global_transform
	_camera.current = true
	_shot.size = Vector2i(vp.get_visible_rect().size * vp.get_screen_transform().get_scale())
	_shot.msaa_3d = vp.msaa_3d
	_shot.screen_space_aa = vp.screen_space_aa
	_shot.use_debanding = vp.use_debanding
	_shot.mesh_lod_threshold = vp.mesh_lod_threshold
	# Behind the wash a plain stretch is enough, and needs no upscaler set up.
	_shot.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_shot.scaling_3d_scale = vp.scaling_3d_scale
	_shot.render_target_update_mode = SubViewport.UPDATE_ONCE
