extends GutTest
## The performance check that shows what slows a device down (issue #71).

const T := preload("res://game/ui/performance_check.gd")


func _main() -> Node:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_performance_check.cfg"
	add_child_autofree(main)
	return main


func _in_game() -> Node:
	var main := _main()
	await wait_until(func() -> bool: return not main.get_viewport().disable_3d, 10)
	main.rig.flights_enabled = false
	main.start_game(0, {})
	main.play_view.finish_now()
	main.rig.skip_flight()
	await wait_process_frames(2)
	return main


## What the test touches, to compare before and after.
func _state(main: Node) -> Dictionary:
	var world: XoriaWorld = main.world
	var shown := 0
	var casting := 0
	for g: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		shown += int(g.is_visible_in_tree())
		casting += int(g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var vp: Viewport = main.get_viewport()
	return {
		"shown": shown, "casting": casting,
		"sun": (world.get_node("Sun") as DirectionalLight3D).shadow_enabled,
		"glow": world.atmosphere.env.glow_enabled,
		"scale": vp.scaling_3d_scale, "mode": vp.scaling_3d_mode, "no_3d": vp.disable_3d,
		"fps": Engine.max_fps, "villagers": main.villagers.process_mode, "animals": main.animals.process_mode,
		"night": world.night, "lit": (world.get_node("Sun") as DirectionalLight3D).light_energy,
		"view": main.rig.view, "land": main.rig.land, "pose": main.rig.current_pose(),
	}


func _same(before: Dictionary, after: Dictionary) -> void:
	for what: String in before:
		assert_eq(after[what], before[what], "%s as it was" % what)


func test_it_measures_both_views_and_puts_everything_back() -> void:
	var main := await _in_game()
	var test: XoriaPerformanceCheck = main.screens.performance_check
	test.settle = 0.0
	test.warm_up = 0.0
	test.measure = 0.0
	test.dusk = 0.0
	test.placing = 0.0
	Engine.max_fps = 30
	var before := _state(main)
	assert_true(main.can_check_performance())
	main.start_performance_check()
	assert_eq(main.screens.current, test)
	await wait_until(func() -> bool: return not test.running, 60)
	assert_eq(test.results.size(), 11, "every land, the whole board, and one land at night")
	for view: Dictionary in test.results:
		assert_eq(view.costs.keys(), T.PART_NAMES, "every part, in %s" % view.name)
	# The lands' lamps take a few seconds to follow the light back.
	await wait_until(func() -> bool: return _state(main).shown == before.shown, 12)
	_same(before, _state(main))
	assert_eq(test.land_results.size(), 9, "every land")
	for i in range(1, 9):
		assert_gte(test.land_results[i - 1].base_ms, test.land_results[i].base_ms, "the slowest first")
		assert_gt(test.land_results[i].placing_ms, 0.0, "a mark was placed there")
		assert_gt(test.land_results[i].night_ms, 0.0, "timed at night too")
		assert_eq(test.land_results[i].flying_ms, 0.0, "flights are off here")
	assert_eq(T.land_rows(test.land_results).size(), 10)
	assert_eq(test.results[0].name, test.land_results[0].name, "the slowest land is taken apart")
	assert_eq(test.results[1].name, "Whole board")
	var darkest: Dictionary = test.land_results.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return b if b.night_ms > a.night_ms else a)
	assert_eq(test.results[-1].name, T.view_name(darkest.land, true), "the slowest at night, last")
	assert_eq(test._step, 6 * 9 + 4 + 11 * (T.PART_NAMES.size() + 1), "every step counted")
	assert_string_contains(test.progress.text, "Test %d of %d" % [test._step, test._step])
	assert_not_null(test.done_button)
	assert_gt(test.idle_ms, 0.0, "how fast the device lets anything run")
	assert_true(RenderingServer.render_loop_enabled, "drawing again")
	assert_string_contains(test.report(), "Nothing drawn: ")
	for part: String in T.PART_NAMES:
		assert_eq(test.report().count("\n" + part + " | "), 6, "%s for every view, two abreast" % part)
	for land: int in XoriaLandArt.LANDS:
		var nights := int(test.results[-1].name == T.view_name(land, true))
		assert_eq(test.report().count(T.land_name(land)), 2 + nights, "%s in the list, and taken apart" % T.land_name(land))
	for what in ["Title", "Menus", "Flying", "A mark landing", "Between marks", "Exploring"]:
		for k in 30:
			main.screens.pause_log.add_frame(16.0, 2.0, what, "", 0.0, 0)
		for k in 2:
			main.screens.pause_log.add_frame(120.0, 80.0, what, "the end of standing stones", 754.0, 1)
	assert_string_contains(test.report(), "After the end of standing stones * | 12:34 | 120 ms | 80 ms")
	for tall: bool in [true, false]:  # the tables scroll, the buttons stay in reach
		var room := Vector2(393, 852) if tall else Vector2(854, 480)
		test.size = room
		test.set_portrait(tall)
		test._show_results()
		await wait_process_frames(2)
		var panel: Control = test._panel_holder.get_child(0)
		assert_lte(panel.size.x, room.x, "fits across, tall: %s" % tall)
		assert_lte(panel.size.y, room.y, "fits down, tall: %s" % tall)
	var copied: Array[String] = []
	main.share.has_plugin = func() -> bool: return false
	main.share.is_web = func() -> bool: return false
	main.share.copy = func(text: String) -> void: copied.append(text)
	test.share_button.pressed.emit()
	assert_eq(copied, [test.report()] as Array[String])
	assert_eq(test.share_button.text, "Copied")
	test.done_button.pressed.emit()
	assert_true(main.screens.pause_log.pauses.is_empty(), "the next report starts afresh")
	assert_null(main.screens.current, "back in the game")
	await wait_process_frames(1)
	Engine.max_fps = 0


