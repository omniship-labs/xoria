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
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	add_child_autofree(main)
	return main


func test_defaults() -> void:
	var s := XoriaSettings.load_from(PATH)
	assert_eq(s.theme, XoriaSettings.ThemeChoice.LIGHT)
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
	assert_eq(s.theme, XoriaSettings.ThemeChoice.SKY)


func test_a_broken_file_gives_defaults() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("this is not a settings file [[[")
	f.close()
	var s := XoriaSettings.load_from(PATH)
	var got := s.to_dict()
	var want := XoriaSettings.new().to_dict()
	assert_eq(got["player_id"].length(), 16, "a fresh player id is made")
	got.erase("player_id")
	want.erase("player_id")
	assert_eq(got, want)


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


func test_rule_toggles_save_and_show_on_new_game() -> void:
	_main()
	var scr: XoriaSettingsScreen = main.screens.settings
	main.screens.show_settings(main.screens.title)
	var sw: XoriaSwitch = scr.rule_switches["swap_rule"]
	assert_false(sw.disabled)
	sw.on = true
	sw.toggled.emit(true)
	assert_true(XoriaSettings.load_from(PATH).swap_rule, "saved")
	main.screens.title.play_button.pressed.emit()
	var ng: XoriaNewGameScreen = main.screens.new_game
	assert_true(ng.rule_switches["swap_rule"].on, "New game shows the same rules")
	assert_false(ng.rule_switches["most_boards_wins"].on)


func test_new_game_rule_switches_start_games_with_those_rules() -> void:
	_main()
	main.screens.title.play_button.pressed.emit()
	var ng: XoriaNewGameScreen = main.screens.new_game
	var sw: XoriaSwitch = ng.rule_switches["open_won_boards"]
	sw.on = true
	sw.toggled.emit(true)
	assert_true(main.settings.open_won_boards, "New game changes the setting too")
	ng.start_button.pressed.emit()
	assert_true(main.session.board().open_won_boards)
	assert_false(main.session.board().swap_rule)
	assert_true(main.session.record.toggles["open_won_boards"])


func test_rules_apply_against_the_computer_too() -> void:
	_main()
	main.settings.set_value("most_boards_wins", true)
	main.screens.title.play_button.pressed.emit()
	var ng: XoriaNewGameScreen = main.screens.new_game
	ng.set_vs_computer(true)
	var sw: XoriaSwitch = ng.rule_switches["most_boards_wins"]
	assert_false(sw.disabled, "the computer plays the toggles (issue #151)")
	assert_true(sw.on)
	var open_sw: XoriaSwitch = ng.rule_switches["open_won_boards"]
	open_sw.on = true
	open_sw.toggled.emit(true)
	assert_true(main.settings.open_won_boards, "changes the setting, as for two people")
	ng.set_level(XoriaComputerLevels.Level.BEGINNER)
	ng.start_button.pressed.emit()
	assert_true(main.session.is_vs_computer())
	assert_true(main.session.board().most_boards_wins)
	assert_true(main.session.board().open_won_boards)
	assert_false(main.session.board().swap_rule)


func test_swap_sides_in_a_local_game() -> void:
	_main()
	main.settings.set_value("swap_rule", true)
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_pressed.emit(0)
	var hud: XoriaHud = main.screens.hud
	assert_false(hud.swap_button.visible, "not before the first move")
	main.session.play(40)
	assert_false(hud.swap_button.visible, "not while the mark rises")
	main.play_view.release_hold()
	assert_true(hud.swap_button.visible, "Player 2 may swap now")
	hud.swap_button.pressed.emit()
	assert_eq(main.session.seat_marks, [XoriaRules.RING, XoriaRules.CROSS] as Array[int],
		"Player 2 takes the cross")
	assert_eq(main.session.seat_to_move(), 0, "Player 1, now ring, moves next")
	assert_false(hud.swap_button.visible, "once only")
	main.play_view.release_hold()
	main.undo()
	assert_eq(main.session.seat_marks, [XoriaRules.CROSS, XoriaRules.RING] as Array[int],
		"undo swaps back")
	assert_eq(main.session.record.move_count(), 1, "and keeps the first move")
	main.play_view.release_hold()
	assert_true(hud.swap_button.visible)


