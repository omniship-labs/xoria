extends GutTest
## Camera rig maths (issue #14).

const G = preload("res://game/world/board_geometry.gd")
const M = preload("res://game/camera/camera_math.gd")


func test_a_land_fits_on_screen_in_landscape_and_portrait() -> void:
	for aspect in [16.0 / 9.0, 4.0 / 3.0, 1.0, 9.0 / 19.5]:
		var d := M.distance_to_fit(G.LAND_SIZE, 50.0, aspect)
		var half := M.visible_half_extent(d, 50.0, aspect)
		assert_true(half.x >= G.LAND_SIZE * 0.5, "width fits at aspect %f" % aspect)
		assert_true(half.y >= G.LAND_SIZE * 0.5, "height fits at aspect %f" % aspect)


func test_portrait_needs_a_higher_camera() -> void:
	var wide := M.distance_to_fit(G.LAND_SIZE, 50.0, 16.0 / 9.0)
	var tall := M.distance_to_fit(G.LAND_SIZE, 50.0, 9.0 / 19.5)
	assert_gt(tall, wide)


func test_straight_down_pose() -> void:
	var p := M.pose_position(Vector3(12, 0, -12), 30.0, -90.0)
	assert_almost_eq(p, Vector3(12, 30, -12), Vector3.ONE * 0.001)
	var b := M.pose_basis(-90.0)
	assert_almost_eq(-b.z, Vector3.DOWN, Vector3.ONE * 0.001, "looks straight down")
	assert_almost_eq(b.y, Vector3(0, 0, -1), Vector3.ONE * 0.001, "north at the top")


func test_slanted_pose_looks_at_the_target() -> void:
	var t := Vector3(3, 0, 4)
	var p := M.pose_position(t, 20.0, -50.0)
	var forward := -M.pose_basis(-50.0).z
	assert_almost_eq((t - p).normalized(), forward, Vector3.ONE * 0.001)


func test_a_land_sits_between_the_top_and_bottom_bands() -> void:
	for aspect in [16.0 / 9.0, 16.0 / 10.0, 4.0 / 3.0]:
		for bands in [[0.12, 0.19], [0.26, 0.24], [0.0, 0.19]]:
			var share: float = bands[0]
			var top: float = bands[1]
			var fit := M.fit_above_band(G.LAND_SIZE, 50.0, aspect, 1.0, share, top)
			var half := M.visible_half_extent(fit.x, 50.0, aspect)
			var north_edge := -G.LAND_SIZE * 0.5 - fit.y
			var south_edge := G.LAND_SIZE * 0.5 - fit.y
			var msg := "aspect %f bands %s" % [aspect, str(bands)]
			assert_true(half.x >= G.LAND_SIZE * 0.5 - 0.001, "width fits " + msg)
			assert_true(north_edge >= -half.y * (1.0 - 2.0 * top) - 0.001, "clear of the top " + msg)
			assert_true(south_edge <= half.y * (1.0 - 2.0 * share) + 0.001, "clear of the bottom " + msg)


func test_a_land_sits_above_the_controls_band() -> void:
	for aspect in [16.0 / 9.0, 4.0 / 3.0, 9.0 / 19.5]:
		for share in [0.0, 0.15, 0.22]:
			var fit := M.fit_above_band(G.LAND_SIZE, 50.0, aspect, 1.0, share)
			var half := M.visible_half_extent(fit.x, 50.0, aspect)
			# The camera looks fit.y south of the land's centre (+z is south,
			# the bottom of the screen).
			var north_edge := -G.LAND_SIZE * 0.5 - fit.y
			var south_edge := G.LAND_SIZE * 0.5 - fit.y
			assert_true(half.x >= G.LAND_SIZE * 0.5 - 0.001, "width fits")
			assert_true(north_edge >= -half.y - 0.001, "top on screen")
			assert_true(south_edge <= half.y * (1.0 - 2.0 * share) + 0.001,
				"bottom clear of the band at aspect %f share %f" % [aspect, share])


## The play view is slanted: all four corners of a land must still sit on
## screen, between the control bands.
func test_a_slanted_land_sits_between_the_bands() -> void:
	var tv := tan(deg_to_rad(50.0) * 0.5)
	for aspect in [16.0 / 9.0, 4.0 / 3.0, 9.0 / 19.5]:
		for bands in [[0.14, 0.24], [0.2, 0.25]]:
			var fit := M.fit_above_band(G.LAND_SIZE, 50.0, aspect, 1.0, bands[0], bands[1], -60.0)
			var target := Vector3(0, 0, fit.y)
			var camera := Transform3D(M.pose_basis(-60.0), M.pose_position(target, fit.x, -60.0))
			for x in [-6.0, 6.0]:
				for z in [-6.0, 6.0]:
					var p := camera.affine_inverse() * Vector3(x, 0, z)
					var across: float = p.x / (-p.z * tv * aspect)
					var up: float = p.y / (-p.z * tv)
					var msg := "aspect %f bands %s corner %s" % [aspect, str(bands), str(Vector2(x, z))]
					assert_true(absf(across) <= 1.001, "on screen sideways " + msg)
					assert_true(up <= 1.0 - 2.0 * bands[1] + 0.001, "clear of the top " + msg)
					assert_true(up >= -(1.0 - 2.0 * bands[0]) - 0.001, "clear of the bottom " + msg)
