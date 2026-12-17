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


func test_clouds_take_fewer_steps_on_a_phone() -> void:
	assert_lt(T.CLOUD_STEPS, 48)


func test_the_cloud_sea_stays_on_a_desktop() -> void:
	var clouds := XoriaSkyClouds.new()
	assert_true(clouds.mat.get_shader_parameter("sea"), "only phones drop the sea")
	assert_false(clouds.mat.get_shader_parameter("lite"))
	clouds.free()


func test_a_phone_is_held_to_30_fps() -> void:
	assert_eq(T.frame_cap(false, true), 30)
	assert_eq(T.frame_cap(true, true), 30)
	assert_eq(T.frame_cap(true, false), 30, "battery saver on a desktop")
	assert_eq(T.frame_cap(false, false), 0, "a desktop is not capped")