func test_restart_keeps_the_rules_and_who_started() -> void:
	_main()
	main.settings.set_value("swap_rule", true)
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_pressed.emit(1)
	main.session.play(40)
	main.session.swap()
	main.settings.set_value("swap_rule", false)
	main.open_menu()
	main.screens.menu.restart_pressed.emit()
	assert_true(main.session.board().swap_rule, "the game's own rules")
	assert_eq(main.session.seat_to_move(), 1, "the same player starts")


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


func test_a_new_player_has_an_id_but_no_name() -> void:
	var s := XoriaSettings.load_from("user://no_such_settings.cfg")
	assert_true(s.needs_name())
	assert_eq(s.player_id.length(), 16)


func test_name_and_id_survive_a_restart() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("player_name", "  Sunny   Cloud ")
	var again := XoriaSettings.load_from(PATH)
	assert_eq(again.player_name, "Sunny Cloud", "cleaned on the way in")
	assert_eq(again.player_id, s.player_id, "the id stays the same")
	assert_false(again.needs_name())


func test_a_broken_id_is_replaced() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(XoriaSettings.SECTION, "player_id", "not hex!")
	cfg.set_value(XoriaSettings.SECTION, "player_name", 42)
	cfg.save(PATH)
	var s := XoriaSettings.load_from(PATH)
	assert_ne(s.player_id, "not hex!")
	assert_eq(s.player_id.length(), 16)
	assert_true(s.needs_name(), "a name that isn't text is ignored")


func test_settings_screen_saves_a_typed_name() -> void:
	_main()
	main.settings.set_value("player_name", "Sunny Cloud")
	main.screens.title.settings_button.pressed.emit()
	var edit: LineEdit = main.screens.settings.name_edit
	assert_eq(edit.text, "Sunny Cloud")
	edit.text = "Mossy Kite"
	edit.text_submitted.emit(edit.text)
	assert_eq(main.settings.player_name, "Mossy Kite")
	edit.text = "   "
	edit.text_submitted.emit(edit.text)
	assert_eq(main.settings.player_name, "Mossy Kite", "an empty name keeps the old one")
	assert_eq(edit.text, "Mossy Kite")


func test_battery_saver_saves_and_caps_the_frame_rate() -> void:
	_main()
	var scr: XoriaSettingsScreen = main.screens.settings
	main.screens.show_settings(main.screens.title)
	assert_false(scr.battery_saver_switch.on, "off by default")
	assert_eq(Engine.max_fps, 0)
	scr.battery_saver_switch.on = true
	scr.battery_saver_switch.toggled.emit(true)
	assert_true(XoriaSettings.load_from(PATH).battery_saver)
	assert_eq(Engine.max_fps, 30)
	scr.battery_saver_switch.toggled.emit(false)
	assert_eq(Engine.max_fps, 0)
	Engine.max_fps = 0


func test_leaving_the_app_stops_a_game_on_the_menu() -> void:
	_main()
	main.start_game(0)
	assert_null(main.screens.current, "playing")
	main.on_left_app()
	assert_eq(main.screens.current, main.screens.menu, "back to find the menu open")
	main.close_menu()
	main.screens.show_screen(main.screens.title)
	main.on_left_app()
	assert_eq(main.screens.current, main.screens.title, "a menu screen stays as it was")


func test_an_old_save_with_the_old_default_theme_loads_as_light() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(XoriaSettings.SECTION, "theme", XoriaSettings.ThemeChoice.SYSTEM)
	cfg.set_value(XoriaSettings.SECTION, "sound", 0.4)
	cfg.save(PATH)
	var s := XoriaSettings.load_from(PATH)
	assert_eq(s.theme, XoriaSettings.ThemeChoice.LIGHT)
	assert_almost_eq(s.sound, 0.4, 0.001)


func test_system_chosen_now_stays_system() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("theme", XoriaSettings.ThemeChoice.SYSTEM)
	assert_eq(XoriaSettings.load_from(PATH).theme, XoriaSettings.ThemeChoice.SYSTEM)


func test_an_old_save_with_dark_stays_dark() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(XoriaSettings.SECTION, "theme", XoriaSettings.ThemeChoice.DARK)
	cfg.save(PATH)
	assert_eq(XoriaSettings.load_from(PATH).theme, XoriaSettings.ThemeChoice.DARK)