func test_stop_puts_everything_back_at_once() -> void:
	var main := await _in_game()
	var test: XoriaPerformanceCheck = main.screens.performance_check
	test.settle = 0.05
	test.warm_up = 0.0
	test.measure = 0.05
	test.dusk = 0.0
	test.placing = 0.05
	var before := _state(main)
	main.start_performance_check()
	await wait_process_frames(12)
	test.stop_button.pressed.emit()
	await wait_until(func() -> bool: return not test.running, 10)
	_same(before, _state(main))
	assert_null(main.screens.current, "back in the game")


func test_the_button_only_shows_beside_the_meter_in_a_game() -> void:
	var main := _main()
	await wait_process_frames(2)
	var meter: XoriaFrameMeter = main.screens.frame_meter
	meter.toggle()
	assert_false(meter.performance_check_button.visible, "not on the title")
	meter.toggle()
	main.rig.flights_enabled = false
	main.start_game(0, {})
	main.play_view.finish_now()
	main.rig.skip_flight()
	assert_false(meter.visible)
	meter.toggle()
	assert_true(meter.performance_check_button.visible)
	main.open_menu()
	assert_false(main.can_check_performance(), "not over a menu")


func test_lands_have_their_names() -> void:
	assert_eq(T.land_name(7), "Jungle falls")


func test_a_moment_of_slowness_does_not_count_against_a_land() -> void:
	var slowed := {"name": "Village green", "plain_ms": 51.9, "base_ms": 52.0, "draws": 255}
	var steady := {"name": "Village green", "plain_ms": 37.8, "base_ms": 60.0, "draws": 252}
	assert_eq(T.faster(slowed, steady),
		{"name": "Village green", "plain_ms": 37.8, "base_ms": 52.0, "draws": 255})


func test_what_a_part_costs() -> void:
	assert_almost_eq(T.cost(30.0, 34.0, 25.0), 7.0, 0.001, "between the frames before and after")
	assert_eq(T.cost(30.0, 30.0, 31.0), 0.0, "never less than nothing")
	assert_eq(T.cost_text(4.23, false), "4.2 ms")
	assert_eq(T.cost_text(4.23, true), "4.2+ ms", "the screen's own rate hides the rest")
	assert_eq(T.cost_text(0.1, false), "under 0.3 ms")


func test_a_fast_device_draws_more_until_it_shows() -> void:
	assert_gt(T.next_load(16.7), 1.15)
	assert_lte(T.next_load(1.0), 1.6, "a step at a time")
	assert_gt(T.next_load(41.7, 54.0), 1.15, "past what a held back browser allows")


func test_the_dearest_part_comes_first() -> void:
	var costs := {}
	for i in T.PART_NAMES.size():
		costs[T.PART_NAMES[i]] = {"ms": float(i), "capped": false}
	var view := {"name": "A", "plain_ms": 20.0, "load": 1.0, "base_ms": 30.0, "gpu_ms": 0.0,
		"script_ms": 3.0, "draws": 200, "triangles": 250000, "costs": costs}
	var views: Array[Dictionary] = [view]
	var rows := T.rows(views)
	assert_eq(rows[2], ["Frames a second", "50"])
	assert_eq(rows[3], ["Graphics chip", "–"], "a chip that can't time itself")
	assert_eq(rows[9][0], T.PART_NAMES[-1])
	assert_eq(rows[-1][0], T.PART_NAMES[0])
