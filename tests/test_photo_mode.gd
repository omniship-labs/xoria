extends GutTest
## Photo mode (issue #48): pauses the world but not the drone, hides the
## buttons for the shot, and saves a PNG where this device keeps photos.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_photo_mode.cfg"
const DIR := "user://test_photos"


func after_each() -> void:
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var dir := ProjectSettings.globalize_path(DIR)
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _exploring() -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	add_child_autofree(main)
	await wait_process_frames(2)
	main.finish_opening()
	main.rig.flights_enabled = false
	main.open_explore()
	return main


static func picture() -> Image:
	var img := Image.create(64, 36, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.6, 0.3))
	return img


func test_file_names_sort_by_time() -> void:
	var name := XoriaPhotoSaver.file_name({"year": 2026, "month": 12, "day": 6, "hour": 2,
		"minute": 4, "second": 9})
	assert_eq(name, "Xoria 2026-12-06 02-04-09.png")


func test_saves_a_png_and_never_overwrites() -> void:
	var dir := ProjectSettings.globalize_path(DIR)
	var when := {"year": 2026, "month": 12, "day": 16, "hour": 2, "minute": 40, "second": 0}
	var a := XoriaPhotoSaver.save(picture(), dir, when)
	var b := XoriaPhotoSaver.save(picture(), dir, when)
	assert_eq(a[1], OK)
	assert_eq(b[1], OK)
	assert_ne(a[0], b[0], "two shots in one second both kept")
	assert_true(FileAccess.file_exists(a[0]))
	assert_true(FileAccess.file_exists(b[0]))
	var back := Image.load_from_file(a[0])
	assert_eq(back.get_size(), Vector2i(64, 36))


func test_an_empty_frame_is_not_saved() -> void:
	var r := XoriaPhotoSaver.save(Image.new(), ProjectSettings.globalize_path(DIR))
	assert_ne(r[1], OK)


func test_desktop_photos_go_to_pictures() -> void:
	if OS.has_feature("web") or OS.has_feature("mobile"):
		pass_test("not desktop")
		return
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pictures.is_empty():
		assert_string_contains(XoriaPhotoSaver.folder(), "photos")
	else:
		assert_eq(XoriaPhotoSaver.folder(), pictures.path_join("Xoria"))


func test_photo_mode_pauses_the_world_and_done_resumes_it() -> void:
	var main: Node = await _exploring()
	main.screens.explore.photo_pressed.emit()
	assert_true(main.is_photo_mode())
	assert_eq(Engine.time_scale, 0.0, "the world's time stops")
	assert_true(main.explore_controls.active, "the drone still flies to frame the shot")
	assert_false(main.screens.explore.visible, "Explore's buttons are gone")
	main.screens.photo.done_pressed.emit()
	assert_eq(Engine.time_scale, 1.0)
	assert_eq(main.screens.current, main.screens.explore)


func test_the_drone_flies_while_paused() -> void:
	var main: Node = await _exploring()
	main.open_photo_mode()
	var rig: XoriaCameraRig = main.rig
	var before := rig.free.position
	rig.free_move = Vector3(0, 0, 1)
	for i in 30:
		rig.advance_free(1.0 / 60.0)
	assert_ne(rig.free.position, before)


func test_leaving_explore_always_restarts_time() -> void:
	var main: Node = await _exploring()
	main.open_photo_mode()
	main.show_title()
	assert_eq(Engine.time_scale, 1.0)


func test_photo_mode_only_opens_from_explore() -> void:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	add_child_autofree(main)
	await wait_process_frames(2)
	main.open_photo_mode()
	assert_false(main.is_photo_mode())
	assert_eq(Engine.time_scale, 1.0)


func test_the_shot_hides_the_ui_and_says_where_it_went() -> void:
	var main: Node = await _exploring()
	main.photo_dir_override = ProjectSettings.globalize_path(DIR)
	main.open_photo_mode()
	var ui: CanvasLayer = main.ui
	watch_signals(main)
	main.take_photo()
	assert_false(ui.visible, "nothing over the world for the shot")
	# The world is paused, so wait in drawn frames, not seconds.
	await wait_process_frames(40)
	assert_signal_emitted(main, "photo_taken")
	assert_true(ui.visible, "the buttons come back")
	assert_true(main.screens.photo.note.visible, "a note says what happened")
