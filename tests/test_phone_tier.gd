extends GutTest
## A phone draws the 3D world lighter: fewer cloud steps, no MSAA, and a
## render scale that keeps the picture under a pixel budget.

const T = preload("res://game/world/phone_tier.gd")


func test_small_screens_are_drawn_at_full_scale() -> void:
	assert_eq(T.scale_for(Vector2i(1280, 720)), 1.0)
	assert_eq(T.scale_for(Vector2i(750, 1334)), 1.0)


func test_retina_phones_drop_under_the_pixel_budget() -> void:
	for win in [Vector2i(1170, 2532), Vector2i(1290, 2796), Vector2i(1320, 2868)]:
		var s: float = T.scale_for(win)
		assert_lt(s, 1.0, "scaled down at %s" % win)
		assert_lte(win.x * s * win.y * s, T.MAX_3D_PIXELS * 1.01, "fits the budget at %s" % win)
		assert_gte(s, T.MIN_SCALE)


func test_scale_never_below_the_floor() -> void:
	assert_eq(T.scale_for(Vector2i(8000, 8000)), T.MIN_SCALE)


func test_a_phone_is_held_to_30_fps() -> void:
	assert_eq(T.frame_cap(false, true), 30)
	assert_eq(T.frame_cap(true, true), 30)
	assert_eq(T.frame_cap(true, false), 30, "battery saver on a desktop")
	assert_eq(T.frame_cap(false, false), 0, "a desktop is not capped")


func test_an_iphone_on_metal_upscales_with_metalfx() -> void:
	assert_eq(T.mode_for(0.7, "mobile", true), Viewport.SCALING_3D_MODE_METALFX_SPATIAL)
	assert_eq(T.mode_for(0.7, "forward_plus", true), Viewport.SCALING_3D_MODE_METALFX_SPATIAL)


func test_forward_plus_without_metalfx_upscales_with_fsr_1() -> void:
	assert_eq(T.mode_for(0.7, "forward_plus", false), Viewport.SCALING_3D_MODE_FSR)


func test_renderers_without_an_upscaler_stay_bilinear() -> void:
	# Godot 4.8 runs FSR 1 only in Forward+, and nothing but bilinear in the
	# web build, so these would only fall back with a warning.
	assert_eq(T.mode_for(0.7, "mobile", false), Viewport.SCALING_3D_MODE_BILINEAR, "Android")
	assert_eq(T.mode_for(0.7, "gl_compatibility", false), Viewport.SCALING_3D_MODE_BILINEAR, "web")
	assert_eq(T.mode_for(0.7, "gl_compatibility", true), Viewport.SCALING_3D_MODE_BILINEAR, "web on an iPhone")


func test_no_upscaler_at_full_scale() -> void:
	assert_eq(T.mode_for(1.0, "mobile", true), Viewport.SCALING_3D_MODE_BILINEAR)
	assert_eq(T.mode_for(1.0, "forward_plus", false), Viewport.SCALING_3D_MODE_BILINEAR)


func test_never_a_temporal_upscaler() -> void:
	for method in ["mobile", "forward_plus", "gl_compatibility"]:
		for metalfx in [true, false]:
			var m: int = T.mode_for(0.5, method, metalfx)
			assert_ne(m, Viewport.SCALING_3D_MODE_FSR2, "%s %s" % [method, metalfx])
			assert_ne(m, Viewport.SCALING_3D_MODE_METALFX_TEMPORAL, "%s %s" % [method, metalfx])


func test_metalfx_is_not_claimed_where_there_is_no_metal() -> void:
	# The test runner has no Metal GPU (headless here, Linux in CI).
	assert_false(T.has_metalfx())


func test_compiles_in_the_web_build_without_rendering_device() -> void:
	# The web export has no RenderingDevice class; a script that names it
	# fails to compile there and takes main.gd down with it.
	var src := FileAccess.get_file_as_string("res://game/world/phone_tier.gd")
	var code := "\n".join(Array(src.split("\n")).filter(
		func(l: String) -> bool: return not l.strip_edges().begins_with("#")))
	assert_false(code.contains("RenderingDevice."), "no static RenderingDevice member")
	assert_false(code.contains("get_rendering_device()"), "no direct RenderingServer call")


func test_a_very_sharp_computer_screen_takes_half_the_edge_smoothing() -> void:
	var full := Viewport.MSAA_4X
	assert_eq(T.desktop_msaa(Vector2i(1920, 1080), full), full)
	assert_eq(T.desktop_msaa(Vector2i(2560, 1440), full), full)
	assert_eq(T.desktop_msaa(Vector2i(3024, 1964), full), Viewport.MSAA_2X, "a MacBook Pro")
	assert_eq(T.desktop_msaa(Vector2i(3840, 2160), full), Viewport.MSAA_2X, "4K")
	assert_eq(T.desktop_msaa(Vector2i(3840, 2160), Viewport.MSAA_DISABLED), Viewport.MSAA_DISABLED,
		"never more than asked for")


func test_a_desktop_keeps_its_full_detail() -> void:
	var vp := SubViewport.new()
	add_child_autofree(vp)
	T.apply(vp)
	assert_eq(vp.mesh_lod_threshold, 1.0, "this machine is no phone")


func test_a_computer_draws_about_60_frames_on_a_fast_screen() -> void:
	for want: Array in [[60.0, 0], [75.0, 0], [59.94, 0], [120.0, 60], [144.0, 72], [165.0, 55], [240.0, 60], [-1.0, 0]]:
		assert_eq(T.computer_cap(want[0]), want[1], "%.0f Hz" % want[0])


func test_a_computer_draws_no_more_than_a_1440p_screen() -> void:
	var most := T.MAX_COMPUTER_PIXELS
	assert_eq(T.scale_for(Vector2i(1920, 1080), most), 1.0)
	assert_eq(T.scale_for(Vector2i(2560, 1440), most), 1.0)
	assert_almost_eq(T.scale_for(Vector2i(3600, 2260), most), 0.674, 0.001, "a MacBook Pro in full screen")
	assert_almost_eq(T.scale_for(Vector2i(3840, 2160), most), 0.668, 0.001, "4K")
