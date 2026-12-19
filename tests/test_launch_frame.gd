extends GutTest
## The first frame at launch (iOS closes an app whose first frame takes more
## than 10 s): no 3D in it, only the launch screen; then the 3D comes back and
## the launch screen fades into the title once the world is drawn.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_launch_frame.cfg"


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	get_viewport().disable_3d = false


func _main() -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	add_child_autofree(main)
	return main


func test_the_first_frame_holds_the_3d_back() -> void:
	var main := _main()
	assert_true(main.holding_3d, "held from the start")
	assert_true(main.get_viewport().disable_3d, "no 3D in the first frame")
	var cover: ColorRect = main.boot_cover
	assert_not_null(cover)
	assert_eq(cover.color, ProjectSettings.get_setting("application/boot_splash/bg_color"),
		"the boot splash's own colour, so the launch doesn't blink")
	assert_eq(cover.get_index(), cover.get_parent().get_child_count() - 1,
		"over the title, so nothing shows until the world is drawn")
	assert_eq(cover.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_cover_is_the_boot_splash() -> void:
	var cover: Control = load("res://game/main.gd").make_boot_cover()
	var pic: TextureRect = cover.get_node("Splash")
	assert_eq(pic.texture.resource_path,
		ProjectSettings.get_setting("application/boot_splash/image"),
		"the desktop splash picture off a phone")
	assert_eq(pic.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "scaled to fit, as the engine does")
	assert_eq(pic.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	cover.free()


func test_the_3d_comes_back_and_the_cover_fades() -> void:
	var main := _main()
	# A headless run draws nothing, so each wait gives up after 30 frames.
	await wait_frames(32)
	assert_false(main.holding_3d)
	assert_false(main.get_viewport().disable_3d, "the world is drawn again")
	await wait_frames(32)
	await wait_seconds(main.BOOT_COVER_FADE + 0.1)
	assert_null(main.boot_cover, "the cover is gone")


func test_leaving_before_the_first_frame_gives_the_3d_back() -> void:
	var main := _main()
	assert_true(get_viewport().disable_3d)
	main.get_parent().remove_child(main)
	assert_false(get_viewport().disable_3d, "the viewport is never left without 3D")
	main.free()
