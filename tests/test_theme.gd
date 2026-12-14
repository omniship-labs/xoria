extends GutTest
## Light and Dark themes (issue #21): the Look setting moves the menus and the
## world between morning (Light) and night (Dark) without a restart.

const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_theme_settings.cfg"
const PAL = preload("res://game/ui/palette.gd")


func before_each() -> void:
	_remove()


func after_each() -> void:
	_remove()
	# Other tests expect the night look the game starts in.
	XoriaUI.apply_theme(true)


func _remove() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func _main() -> Node:
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.settings_path = PATH
	add_child_autofree(main)
	return main


# --- The switch -----------------------------------------------------------------

func test_every_token_swaps_to_its_partner_and_back() -> void:
	var light: Dictionary = XoriaThemeTokens.LIGHT
	var dark: Dictionary = XoriaThemeTokens.DARK
	for key in dark:
		assert_eq(XoriaThemeSwitch.swap(dark[key], dark, light), light[key], key)
		assert_eq(XoriaThemeSwitch.swap(light[key], light, dark), dark[key], key)


func test_a_token_at_another_alpha_keeps_its_alpha() -> void:
	var light: Dictionary = XoriaThemeTokens.LIGHT
	var dark: Dictionary = XoriaThemeTokens.DARK
	var faded := Color(dark.CREAM, 0.38)
	var swapped := XoriaThemeSwitch.swap(faded, dark, light)
	assert_almost_eq(swapped.a, 0.38, 0.001)
	assert_true(Color(swapped, 1.0).is_equal_approx(light.CREAM))


func test_a_colour_that_is_no_token_stays() -> void:
	var c := Color(0.12, 0.34, 0.56, 1.0)
	assert_eq(XoriaThemeSwitch.swap(c, XoriaThemeTokens.DARK, XoriaThemeTokens.LIGHT), c)


func test_light_and_dark_choices() -> void:
	assert_false(XoriaThemeSwitch.is_dark(XoriaSettings.ThemeChoice.LIGHT))
	assert_true(XoriaThemeSwitch.is_dark(XoriaSettings.ThemeChoice.DARK))


func test_the_look_setting_changes_menus_and_world() -> void:
	var main := _main()
	await wait_frames(2)
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	assert_false(PAL.dark)
	assert_false(main.world.night, "morning in the world")
	assert_eq(XoriaUI.theme().get_color("font_color", "Label"), XoriaThemeTokens.LIGHT.CREAM)
	var glass := XoriaUI.theme().get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	assert_eq(glass.bg_color, XoriaThemeTokens.LIGHT.GLASS)
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.DARK)
	assert_true(PAL.dark)
	assert_true(main.world.night, "night in the world")
	assert_eq(glass.bg_color, XoriaThemeTokens.DARK.GLASS)


func test_labels_on_a_screen_follow_the_theme() -> void:
	var main := _main()
	await wait_frames(2)
	var muted: Array[Label] = []
	_collect_muted(main.screens, muted)
	assert_gt(muted.size(), 0, "screens have muted labels")
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	for l in muted:
		assert_eq(l.get_theme_color("font_color"), XoriaThemeTokens.LIGHT.MUTED)
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.DARK)
	for l in muted:
		assert_eq(l.get_theme_color("font_color"), XoriaThemeTokens.DARK.MUTED)


func _collect_muted(node: Node, out: Array[Label]) -> void:
	if node is Label and node.has_theme_color_override("font_color") \
			and node.get_theme_color("font_color") == XoriaThemeTokens.DARK.MUTED:
		out.append(node)
	for c in node.get_children():
		_collect_muted(c, out)


func test_the_game_opens_in_the_saved_theme() -> void:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	var main := _main()
	await wait_frames(2)
	assert_false(PAL.dark)
	assert_false(main.world.night)


func test_the_logo_keeps_its_colours() -> void:
	var main := _main()
	await wait_frames(2)
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.LIGHT)
	var logos: Array = main.screens.title.find_children("*", "Label", true, false).filter(
		func(l: Label) -> bool: return l.text == "ULTIMATE TIC TAC TOE")
	assert_eq(logos.size(), 1)
	assert_eq((logos[0] as Label).get_theme_color("font_color"), XoriaThemeTokens.DARK.CREAM)
