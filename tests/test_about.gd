extends GutTest
## About: opens from Settings (its card's Show, and its row in the phone's
## list), shows the version, the source and its licence, the privacy policy,
## the asset record (LICENSING.md) and the studio, sends every link to the browser, and goes back
## to Settings with Close or Escape. It fits a small phone and eases in like
## every other screen.

const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_about.cfg"
const SMALL := Vector2(393, 700)

var main: Node
var opened: Array[String] = []


func before_each() -> void:
	opened.clear()


func after_each() -> void:
	XoriaUI.reduced_motion = false
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


func _main() -> Node:
	main = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.ask_name = false
	main.ask_rules = false
	main.link_opener = func(url: String) -> void: opened.append(url)
	add_child_autofree(main)
	return main


func _texts(c: Node, out: Array[String]) -> Array[String]:
	if c is Label:
		out.append((c as Label).text)
	elif c is Button:
		out.append((c as Button).text)
	for ch in c.get_children():
		_texts(ch, out)
	return out


func test_version_shows_as_the_stores_do() -> void:
	assert_eq(XoriaAboutScreen.version_text("0.1.0-dev.57.a3152f5", "506885", "0.1.0"),
		"Version 0.1.0 (506885)", "the store version and the phone build number")
	assert_eq(XoriaAboutScreen.version_text("0.2.0", "612000", ""), "Version 0.2.0 (612000)",
		"the plain version comes from the whole one when only the build number was stamped")


func test_version_without_a_build_number() -> void:
	assert_eq(XoriaAboutScreen.version_text("0.1.0", "", ""), "Version 0.1.0")
	assert_eq(XoriaAboutScreen.version_text("0.1.0-dev.57.a3152f5", "", ""), "Version 0.1.0-dev.57.a3152f5",
		"a web or desktop build shows its whole version")
	assert_eq(XoriaAboutScreen.version_text("", "", ""), "Built from source", "no stamp when run from source")
	assert_eq(XoriaAboutScreen.version_text("  ", "", ""), "Built from source")


func test_shows_what_the_other_apps_about_shows() -> void:
	var about := XoriaAboutScreen.new()
	add_child_autofree(about)
	var words := " | ".join(_texts(about, []))
	assert_eq(about.wordmark.accessibility_name, "Xoria", "the wordmark is read out as the name")
	for want in [XoriaAboutScreen.version_text(), "© 2026 OmniShip Labs", "nightly builds", "Created with", "MJ",
			"SOURCE AND LICENCE", "Open source · AGPL-3.0", "GitHub", "LEGAL", "Privacy policy",
			"Assets and licences", "OUR FIRST EXPLORERS", XoriaTesters.thanks(), "An OmniShip Labs project",
			"OPEN MEETS NEW IDEAS"]:
		assert_string_contains(words, want)
	for url in [XoriaAboutScreen.REPO_URL, XoriaAboutScreen.PRIVACY_URL, XoriaAboutScreen.RELEASES_URL,
			XoriaAboutScreen.CREDITS_URL, XoriaAboutScreen.MAKER_URL, XoriaAboutScreen.STUDIO_URL]:
		assert_true(about.links.has(url), url)
		assert_true(url.begins_with("https://"), url)


func test_thanks_every_tester_by_name() -> void:
	var about := XoriaAboutScreen.new()
	add_child_autofree(about)
	assert_false(XoriaTesters.NAMES.is_empty())
	for who in XoriaTesters.NAMES:
		assert_string_contains(about.testers_label.text, who)


func test_many_testers_wrap_inside_the_panel() -> void:
	var host := Control.new()
	host.size = SMALL
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var about := XoriaAboutScreen.new()
	host.add_child(about)
	about.set_portrait(true)
	var names: Array[String] = []
	for i in 20:
		names.append("Tester Number %d" % i)
	about.testers_label.text = XoriaTesters.thanks(names)
	await wait_process_frames(3)
	assert_gt(about.testers_label.get_line_count(), 1, "the names take more lines")
	assert_lte(about._panel.get_global_rect().end.x, SMALL.x + 1.0, "and never widen the panel")


func test_age_ratings_show_only_in_the_google_play_build() -> void:
	assert_false(XoriaAgeRatings.shown(), "the tests run without Google's library")
	var plain := XoriaAboutScreen.new()
	add_child_autofree(plain)
	assert_null(plain.ratings, "no rating where the store rates the game itself")
	assert_false(" | ".join(_texts(plain, [])).contains("AGE RATINGS"))
	var rated := XoriaAboutScreen.new(true)
	add_child_autofree(rated)
	assert_eq(_texts(rated.ratings, []), XoriaAgeRatings.RATINGS, "every rating, in words")
	assert_string_contains(" | ".join(_texts(rated, [])), "AGE RATINGS")


