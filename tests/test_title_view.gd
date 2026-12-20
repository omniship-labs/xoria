extends GutTest
## The title view (key art framing): the board under the title through a long
## lens, a snowy range behind it and the clouds round the island, opened by a
## blanket of cloud that parts. Leaving the title puts the play lens back.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_title_view.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _main(opening := false) -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	# The opening is off at launch for now (decision, 19 Dec); its own tests
	# turn it back on.
	main.opening_at_launch = opening
	add_child_autofree(main)
	return main


func test_the_title_frames_the_world_like_the_key_art() -> void:
	var main := _main()
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	assert_eq(rig.view, XoriaCameraRig.View.TITLE)
	# The launch starts on this view, then glides to the title's drone shot
	# (decision, 19 Dec).
	assert_almost_eq(rig.camera.fov, XoriaCameraRig.TITLE_FOV, 0.01)
	assert_almost_eq(rig.pitch, rig.title_start_pose().pitch, 0.01)


func test_leaving_the_title_puts_the_play_lens_back() -> void:
	var main := _main()
	await wait_frames(2)
	var rig: XoriaCameraRig = main.rig
	rig.view_world(true)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01)
	rig.view_title()
	rig.view_land(4, true)
	assert_almost_eq(rig.camera.fov, rig.vfov, 0.01)


func test_a_narrow_screen_backs_off_to_keep_the_board_in() -> void:
	var main := _main()
	await wait_frames(2)
	var wide: float = main.rig.title_start_pose().distance
	assert_almost_eq(wide, XoriaCameraRig.TITLE_DISTANCE * main.rig.title_zoom
		* maxf(1.0, (16.0 / 9.0) / main.rig.aspect()), 0.01)


func test_the_world_has_clouds_and_no_peaks() -> void:
	var main := _main()
	await wait_frames(2)
	var world: XoriaWorld = main.world
	assert_not_null(world.clouds)
	assert_null(world.get_node_or_null("Mountains"), "no peaks behind the island (decision, 17 Dec)")


func test_the_clouds_follow_the_look() -> void:
	var main := _main()
	await wait_frames(2)
	var world: XoriaWorld = main.world
	world.set_night(false)
	var day: Color = world.clouds.mat.get_shader_parameter("white")
	world.set_night(true)
	var night: Color = world.clouds.mat.get_shader_parameter("white")
	assert_lt(night.v, day.v, "darker clouds at night")


func test_reduced_motion_holds_the_clouds_still() -> void:
	var main := _main()
	await wait_frames(2)
	main.world.set_reduced_motion(true)
	assert_true(main.world.clouds.still)


func test_the_start_parts_the_clouds_then_shows_the_title() -> void:
	var main := _main(true)
	await wait_frames(2)
	assert_true(main.is_opening(), "the opening plays at launch")
	assert_lt(main.world.clouds.get_part(), 0.1, "the blanket starts closed")
	assert_lt(main.screens.modulate.a, 0.1, "no title yet")
	assert_not_null(main.studio_card, "the studio card on the first cloud")
	assert_gt(main.studio_card.modulate.a, 0.9, "already up, carrying on from the boot splash")
	await wait_seconds(main.OPENING_HOLD * 0.5)
	assert_gt(main.studio_card.modulate.a, 0.9, "OmniShip Labs presents")
	assert_lt(main.world.clouds.get_part(), 0.1, "the clouds wait for the card")
	await wait_seconds(main.OPENING_TITLE_AT + main.OPENING_TITLE_FADE - main.OPENING_HOLD * 0.5)
	assert_almost_eq(main.world.clouds.get_part(), 1.0, 0.001, "parted")
	assert_almost_eq(main.screens.modulate.a, 1.0, 0.001, "title shown")
	assert_false(main.is_opening())
	assert_null(main.studio_card, "the card is gone")


func test_a_tap_finishes_the_opening() -> void:
	var main := _main(true)
	await wait_frames(2)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	main._input(tap)
	assert_false(main.is_opening())
	assert_eq(main.world.clouds.get_part(), 1.0)
	assert_eq(main.screens.modulate.a, 1.0)
	assert_null(main.studio_card)


func test_the_opening_plays_once_per_launch() -> void:
	var main := _main(true)
	await wait_frames(2)
	main.finish_opening()
	main.show_title()
	assert_false(main.is_opening(), "back to the title: no clouds over it again")


func test_launch_goes_straight_to_the_title() -> void:
	var main := _main()
	await wait_frames(2)
	assert_false(main.is_opening(), "no opening at launch (decision, 19 Dec)")
	assert_null(main.studio_card, "no studio card over the world")
	assert_eq(main.world.clouds.get_part(), 1.0, "the clouds are already open")
	assert_eq(main.screens.modulate.a, 1.0, "the title is there")


func test_the_boot_splash_is_the_studio_card() -> void:
	var path: String = ProjectSettings.get_setting("application/boot_splash/image")
	assert_eq(path, "res://assets/ui/studio/boot-splash.png")
	assert_true(FileAccess.file_exists(path))
	# Drawn as the whole game screen at twice its size and scaled to fit the
	# window, so it stays sharp on high-density screens.
	var splash: Texture2D = load(path)
	assert_eq(splash.get_size(), Vector2(2560, 1440))
	assert_eq(int(ProjectSettings.get_setting("application/boot_splash/stretch_mode")), 1)
	# The same light grey as the blanket of cloud the card then sits on.
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	assert_gt(bg.v, 0.85)


func test_the_web_clouds_take_the_light_path() -> void:
	# Safari compiles the web build's shaders before the first frame; the
	# full clouds, with their samples toward the sun, held a phone on the
	# boot screen for about 20 s. The web renderer takes a lighter path.
	var code: String = (load("res://game/world/sky_clouds.gdshader") as Shader).code
	var compat := code.find("#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\n// The web build (WebGL)")
	assert_gt(compat, -1, "a web-only block")
	assert_gt(code.find("#define LITE_CLOUDS", compat), compat)
	var lite := code.find("#ifdef LITE_CLOUDS")
	var full := code.find("#else", lite)
	assert_gt(lite, -1)
	assert_eq(code.substr(lite, full - lite).find("density("), -1, "no extra cloud reads per step on the web")
