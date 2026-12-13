extends GutTest
## Settings (issue #23, feature 13): every setting survives a restart, bad
## files fall back to defaults, and the screen changes and applies them.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_settings.cfg"

var main: Node


func before_each() -> void:
	_remove(PATH)


func after_each() -> void:
	_remove(PATH)


func _remove(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


func _main() -> Node:
	main = MAIN.instantiate()
	main.settings_path = PATH
	add_child_autofree(main)
	return main


func test_defaults() -> void:
	var s := XoriaSettings.load_from(PATH)
	assert_eq(s.theme, XoriaSettings.ThemeChoice.SYSTEM)
	assert_true(s.camera_flight)
	assert_false(s.reduced_motion)
	assert_almost_eq(s.sound, 0.8, 0.001)
	assert_almost_eq(s.music, 0.55, 0.001)
	assert_true(s.vibration)


func test_every_setting_survives_a_restart() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("theme", XoriaSettings.ThemeChoice.DARK)
	s.set_value("camera_flight", false)
	s.set_value("reduced_motion", true)
	s.set_value("sound", 0.3)
	s.set_value("music", 0.0)
	s.set_value("vibration", false)
	var again := XoriaSettings.load_from(PATH)
	assert_eq(again.to_dict(), s.to_dict())
	assert_eq(again.theme, XoriaSettings.ThemeChoice.DARK)
	assert_false(again.camera_flight)
	assert_true(again.reduced_motion)
	assert_almost_eq(again.sound, 0.3, 0.001)
	assert_eq(again.music, 0.0)
	assert_false(again.vibration)


func test_values_are_kept_in_range() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("sound", 4.0)
	s.set_value("music", -1.0)
	s.set_value("theme", 9)
	s.set_value("nonsense", 1)
	assert_eq(s.sound, 1.0)
	assert_eq(s.music, 0.0)
	assert_eq(s.theme, XoriaSettings.ThemeChoice.DARK)


func test_a_broken_file_gives_defaults() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("this is not a settings file [[[")
	f.close()
	var s := XoriaSettings.load_from(PATH)
	assert_eq(s.to_dict(), XoriaSettings.new().to_dict())


func test_a_bad_value_gives_that_default_only() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "camera_flight", "yes please")
	cfg.set_value("settings", "music", 0.25)
	cfg.save(PATH)
	var s := XoriaSettings.load_from(PATH)
	assert_true(s.camera_flight, "a string is not a switch: default")
	assert_almost_eq(s.music, 0.25, 0.001)


func test_changes_tell_listeners() -> void:
	var s := XoriaSettings.load_from(PATH)
	watch_signals(s)
	s.set_value("reduced_motion", true)
	assert_signal_emitted(s, "changed")


func test_title_gear_opens_settings_and_back_returns() -> void:
	_main()
	main.screens.title.settings_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.settings)
	main.screens.settings.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.title)


func test_menu_opens_settings_and_back_returns_to_menu() -> void:
	_main()
	main.start_game(0)
	main.open_menu()
	main.screens.menu.settings_pressed.emit()
	assert_eq(main.screens.current, main.screens.settings)
	main.screens.settings.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.menu)


func test_screen_changes_save_and_apply() -> void:
	_main()
	var scr: XoriaSettingsScreen = main.screens.settings
	main.screens.show_settings(main.screens.title)
	assert_true(scr.camera_flight_switch.on)
	scr.camera_flight_switch.on = false
	scr.camera_flight_switch.toggled.emit(false)
	scr.reduced_motion_switch.on = true
	scr.reduced_motion_switch.toggled.emit(true)
	scr.theme_segments[2].pressed.emit()
	scr.music_slider.value = 20
	assert_false(main.rig.flights_enabled, "camera flight off reaches the camera")
	assert_true(main.rig.reduced_motion, "reduced motion reaches the camera")
	var music := AudioServer.get_bus_index(XoriaAudioLevels.MUSIC_BUS)
	assert_gt(music, 0)
	assert_almost_eq(AudioServer.get_bus_volume_db(music), linear_to_db(0.2), 0.01)
	var saved := XoriaSettings.load_from(PATH)
	assert_false(saved.camera_flight)
	assert_true(saved.reduced_motion)
	assert_eq(saved.theme, XoriaSettings.ThemeChoice.DARK)
	assert_almost_eq(saved.music, 0.2, 0.001)


func test_saved_settings_apply_at_launch() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("camera_flight", false)
	s.set_value("sound", 0.0)
	_main()
	assert_false(main.rig.flights_enabled)
	assert_false(main.screens.settings.camera_flight_switch.on)
	var sound := AudioServer.get_bus_index(XoriaAudioLevels.SOUND_BUS)
	assert_true(AudioServer.is_bus_mute(sound), "zero mutes the bus")


func test_rule_toggles_wait_for_the_rules_core() -> void:
	_main()
	var found := 0
	for sw in main.screens.settings.find_children("*", "XoriaSwitch", true, false):
		if sw.tooltip_text == "Rule toggles come later":
			found += 1
			assert_true(sw.disabled)
	assert_eq(found, 3)


func test_portrait_is_one_column() -> void:
	_main()
	main.screens.settings.set_portrait(true)
	assert_eq(main.screens.settings._grid.columns, 1)
	main.screens.settings.set_portrait(false)
	assert_eq(main.screens.settings._grid.columns, 2)


func test_vibration_switch_saves_and_stops_the_tap() -> void:
	_main()
	main.start_game(0)
	main.session.play(40)
	assert_eq(main.taps, 1, "a mark lands: a light tap")
	var scr: XoriaSettingsScreen = main.screens.settings
	main.screens.show_settings(main.screens.title)
	assert_true(scr.vibration_switch.on)
	scr.vibration_switch.on = false
	scr.vibration_switch.toggled.emit(false)
	assert_false(XoriaSettings.load_from(PATH).vibration)
	main.start_game(0)
	main.session.play(40)
	assert_eq(main.taps, 1, "vibration off: no tap")
