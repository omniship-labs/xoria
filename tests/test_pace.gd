extends GutTest
## A phone app finds the frame rate it can hold (pace.gd, issue #71).


## Runs a phone that needs this many milliseconds a frame for some seconds.
## The screen shows a frame only on its own beat.
func _run(pace: XoriaPace, needs_ms: float, seconds: float, refresh := 120.0) -> void:
	var left := seconds
	while left > 0.0:
		var beat := 1.0 / refresh
		var frame := maxf(1.0 / pace.rate, ceilf(needs_ms / 1000.0 / beat - 0.001) * beat)
		pace.add_frame(frame)
		left -= frame


func test_only_rates_the_screen_divides_into() -> void:
	assert_eq(XoriaPace.new(120.0).rates, [30, 40, 60, 120] as Array[int])
	assert_eq(XoriaPace.new(60.0).rates, [30, 60] as Array[int], "as in Low Power Mode")
	assert_eq(XoriaPace.new(90.0).rates, [30, 45, 90] as Array[int])
	assert_eq(XoriaPace.new(-1.0).rates, [30, 60] as Array[int], "a screen that does not say")


func test_the_screen_holds_its_own_rate() -> void:
	var pace := XoriaPace.new(120.0)
	assert_eq(pace.cap(), 60)
	pace.rate = 120
	assert_eq(pace.cap(), 0)


func test_it_climbs_to_what_the_phone_holds() -> void:
	for want: Array in [[5.0, 120], [14.0, 60], [22.0, 40], [31.0, 30]]:
		var pace := XoriaPace.new(120.0)
		assert_eq(pace.rate, 60, "where it starts")
		_run(pace, want[0], 14.0)
		assert_eq(pace.rate, want[1], "%.0f ms a frame" % want[0])


func test_a_fast_phone_is_there_within_two_seconds() -> void:
	var pace := XoriaPace.new(120.0)
	_run(pace, 5.0, 2.0)
	assert_eq(pace.rate, 120)


func test_a_slow_phone_is_down_within_two_seconds() -> void:
	var pace := XoriaPace.new(120.0)
	_run(pace, 31.0, 2.0)
	assert_eq(pace.rate, 30)
	assert_eq(XoriaPace.new(90.0).rate, 45, "the nearest below 60")


func test_a_rate_that_fails_is_tried_less_and_less() -> void:
	var pace := XoriaPace.new(120.0)
	var tries := 0
	for i in 240 * 4:
		var before := pace.rate
		_run(pace, 22.0, 0.25)
		tries += 1 if before != 60 and pace.rate == 60 else 0
	assert_between(tries, 3, 6)


func test_a_hot_phone_steps_down_and_comes_back() -> void:
	var pace := XoriaPace.new(120.0)
	_run(pace, 14.0, 14.0)
	_run(pace, 24.0, 3.0)
	assert_eq(pace.rate, 40)
	_run(pace, 14.0, 30.0)
	assert_eq(pace.rate, 60)


func test_one_hitch_changes_nothing() -> void:
	var pace := XoriaPace.new(120.0)
	_run(pace, 14.0, 14.0)
	pace.add_frame(0.5)
	_run(pace, 14.0, 1.0)
	assert_eq(pace.rate, 60)


func test_low_power_mode_starts_afresh() -> void:
	var pace := XoriaPace.new(120.0)
	_run(pace, 5.0, 14.0)
	pace.set_screen(60.0)
	assert_eq(pace.rate, 60)
	_run(pace, 25.0, 2.0, 60.0)
	assert_eq(pace.rate, 30)
	_run(pace, 5.0, 20.0, 60.0)
	assert_eq(pace.rate, 60)


func test_the_battery_saver_tones_it_down() -> void:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.settings_path = "user://test_pace.cfg"
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	await wait_until(func() -> bool: return main.boot_cover == null, 10)
	main.paced = true
	main.settings.battery_saver = false
	main.world_pace.set_screen(120.0)
	main.menu_pace.set_screen(120.0)
	main.world_pace.rate = 60
	main.menu_pace.rate = 120
	main.set_frame_cap()
	assert_eq(Engine.max_fps, 60)
	main.still_world.holding = true
	main.set_frame_cap()
	assert_eq(Engine.max_fps, 0, "the menus have their own")
	main.still_world.holding = false
	main.settings.battery_saver = true
	main.set_frame_cap()
	assert_eq(Engine.max_fps, 30)
	Engine.max_fps = 0


func test_a_hidden_window_nearly_stops() -> void:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.settings_path = "user://test_pace.cfg"
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	await wait_until(func() -> bool: return main.boot_cover == null and not main.holding_3d, 10)
	assert_false(main.window_hidden.call(), "a test run without a window is not hidden")
	main.settings.battery_saver = false
	main.set_frame_cap()
	var before := Engine.max_fps
	main.window_hidden = func() -> bool: return true
	main._keep_pace()
	assert_eq(Engine.max_fps, XoriaPhoneTier.HIDDEN_FPS)
	main.set_frame_cap()  # a setting or a menu leaves it be
	assert_eq(Engine.max_fps, XoriaPhoneTier.HIDDEN_FPS)
	main.window_hidden = func() -> bool: return false
	main._keep_pace()
	assert_eq(Engine.max_fps, before, "full speed as soon as it shows")
	Engine.max_fps = 0
