extends GutTest
## Whole-picture effects: glow and a colour grade where each renderer draws
## them, depth of field in photo mode on Forward+ and Mobile, lighter on a
## phone and with battery saver, none in a headset.

const P = preload("res://game/world/post_effects.gd")
const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_post_effects.cfg"


func after_each() -> void:
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_every_renderer_glows_and_grades() -> void:
	for r in [P.Renderer.FORWARD_PLUS, P.Renderer.MOBILE, P.Renderer.COMPATIBILITY]:
		var s := P.settings_for(r, false, false)
		assert_true(s.glow, "glow on renderer %d" % r)
		assert_true(s.grade, "grade on renderer %d" % r)


func test_depth_of_field_only_where_the_renderer_draws_it() -> void:
	assert_true(P.settings_for(P.Renderer.FORWARD_PLUS, false, false).photo_dof)
	assert_true(P.settings_for(P.Renderer.MOBILE, true, false).photo_dof)
	assert_false(P.settings_for(P.Renderer.COMPATIBILITY, false, false).photo_dof,
		"Compatibility has no depth of field")


func test_battery_saver_drops_the_glow_and_keeps_the_grade() -> void:
	var s := P.settings_for(P.Renderer.MOBILE, true, true)
	assert_false(s.glow)
	assert_true(s.grade)


func test_a_headset_gets_no_effects_yet() -> void:
	var s := P.settings_for(P.Renderer.MOBILE, false, false, true)
	assert_false(s.glow)
	assert_false(s.grade)
	assert_false(s.photo_dof)


func test_a_phone_glows_on_fewer_levels() -> void:
	var desk: Array = P.settings_for(P.Renderer.FORWARD_PLUS, false, false).glow_levels
	var phone: Array = P.settings_for(P.Renderer.MOBILE, true, false).glow_levels
	assert_lt(_highest_level(phone), _highest_level(desk), "each level costs the ones below it")
	assert_lte(phone.reduce(func(a, b): return a + b, 0.0), desk.reduce(func(a, b): return a + b, 0.0))


func test_only_bright_light_glows() -> void:
	# The board stays crisp: lit ground and marks sit under the threshold.
	for r in [P.Renderer.FORWARD_PLUS, P.Renderer.MOBILE, P.Renderer.COMPATIBILITY]:
		var s := P.settings_for(r, false, false)
		assert_gte(s.glow_threshold, 0.85)
		assert_lte(s.glow_bloom, 0.1, "bloom is a whisper, not a fog")


func test_apply_sets_the_environment() -> void:
	var env := Environment.new()
	P.apply(env, P.settings_for(P.Renderer.FORWARD_PLUS, false, false))
	assert_true(env.glow_enabled)
	assert_eq(env.glow_blend_mode, Environment.GLOW_BLEND_MODE_SCREEN)
	assert_true(env.adjustment_enabled)
	assert_almost_eq(env.adjustment_saturation, P.APP_SATURATION, 0.001)
	assert_eq(env.glow_bloom, 0.0, "no veil over the whole picture")
	assert_not_null(env.adjustment_color_correction)
	# Applying again with battery saver switches the glow back off.
	P.apply(env, P.settings_for(P.Renderer.FORWARD_PLUS, false, true))
	assert_false(env.glow_enabled)
	assert_true(env.adjustment_enabled)


func test_the_grade_cools_shadows_and_warms_highlights() -> void:
	var g := P.grade_ramp().gradient
	var dark := g.sample(0.0)
	var light := g.sample(1.0)
	assert_gt(dark.b, dark.r, "shadows lean blue")
	assert_gt(dark.get_luminance(), 0.0, "blacks are lifted a touch")
	assert_gt(light.r, light.b, "highlights lean warm")
	assert_lt(light.b, 1.0, "white becomes cream")
	var mid := g.sample(0.5)
	assert_almost_eq(mid.get_luminance(), 0.5, 0.03, "midtones keep their brightness")


func test_the_grade_stays_light() -> void:
	# A stronger grade turned the play view grey: the lands keep their colour.
	assert_gte(P.SATURATION, 0.9)
	assert_gte(P.CONTRAST, 0.98)
	# The apps' sky fill softens colour, so theirs is lifted, but not garish.
	assert_between(P.APP_SATURATION, 1.0, 1.15)
	assert_between(P.APP_CONTRAST, 1.0, 1.1)
	var g := P.grade_ramp().gradient
	assert_lt(g.sample(0.0).get_luminance(), 0.03, "shadows stay dark")
	assert_gt(g.sample(1.0).get_luminance(), 0.97, "light stays bright")


func test_focus_meets_the_ground() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	# 10 m up, looking 45 degrees down: the ground is about 14.1 m away.
	var d := P.focus_distance(Vector3(0, 10, 0), Vector3(0, -1, -1), flat)
	assert_almost_eq(d, 10.0 * sqrt(2.0), P.FOCUS_STEP)
	# A hill in the way is found first.
	var hill := func(_x: float, z: float) -> float: return 8.0 if z < -3.0 else 0.0
	assert_lt(P.focus_distance(Vector3(0, 10, 0), Vector3(0, -1, -1), hill), 6.0)


func test_looking_at_the_sky_focuses_far() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	assert_eq(P.focus_distance(Vector3(0, 10, 0), Vector3(0, 0.2, -1), flat), P.FOCUS_FAR)
	assert_eq(P.focus_distance(Vector3(0, 10, 0), Vector3.ZERO, flat), P.FOCUS_FAR)


func test_the_focus_is_sharp_and_the_rest_softens() -> void:
	for focus in [2.0, 15.0, 80.0]:
		var a := P.photo_attributes(focus)
		assert_true(a.dof_blur_far_enabled)
		assert_gt(a.dof_blur_far_distance, focus, "sharp at the focus (%.0f m)" % focus)
		if a.dof_blur_near_enabled:
			assert_lt(a.dof_blur_near_distance, focus, "sharp at the focus (%.0f m)" % focus)
		assert_almost_eq(a.dof_blur_amount, P.BLUR, 0.001)
	assert_lte(P.BLUR, 0.15, "soft blur, so the land still reads")
	assert_false(P.photo_attributes(1.5).dof_blur_near_enabled, "nothing in front to blur up close")


func test_photo_mode_focuses_and_lets_go() -> void:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	add_child_autofree(main)
	await wait_process_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false
	main.open_explore()
	main.effects.photo_dof = true
	main.open_photo_mode()
	await wait_process_frames(2)
	assert_true(main.is_photo_mode())
	var a := main.rig.camera.attributes as CameraAttributesPractical
	assert_not_null(a, "photo mode blurs what is out of focus")
	if a:
		assert_true(a.dof_blur_far_enabled)
	main.close_photo_mode()
	await wait_process_frames(2)
	assert_null(main.rig.camera.attributes, "the play view is sharp all over again")
	# Without depth of field (the web), photo mode stays sharp.
	main.effects.photo_dof = false
	main.open_photo_mode()
	await wait_process_frames(2)
	assert_null(main.rig.camera.attributes)


func test_the_world_gets_the_effects() -> void:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	add_child_autofree(main)
	await wait_process_frames(2)
	var env: Environment = (main.world.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_true(env.adjustment_enabled, "graded")
	assert_eq(env.glow_enabled, main.effects.glow)


static func _highest_level(levels: Array) -> int:
	var top := -1
	for i in levels.size():
		if levels[i] > 0.0:
			top = i
	return top
