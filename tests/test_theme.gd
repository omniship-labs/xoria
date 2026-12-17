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
	main.ask_rules = false # How to play before a first game has its own tests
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
	main.settings.set_value("theme", XoriaSettings.ThemeChoice.DARK)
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
	var logo: Control = main.screens.title.find_child("Logo", true, false)
	assert_not_null(logo)
	assert_true(logo.has_meta(XoriaThemeSwitch.FIXED))
	var word: TextureRect = logo.get_node("Wordmark")
	# The wordmark is the brand art itself, never tinted by the theme.
	assert_eq(word.self_modulate, Color.WHITE)
	assert_eq(word.modulate, Color.WHITE)
	assert_gt(word.texture.get_width(), 0)


# --- Sky: the real sun and moon -------------------------------------------------

func _sky(month: int, day: int, hour: int, minute: int = 0, year: int = 2026) -> XoriaSkyClock:
	var local := {"year": year, "month": month, "day": day, "hour": hour, "minute": minute, "second": 0}
	return XoriaSkyClock.at(local, Time.get_unix_time_from_datetime_dict(local))


func _sky_main(sky: XoriaSkyClock) -> Node:
	var s := XoriaSettings.load_from(PATH)
	s.set_value("theme", XoriaSettings.ThemeChoice.SKY)
	var main: Node = MAIN.instantiate()
	main.ask_name = false
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = PATH
	main.fixed_sky = sky
	add_child_autofree(main)
	return main


func test_settings_offers_sky() -> void:
	var main := _main()
	await wait_frames(2)
	var labels: Array = main.screens.settings.theme_segments.map(func(b: Button) -> String: return b.text)
	assert_eq(labels, ["System", "Light", "Dark", "Sky"])


func test_sky_at_noon_is_light_with_the_sun_in_the_south() -> void:
	var main := _sky_main(_sky(6, 21, 12))
	await wait_frames(2)
	assert_false(PAL.dark, "menus use Light by day")
	assert_false(main.world.night)
	var sun: DirectionalLight3D = main.world.get_node("Sun")
	assert_true(sun.shadow_enabled, "the sun casts shadows")
	assert_almost_eq(sun.rotation_degrees.y, 0.0, 1.0, "light from the south")
	assert_almost_eq(-sun.rotation_degrees.x, 68.4, 1.0, "as high as the summer sun")


func test_sky_at_night_is_dark_and_lit_by_the_moon() -> void:
	var full := _sky(1, 26, 0, 0, 2024)
	var main := _sky_main(full)
	await wait_frames(2)
	assert_true(PAL.dark, "menus use Dark at night")
	assert_true(main.world.night)
	var sun: DirectionalLight3D = main.world.get_node("Sun")
	assert_true(sun.light_color.is_equal_approx(XoriaWorld.NIGHT.light_colour), "moonlight colour")
	assert_gt(sun.light_energy, 0.5, "a full moon lights the board")


func test_a_new_moon_night_is_darker_than_a_full_moon_night() -> void:
	var full := XoriaWorld.sky_look(_sky(1, 26, 0, 0, 2024))
	var new := XoriaWorld.sky_look(_sky(1, 11, 0, 0, 2024))
	assert_gt(full.light_energy, new.light_energy)
	assert_lt(new.light_energy, 0.5 * full.light_energy, "starlight only")


func test_the_sun_moves_and_its_shadows_with_it() -> void:
	var morning := XoriaWorld.sky_look(_sky(9, 1, 9))
	var afternoon := XoriaWorld.sky_look(_sky(9, 1, 15))
	assert_gt(morning.light_rotation.y, 0.0, "morning light from the east")
	assert_lt(afternoon.light_rotation.y, 0.0, "afternoon light from the west")


func test_sky_keeps_moving_while_the_game_runs() -> void:
	var main := _sky_main(_sky(9, 1, 9))
	await wait_frames(2)
	var sun: DirectionalLight3D = main.world.get_node("Sun")
	var before := sun.rotation_degrees
	main.fixed_sky = _sky(9, 1, 15)
	await wait_seconds(main.SKY_STEP + 0.2)
	assert_ne(sun.rotation_degrees, before)
	main.fixed_sky = _sky(9, 1, 23)
	await wait_seconds(main.SKY_STEP + 0.2)
	assert_true(PAL.dark, "the menus turn Dark after sunset")
