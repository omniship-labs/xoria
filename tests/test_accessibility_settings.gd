extends GutTest
## Settings, Accessibility: text size makes the whole interface bigger, and
## High contrast makes panels solid and lines and small text stronger.

const PATH := "user://test_accessibility_settings.cfg"
var main: Node


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	main = preload("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	main.settings_path = PATH
	add_child_autofree(main)


func after_each() -> void:
	XoriaUI.apply_contrast(false, null)
	XoriaUI.text_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_text_size_is_saved_and_kept_in_range() -> void:
	var s := XoriaSettings.new()
	s.path = PATH
	s.set_value("text_size", 2)
	assert_eq(XoriaSettings.load_from(PATH).text_size, 2)
	s.set_value("text_size", 9)
	assert_eq(s.text_size, 2, "no size past Largest")
	assert_almost_eq(s.text_scale(), 1.3, 0.001)


func test_larger_text_makes_the_interface_bigger() -> void:
	var before := get_tree().root.content_scale_size
	main.settings.set_value("text_size", 1)
	var after := get_tree().root.content_scale_size
	assert_almost_eq(float(after.y), before.y / 1.15, 1.0, "a smaller base draws everything 15% bigger")
	assert_almost_eq(XoriaUI.text_scale, 1.15, 0.001)
	main.settings.set_value("text_size", 0)
	assert_eq(get_tree().root.content_scale_size, before)


func test_settings_screen_changes_text_size_and_contrast() -> void:
	var scr: XoriaSettingsScreen = main.screens.settings
	main.open_settings(main.screens.title)
	scr.text_size_segments[2].pressed.emit()
	assert_eq(main.settings.text_size, 2)
	scr.high_contrast_switch.on = true
	scr.high_contrast_switch.toggled.emit(true)
	assert_true(main.settings.high_contrast)
	assert_true(XoriaPalette.high_contrast)


func test_high_contrast_makes_panels_solid_and_turns_back() -> void:
	var glass := XoriaPalette.GLASS
	var muted := XoriaPalette.MUTED
	var panel_box := XoriaUI.theme().get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	main.settings.set_value("high_contrast", true)
	assert_gt(XoriaPalette.GLASS.a, 0.95, "solid glass")
	assert_ne(XoriaPalette.MUTED, muted, "brighter small text")
	assert_gt(panel_box.bg_color.a, 0.95, "the shared theme follows")
	main.settings.set_value("high_contrast", false)
	assert_eq(XoriaPalette.GLASS, glass)
	assert_eq(XoriaPalette.MUTED, muted)
	assert_almost_eq(panel_box.bg_color.a, glass.a, 0.001, "and back")


func test_high_contrast_tokens_stay_distinct() -> void:
	for dark in [true, false]:
		var t := XoriaPalette.contrasted(XoriaPalette.tokens(dark, false))
		var seen := {}
		for key in t:
			var c: Color = t[key]
			var k := c.to_html(true)
			assert_false(seen.has(k), "%s shares a colour with %s" % [key, seen.get(k, "")])
			seen[k] = key


func test_a_phone_too_narrow_for_the_choices_stacks_them() -> void:
	var host := Control.new()
	host.size = Vector2(180, 600)
	add_child_autofree(host)
	var ng := XoriaNewGameScreen.new()
	host.add_child(ng)
	ng.set_portrait(true)
	await wait_process_frames(3)
	var row: BoxContainer = ng._who.get_meta("row")
	assert_true(row.vertical, "one above the other where both do not fit")
	assert_eq(ng.who_segments[0].text, "Computer", "the short words stay")
	host.size = Vector2(600, 600)
	await wait_process_frames(3)
	assert_false(row.vertical, "side by side again with room")


func test_mirrow_stays_readable_on_light_glass() -> void:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	main.screens.show_screen(ng)
	var head: Label = ng.level_cards[4].get_meta("head")
	assert_eq(head.get_theme_color("font_color"), XoriaPalette.CREAM, "strong text, not faint amber")