func test_age_ratings_fit_across_a_small_phone() -> void:
	var host := Control.new()
	host.size = SMALL
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var about := XoriaAboutScreen.new(true)
	host.add_child(about)
	about.set_portrait(true)
	await wait_process_frames(3)
	var panel := about._panel.get_global_rect()
	assert_lte(panel.end.x, SMALL.x + 1.0, "the panel is no wider")
	for tag: Control in about.ratings.get_children():
		assert_lte(tag.get_global_rect().end.x, panel.end.x, "inside the panel")


func test_privacy_link_is_the_page_in_the_repo() -> void:
	# The policy is site/privacy/index.html, served under /about/ by pages.yml.
	assert_true(FileAccess.file_exists("res://site/privacy/index.html"))
	assert_eq(XoriaAboutScreen.PRIVACY_URL, "https://xoria.omniship.dev/about/privacy/")


func test_every_link_opens_in_the_browser() -> void:
	_main()
	await wait_process_frames(2)
	var about: XoriaAboutScreen = main.screens.about
	for url in about.links:
		(about.links[url] as Button).pressed.emit()
	assert_eq(opened.size(), about.links.size())
	for url in about.links:
		assert_has(opened, url)


func test_show_in_settings_opens_about_and_close_goes_back() -> void:
	_main()
	await wait_process_frames(2)
	var sc: XoriaScreens = main.screens
	sc.set_portrait(false)
	main.open_settings(sc.title)
	sc.settings.about_button.pressed.emit()
	assert_eq(sc.current, sc.about)
	sc.about.close_button.pressed.emit()
	assert_eq(sc.current, sc.settings, "Close goes back to Settings")
	sc.settings.go_back()
	assert_eq(sc.current, sc.title, "and Settings still goes back where it came from")


func test_escape_closes_about() -> void:
	_main()
	await wait_process_frames(2)
	var sc: XoriaScreens = main.screens
	main.open_settings(sc.title)
	sc.settings.about_pressed.emit()
	assert_eq(sc.current, sc.about)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	sc.about._unhandled_key_input(esc)
	assert_eq(sc.current, sc.settings)


func test_the_phone_list_opens_about_straight_away() -> void:
	_main()
	await wait_process_frames(2)
	var sc: XoriaScreens = main.screens
	sc.set_portrait(true)
	main.open_settings(sc.title)
	assert_true(sc.settings.section_buttons.has("About"))
	sc.settings.section_buttons["About"].pressed.emit()
	assert_eq(sc.current, sc.about)
	sc.about.close_button.pressed.emit()
	assert_eq(sc.current, sc.settings)
	assert_eq(sc.settings.open_section, "", "back on the list of sections")


func test_about_eases_in_and_reduced_motion_keeps_it_instant() -> void:
	_main()
	await wait_process_frames(2)
	var sc: XoriaScreens = main.screens
	sc.show_screen(sc.title)
	sc.show_screen(sc.about)
	assert_lt(sc.about.modulate.a, 1.0, "starts faint")
	await wait_seconds(XoriaUI.EASE_TIME + 0.15)
	assert_almost_eq(sc.about.modulate.a, 1.0, 0.001)
	sc.show_screen(sc.title)
	XoriaUI.reduced_motion = true
	sc.show_screen(sc.about)
	assert_eq(sc.about.modulate.a, 1.0)


func test_fits_a_small_phone() -> void:
	var host := Control.new()
	host.size = SMALL
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var about := XoriaAboutScreen.new()
	host.add_child(about)
	about.set_portrait(true)
	await wait_process_frames(3)
	var scroll: ScrollContainer = null
	for c in about.get_children():
		if c is ScrollContainer:
			scroll = c
	var bar := scroll.get_v_scroll_bar()
	assert_false(bar.max_value > bar.page + 1.0, "no scrolling on a 393 by 700 phone")
	assert_lte(about._panel.get_global_rect().end.x, SMALL.x + 1.0, "fits across")
	for url in about.links:
		var b: Button = about.links[url]
		assert_gte(b.size.y, XoriaUI.MIN_TOUCH - 0.5, url + " is easy to tap")


func test_follows_light_and_dark() -> void:
	_main()
	await wait_process_frames(2)
	var about: XoriaAboutScreen = main.screens.about
	XoriaUI.apply_theme(false, main.screens)
	var light: Color = about.version_label.get_theme_color("font_color")
	XoriaUI.apply_theme(true, main.screens)
	var dark: Color = about.version_label.get_theme_color("font_color")
	assert_ne(light, dark, "the words change with the theme")
	assert_eq(dark, XoriaPalette.MUTED)
	assert_eq(about.wordmark.shown(), about.wordmark.on_dark, "the wordmark for dark glass")
	XoriaUI.apply_theme(false, main.screens)
	assert_eq(about.wordmark.shown(), about.wordmark.on_light, "and for light glass")
	XoriaUI.apply_theme(true, main.screens)
