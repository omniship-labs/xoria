extends GutTest
## A device that can't keep up draws a lighter picture (ease.gd, issue #71).

const PATH := "user://test_ease.cfg"

var ease_: XoriaEase


func before_each() -> void:
	ease_ = XoriaEase.new()
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func after_each() -> void:
	XoriaPhoneTier.eased = 0
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


## Plays for some seconds on a device whose frame takes this long, in
## milliseconds, at each step. The screen shows a frame only on its own beat.
func _play(needs_ms: Array, seconds: float, rate := 60, beat := 1.0 / 60.0) -> void:
	var left := seconds
	while left > 0.0:
		var frame := maxf(1.0 / rate, ceilf(needs_ms[ease_.step] / 1000.0 / beat - 0.001) * beat)
		ease_.add_frame(frame, rate)
		left -= frame


func test_a_device_that_keeps_up_draws_everything() -> void:
	_play([12, 12, 12, 12, 12], 120.0)
	assert_eq(ease_.step, 0)
	_play([28, 28, 28, 28, 28], 120.0, 30)
	assert_eq(ease_.step, 0, "a phone at 30")


func test_it_goes_down_only_as_far_as_it_needs() -> void:
	_play([40, 30, 15, 10, 8], 60.0)
	assert_eq(ease_.step, 2)


func test_a_cheap_phone_ends_up_at_30() -> void:
	_play([70, 55, 45, 32, 25], 60.0, 30)
	assert_eq(ease_.step, 3)


func test_it_is_there_within_half_a_minute() -> void:
	_play([90, 70, 50, 30, 15], 30.0)
	assert_eq(ease_.step, 4)


func test_a_few_long_frames_change_nothing() -> void:
	for i in 60:
		_play([10, 10, 10, 10, 10], 0.9)
		ease_.add_frame(0.2, 60)
	assert_eq(ease_.step, 0, "pauses")
	for i in 50:
		ease_.add_frame(5.0, 60)
	assert_eq(ease_.step, 0, "away from the game")


func test_a_short_slow_spell_changes_nothing() -> void:
	_play([10, 10, 10, 10, 10], 6.0)
	for i in 10:
		_play([40, 40, 40, 40, 40], 1.4)
		_play([10, 10, 10, 10, 10], 6.0)
	assert_eq(ease_.step, 0)


func test_the_picture_comes_back_when_it_was_not_the_cause() -> void:
	_play([33, 33, 33, 33, 33], 60.0)
	assert_eq(ease_.step, 0, "a browser that holds frames back")
	_play([33, 33, 33, 33, 33], 60.0)
	assert_eq(ease_.step, 0, "and it is left alone from then on")


func test_a_device_slow_even_at_the_last_step_stays_there() -> void:
	_play([120, 100, 80, 60, 50], 90.0)
	assert_eq(ease_.step, XoriaEase.LAST)


func test_rest_starts_watching_anew() -> void:
	_play([40, 40, 40, 40, 40], XoriaEase.SETTLE + XoriaEase.LOOK + 0.5)
	ease_.rest()
	_play([40, 40, 40, 40, 40], XoriaEase.LOOK + 0.5)
	assert_eq(ease_.step, 0)


func test_the_step_is_kept_and_another_day_tries_one_up() -> void:
	ease_.today = func() -> String: return "2026-12-28"
	ease_.load_from(PATH)
	assert_eq(ease_.step, 0, "nothing kept yet")
	_play([90, 70, 50, 15, 10], 60.0)
	assert_eq(ease_.step, 3)
	var again := XoriaEase.new()
	again.today = ease_.today
	again.load_from(PATH)
	assert_eq(again.step, 3, "the same day")
	for i in 2:
		again = XoriaEase.new()
		again.today = func() -> String: return "2026-12-29"
		again.load_from(PATH)
		assert_eq(again.step, 2, "one up, once a day")


func test_a_broken_file_draws_everything() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("[ease]\nstep=\"lots\"\n")
	f.close()
	ease_.load_from(PATH)
	assert_eq(ease_.step, 0)


func test_each_step_draws_no_more_than_the_one_before() -> void:
	for phone: bool in [true, false]:
		assert_true(XoriaEase.look(0, phone).values().all(func(v: Variant) -> bool:
			return typeof(v) != TYPE_BOOL or v), "all of it at first")
		for s in XoriaEase.LAST:
			var a := XoriaEase.look(s, phone)
			var b := XoriaEase.look(s + 1, phone)
			assert_lt(b.pixels, a.pixels, "fewer pixels at step %d" % (s + 1))
			for k: String in ["mist", "glow", "near_detail", "shadows", "shade", "crowd"]:
				assert_false(b[k] and not a[k], "%s stays gone at step %d" % [k, s + 1])


func test_eased_pixels_may_go_below_the_usual_least() -> void:
	var window := Vector2i(1080, 2400)
	assert_almost_eq(XoriaPhoneTier.scale_for(window), sqrt(1_300_000.0 / 2_592_000.0), 0.001)
	assert_almost_eq(XoriaPhoneTier.scale_for(window, 400_000), sqrt(400_000.0 / 2_592_000.0), 0.001)
	assert_eq(XoriaPhoneTier.scale_for(Vector2i(8000, 8000), 400_000), XoriaPhoneTier.MIN_SCALE_EASED)


func test_the_game_leaves_the_parts_out_and_puts_them_back() -> void:
	var m = load("res://game/main.tscn").instantiate()
	m.settings_path = "user://test_ease_main.cfg"
	m.ask_name = false
	m.ask_rules = false
	add_child_autofree(m)
	await wait_process_frames(2)
	var sun := m.world.get_node("Sun") as DirectionalLight3D
	var shades: Array = m.world.lands.find_children("*", "Decal", true, false)
	assert_gt(shades.size(), 0)
	var full := [m.world.atmosphere.visible, sun.shadow_enabled, m.effects.glow, m.get_viewport().scaling_3d_scale]
	assert_eq(full.slice(0, 3), [true, true, true])
	m.easing.step = XoriaEase.LAST
	m.apply_ease()
	assert_false(m.world.atmosphere.visible)
	assert_false(sun.shadow_enabled)
	assert_false(m.effects.glow)
	assert_false(shades.any(func(d: Decal) -> bool: return d.visible))
	assert_eq(m.get_viewport().msaa_3d, Viewport.MSAA_DISABLED)
	m.world.fade_shadows(0.5)
	assert_false(sun.shadow_enabled, "a camera on the move brings none back")
	m.easing.step = 0
	m.apply_ease()
	m.world.fade_shadows(1.0)
	assert_eq([m.world.atmosphere.visible, sun.shadow_enabled, m.effects.glow,
		m.get_viewport().scaling_3d_scale], full)
	assert_true(shades.all(func(d: Decal) -> bool: return d.visible))
