extends GutTest
## The world held still behind a phone's menus (issue #71).


func before_each() -> void:
	DirAccess.remove_absolute("user://test_still_world.cfg")


func _main() -> Node:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = "user://test_still_world.cfg"
	main.still_world.enabled = true
	add_child_autofree(main)
	await wait_until(func() -> bool: return not main.holding_3d and main.boot_cover == null, 10)
	return main


func after_each() -> void:
	get_viewport().disable_3d = false
	Engine.max_fps = 0


func _held(main: Node) -> bool:
	return main.still_world.holding and main.still_world.visible and get_viewport().disable_3d


func test_a_menu_holds_the_world_and_closing_it_brings_it_back() -> void:
	var main := await _main()
	var still: XoriaStillWorld = main.still_world
	await wait_process_frames(3)
	assert_false(still.holding, "the title shows the living world")
	var mode: int = main.villagers.process_mode
	main.screens.show_screen(main.screens.new_game)
	await wait_until(func() -> bool: return still.holding, 5)
	assert_true(_held(main))
	assert_eq(Engine.max_fps, XoriaStillWorld.MENU_FPS)
	assert_eq(main.villagers.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_almost_eq(still._camera.fov, get_viewport().get_camera_3d().fov, 1.0, "through the same lens")
	main.screens.show_screen(main.screens.settings)
	await wait_process_frames(2)
	assert_true(_held(main), "still held from one menu to the next")
	main.screens.show_screen(main.screens.title)
	assert_false(still.holding, "at once, not a frame later")
	assert_false(still.visible)
	assert_false(get_viewport().disable_3d)
	assert_eq(main.villagers.process_mode, mode)
	assert_eq(Engine.max_fps, XoriaPhoneTier.frame_cap(false))


func test_battery_saver_keeps_its_cap() -> void:
	var main := await _main()
	main.settings.set_value("battery_saver", true)
	main.still_world.holding = true
	main.set_frame_cap()
	assert_eq(Engine.max_fps, XoriaPhoneTier.FPS_CAP)
	main.still_world.holding = false


func test_it_waits_for_the_launch_and_a_change_of_light() -> void:
	var main := await _main()
	var still: XoriaStillWorld = main.still_world
	still.may_hold = func() -> bool: return false
	main.screens.show_screen(main.screens.new_game)
	await wait_process_frames(4)
	assert_false(still.holding, "not behind the launch screen")
	still.may_hold = func() -> bool: return true
	await wait_until(func() -> bool: return still.holding, 5)
	main.world.set_night(not main.world.night)
	assert_false(still.holding, "the light changed: the world is drawn again")
	await wait_until(func() -> bool: return still.holding, 5)
	assert_true(still.holding)


func test_a_setting_that_is_not_about_light_leaves_the_light_alone() -> void:
	var main := await _main()
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	watch_signals(main.world)
	main.settings.set_value("swap_rule", not main.settings.swap_rule)
	assert_signal_not_emitted(main.world, "relit", "a rule switch must not redraw the sky")
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.DARK)
	assert_signal_emitted(main.world, "relit")


func test_a_computer_draws_the_world_as_ever() -> void:
	var main := await _main()
	main.still_world.enabled = false
	main.screens.show_screen(main.screens.new_game)
	await wait_process_frames(5)
	assert_false(main.still_world.holding)


func test_a_panel_keeps_its_shadow_unless_it_scrolls() -> void:
	var scroll := ScrollContainer.new()
	XoriaUI.clip_only_to_scroll(scroll)
	scroll.size = Vector2(200, 100)
	var inside := Control.new()
	scroll.add_child(inside)
	add_child_autofree(scroll)
	inside.custom_minimum_size = Vector2(100, 60)
	await wait_process_frames(2)
	assert_false(scroll.clip_contents, "it fits, so its shadow is whole")
	inside.custom_minimum_size = Vector2(100, 400)
	await wait_process_frames(2)
	assert_true(scroll.clip_contents, "it scrolls, so it is cut")
