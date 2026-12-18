extends GutTest
## The haze sits in the distance and leaves the board clear (art bible,
## "Keeping play readable"): from the play view and from high above, every
## corner of the board is nearer the camera than where the haze begins.

const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")

var env: Environment


func before_all() -> void:
	# Uncached: a world in another test moves the haze of the shared one.
	var scene := ResourceLoader.load("res://game/world/world.tscn", "",
		ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	var world := scene.instantiate()
	env = (world.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate()
	world.free()


func test_haze_grows_with_distance_not_from_the_camera() -> void:
	assert_true(env.fog_enabled, "the distance still fades into haze")
	assert_eq(env.fog_mode, Environment.FOG_MODE_DEPTH, "haze starts at a distance")
	assert_eq(env.fog_height_density, 0.0, "no low mist laid over the fields")
	assert_gt(env.fog_depth_end, env.fog_depth_begin)


func test_the_whole_board_is_nearer_than_the_haze() -> void:
	# Landscape and the tallest phone, with the same bands the rig keeps free.
	for aspect in [16.0 / 9.0, 4.0 / 3.0, 9.0 / 19.5]:
		var portrait: bool = aspect < 0.8
		var bottom := (196.0 if portrait else 104.0) / 720.0
		var top := (212.0 if portrait else 172.0) / 720.0
		var fit := M.fit_above_band(G.BOARD_SIZE, 50.0, aspect, 1.04, bottom, top, -60.0)
		var eye := M.pose_position(Vector3(0, 0, fit.y), fit.x, -60.0)
		var far := 0.0
		for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
			far = maxf(far, eye.distance_to(corner * G.HALF_BOARD))
		assert_lt(far, env.fog_depth_begin, "board clear at aspect %.2f (farthest corner %.1f m)" % [aspect, far])


func test_scene_haze_matches_the_world_constants() -> void:
	assert_eq(env.fog_depth_begin, XoriaWorld.HAZE_BEGIN)
	assert_eq(env.fog_depth_end, XoriaWorld.HAZE_END)


func test_a_far_camera_pushes_the_haze_out() -> void:
	# The play view stands nearer than this, so its haze is as set.
	assert_eq(XoriaWorld.haze_push(60.0), 0.0)
	assert_eq(XoriaWorld.haze_push(XoriaWorld.HAZE_FREE_DISTANCE), 0.0)
	# The title stands far back on a tall phone to fit the board's width: the
	# haze still begins past the island's far edge (29 m from the centre), on
	# a phone as on a wide screen.
	var wide := _title_eye_distance(16.0 / 9.0)
	var tall := _title_eye_distance(9.0 / 19.5)
	assert_lt(wide, XoriaWorld.HAZE_FREE_DISTANCE + 1.0, "wide title keeps the haze as set")
	var clear_wide := XoriaWorld.HAZE_BEGIN + XoriaWorld.haze_push(wide) - wide
	var clear_tall := XoriaWorld.HAZE_BEGIN + XoriaWorld.haze_push(tall) - tall
	assert_gt(clear_wide, 30.0, "wide title %.0f m back" % wide)
	assert_gt(clear_tall, 30.0, "tall title %.0f m back" % tall)


func _title_eye_distance(aspect: float) -> float:
	var widen := maxf(1.0, (16.0 / 9.0) / aspect)
	var rig: XoriaCameraRig = autofree(XoriaCameraRig.new())
	var phone := aspect < 0.8
	var zoom: float = rig.title_phone_zoom if phone else rig.title_zoom
	var eye := M.pose_position(XoriaCameraRig.TITLE_TARGET,
		XoriaCameraRig.TITLE_DISTANCE * widen * zoom, rig.title_phone_pitch if phone else rig.title_pitch)
	return eye.length()
