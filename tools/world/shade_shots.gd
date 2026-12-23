extends SceneTree
## Pictures of the lands from the play camera, each taken twice in a row,
## without and with the baked shade (XoriaLandShade), to compare them. Draws
## with the renderer it's started with, so start it with the web build's one,
## and on a display (xvfb-run on Linux):
##   xvfb-run -a godot --rendering-method gl_compatibility --path . \
##     -s tools/world/shade_shots.gd -- out=/tmp/shots [shadows=off] [night] [strength=0.7]
## shadows=off draws no sun shadows, as phones in a browser do. Writes
## land0-plain.png, land0-shade.png and so on for the nine lands, and
## board-plain.png and board-shade.png for the whole board.

const W := preload("res://game/world/world.tscn")
const M := preload("res://game/camera/camera_math.gd")
const G := preload("res://game/world/board_geometry.gd")

var _out := "user://shade_shots"
var _shadows := true
var _night := false
var _strength := -1.0
var _world: XoriaWorld
var _camera: Camera3D
var _decals: Array[Node] = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			_out = arg.substr(4)
		elif arg == "shadows=off":
			_shadows = false
		elif arg == "night":
			_night = true
		elif arg.begins_with("strength="):
			_strength = float(arg.substr(9))
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	_world = W.instantiate() as XoriaWorld
	_world.night = _night
	_world.sun_shadows = _shadows
	root.add_child(_world)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	root.add_child(_camera)
	_camera.make_current()
	_shoot.call_deferred()


func _shoot() -> void:
	_decals = _world.find_children("Shade*", "Decal", true, false)
	if _strength >= 0.0:
		for d in _decals:
			(d as Decal).modulate.a = _strength
	var aspect := 1280.0 / 720.0
	for land in 10:
		var whole := land == 9
		var target := Vector3.ZERO if whole else G.land_center(land)
		var side := G.BOARD_SIZE if whole else G.LAND_SIZE
		var pitch := -60.0 if whole else -30.0
		var distance := M.distance_to_fit(side, 50.0, aspect)
		_camera.global_position = M.pose_position(target, distance, pitch)
		_camera.global_basis = M.pose_basis(pitch)
		var stem := "board" if whole else "land%d" % land
		for shaded in [false, true]:
			for d in _decals:
				(d as Decal).visible = shaded
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := _out.path_join("%s-%s.png" % [stem, "shade" if shaded else "plain"])
			root.get_texture().get_image().save_png(path)
			print("wrote ", path)
	quit(0)
