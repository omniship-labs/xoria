extends GutTest
## Small phones: every menu fits a 390 by 700 screen (an iPhone SE, or a
## 360 by 640 Android phone) without scrolling. New game folds its rules
## into one row that opens a sheet.

const SMALL := Vector2(393, 700)


func _host(screen: Control) -> Control:
	var host := Control.new()
	host.size = SMALL
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(screen)
	return host


## True when the scroll inside a screen has more to show than it can.
func _scrolls(scroll: ScrollContainer) -> bool:
	var bar := scroll.get_v_scroll_bar()
	return bar.max_value > bar.page + 1.0


func _fits_across(root: Control) -> bool:
	return _widest(root) <= SMALL.x + 1.0


func _widest(c: Node) -> float:
	var w := 0.0
	if c is Control and (c as Control).is_visible_in_tree():
		w = (c as Control).get_global_rect().end.x
	for ch in c.get_children():
		w = maxf(w, _widest(ch))
	return w


func test_new_game_fits_a_small_phone_for_two_players() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	ng.set_vs_computer(false)
	await wait_process_frames(3)
	assert_false(_scrolls(ng._scroll), "nothing to scroll")
	assert_true(_fits_across(ng), "nothing pokes out at the side")
	assert_true(ng._how_row.vertical, "Offline and Online stack on a phone")


func test_new_game_fits_a_small_phone_for_a_friend_online() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	ng.set_vs_computer(false)
	ng.set_online(true)
	await wait_process_frames(3)
	assert_false(_scrolls(ng._scroll), "nothing to scroll")
	assert_true(_fits_across(ng), "nothing pokes out at the side")


func test_new_game_fits_a_small_phone_against_the_computer() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	ng.set_vs_computer(true)
	await wait_process_frames(3)
	assert_false(_scrolls(ng._scroll), "nothing to scroll, level cards included")
	assert_true(_fits_across(ng), "five level cards fit across")
	for card in ng.level_cards:
		var shown: Array[String] = []
		_texts(card, shown)
		assert_eq(shown.size(), 1, "a level card shows only its name, no strength word or line")
	assert_eq(ng.level_cards[0].accessibility_name, "Wisp, Beginner, Learning the rules",
		"screen readers still hear the level")


func _texts(c: Node, out: Array[String]) -> void:
	if c is Label and (c as Label).is_visible_in_tree() and not (c as Label).text.is_empty():
		out.append((c as Label).text)
	for ch in c.get_children():
		_texts(ch, out)


func test_on_a_phone_the_rules_fold_into_a_row_and_a_sheet() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.settings = XoriaSettings.new()
	ng.set_portrait(true)
	assert_true(ng.rules_row.visible)
	assert_false(ng._grid.is_visible_in_tree(), "the switches wait on the sheet")
	assert_eq(ng.rules_summary.text, "Classic")
	ng.rules_change_button.pressed.emit()
	assert_true(ng.rules_sheet.visible)
	assert_true(ng._grid.is_visible_in_tree())
	var sw: XoriaSwitch = ng.rule_switches["swap_rule"]
	sw.on = true
	sw.toggled.emit(true)
	assert_eq(ng.rules_summary.text, "Swap rule")
	ng.close_rules_sheet()
	assert_false(ng.rules_sheet.visible)
	ng.set_portrait(false)
	assert_true(ng._grid.is_visible_in_tree(), "wide screens show the switches in place")
	assert_false(ng.rules_row.visible)


func test_short_words_on_a_phone_keep_full_names_for_screen_readers() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	assert_eq(ng.who_segments[0].text, "Computer")
	assert_eq(ng.who_segments[0].accessibility_name, "The computer")
	ng.set_portrait(false)
	assert_eq(ng.who_segments[0].text, "The computer")


func _settings_screen() -> XoriaSettingsScreen:
	var scr := XoriaSettingsScreen.new()
	_host(scr)
	scr.settings = XoriaSettings.new()
	scr.set_portrait(true)
	return scr


func _page_scroll(scr: XoriaSettingsScreen) -> ScrollContainer:
	for c in scr.get_children():
		if c is ScrollContainer:
			return c
	return null


func test_settings_on_a_phone_is_a_list_that_fits() -> void:
	var scr := _settings_screen()
	await wait_process_frames(3)
	assert_true(scr.section_list.visible)
	assert_eq(scr.section_buttons.size(), 8)
	assert_false(_scrolls(_page_scroll(scr)), "the list fits without scrolling")
	assert_true(_fits_across(scr))


func test_each_settings_section_fits_on_its_own_page() -> void:
	var scr := _settings_screen()
	for heading in scr.section_buttons:
		# About opens a screen of its own (tests/test_about.gd).
		if heading == XoriaSettingsScreen.ABOUT:
			continue
		scr.section_buttons[heading].pressed.emit()
		await wait_process_frames(3)
		assert_eq(scr.open_section, heading)
		assert_eq(scr._title.text, heading)
		assert_false(scr.section_list.visible)
		assert_false(_scrolls(_page_scroll(scr)), heading + " fits without scrolling")
		assert_true(_fits_across(scr), heading + " fits across")
		scr.go_back()
		assert_eq(scr.open_section, "", "Back returns to the list")


func test_back_from_the_list_leaves_settings() -> void:
	var scr := _settings_screen()
	watch_signals(scr)
	scr.open("Sound")
	scr.go_back()
	assert_signal_not_emitted(scr, "back_pressed")
	scr.go_back()
	assert_signal_emitted(scr, "back_pressed")


func test_wide_settings_shows_every_card() -> void:
	var scr := _settings_screen()
	scr.set_portrait(false)
	assert_false(scr.section_list.visible)
	for heading in scr._cards:
		assert_true(scr._cards[heading].visible, heading)
	assert_eq(scr._title.text, "Settings")


## Every button, switch, slider and text field on every screen is at least
## 44 px tall and wide (or as wide as its words), on a small phone.
func test_every_control_is_big_enough_to_tap() -> void:
	var main: Node = preload("res://game/main.tscn").instantiate()
	main.ask_name = false
	main.ask_rules = false
	add_child_autofree(main)
	var sc: XoriaScreens = main.screens
	sc.set_portrait(true)
	var small: Array[String] = []
	for s in sc.all_screens() + [sc.hud]:
		sc.show_screen(s if s != sc.hud else null)
		s.visible = true
		await wait_process_frames(2)
		_small_targets(s, small)
		if s == sc.settings:
			for h in sc.settings.section_buttons:
				sc.settings.open(h)
				await wait_process_frames(2)
				_small_targets(s, small)
			sc.settings.open("")
		if s == sc.new_game:
			sc.new_game.set_vs_computer(true)
			sc.new_game.open_rules_sheet()
			await wait_process_frames(2)
			_small_targets(s, small)
			sc.new_game.close_rules_sheet()
		s.visible = false
	assert_eq(small, [] as Array[String], "every target is at least 44 px")


func _small_targets(c: Node, out: Array[String]) -> void:
	if c is CanvasItem and not (c as CanvasItem).is_visible_in_tree():
		return
	var tappable := c is BaseButton or c is XoriaSwitch or c is Slider or c is LineEdit
	if tappable and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
		var sz := (c as Control).size
		if sz.y < XoriaUI.MIN_TOUCH - 0.5 or sz.x < XoriaUI.MIN_TOUCH - 0.5:
			out.append("%s %s (%s)" % [c.get_class(), sz, c.get_path()])
		return
	for ch in c.get_children():
		_small_targets(ch, out)


func test_nearby_looking_tag_stays_on_one_line() -> void:
	var scr := XoriaNearbyScreen.new()
	_host(scr)
	scr.set_portrait(true)
	await wait_process_frames(3)
	var tag := scr.looking_label
	assert_gt(tag.size.x, tag.size.y, "wider than tall: one line")
	assert_lt(tag.size.y, 30.0)


func test_a_switch_flips_from_the_keyboard() -> void:
	var sw := XoriaSwitch.new()
	_host(sw)
	watch_signals(sw)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	sw._gui_input(ev)
	assert_true(sw.on)
	assert_signal_emitted_with_parameters(sw, "toggled", [true])
	assert_eq(sw.focus_mode, Control.FOCUS_ALL)
	sw.disabled = true
	sw._gui_input(ev)
	assert_true(sw.on, "a disabled switch stays put")


## Every level's name (Thunderhead is the longest) sits inside its own card,
## so no name runs into the next card, at normal and at the largest text.
func _assert_level_names_fit(ng: XoriaNewGameScreen) -> void:
	var cards: Array[Rect2] = []
	for card in ng.level_cards:
		var head: Label = card.get_meta("head")
		var r := card.get_global_rect()
		var text_w := head.get_minimum_size().x
		assert_lte(text_w, r.size.x - 4.0, "%s fits its card" % head.text)
		cards.append(r)
	for i in cards.size():
		for j in range(i + 1, cards.size()):
			assert_false(cards[i].grow(-0.5).intersects(cards[j].grow(-0.5)),
				"cards %d and %d do not overlap" % [i, j])


func test_long_level_names_fit_a_small_phone() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	ng.set_vs_computer(true)
	await wait_process_frames(3)
	_assert_level_names_fit(ng)
	var y := ng.level_cards[0].get_global_rect().position.y
	for card in ng.level_cards:
		assert_almost_eq(card.get_global_rect().position.y, y, 0.5, "all five in one row")
	assert_true(_fits_across(ng), "nothing pokes out at the side")


func test_long_level_names_fit_with_larger_text() -> void:
	# Larger text draws the whole UI bigger by shrinking its base size.
	XoriaUI.text_scale = 1.3
	var ng := XoriaNewGameScreen.new()
	var host := _host(ng)
	host.size = (SMALL / 1.3).round()
	ng.set_portrait(true)
	ng.set_vs_computer(true)
	ng.fit_text()
	await wait_process_frames(3)
	_assert_level_names_fit(ng)
	assert_lte(_widest(ng), host.size.x + 1.0, "nothing pokes out at the side")
	XoriaUI.text_scale = 1.0



## Achievements on a small phone with the largest text: the title clears the
## Back button, the two tabs fit across, and no tile breaks a long name such
## as Stormbreaker in the middle of the word.
func test_achievements_fit_a_small_phone_with_larger_text() -> void:
	XoriaUI.text_scale = 1.3
	var screen := XoriaAchievementsScreen.new()
	var host := _host(screen)
	host.size = (SMALL / 1.3).round()
	screen.set_portrait(true)
	screen.show_achievements(XoriaAchievements.new())
	await wait_process_frames(3)
	var title := screen._title
	var text_w := title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, title.get_theme_font_size("font_size")).x
	var title_left := title.get_global_rect().get_center().x - text_w * 0.5
	assert_gt(title_left, screen.back_button.get_global_rect().end.x, "the title clears Back")
	assert_gte(title.get_theme_font_size("font_size"), 24, "display type stays 24 or above")
	assert_lte(_widest(screen), host.size.x + 1.0, "nothing pokes out at the side")
	for id in screen.tiles:
		var t: Label = screen.tiles[id].get_meta("title")
		var words := t.text.split(" ", false).size()
		assert_lte(t.get_line_count(), words, "%s keeps its words whole" % t.text)
	XoriaUI.text_scale = 1.0


func test_the_mark_in_a_player_chip_sits_on_a_circle() -> void:
	var hud := XoriaHud.new()
	_host(hud)
	for chip in hud.chips:
		chip.name_label.text = "Player"
		chip.status_label.text = "Your move"
		chip.reset_size()
	await wait_process_frames(3)
	for chip in hud.chips:
		var disc: Control = chip.icon.get_parent()
		assert_eq(disc.size.x, disc.size.y, "the dark disc is as wide as it is tall")
		var pill: Rect2 = chip.get_global_rect()
		var r := disc.get_global_rect()
		var side_gap := r.position.x - pill.position.x if chip.seat == 0 else pill.end.x - r.end.x
		assert_almost_eq(r.position.y - pill.position.y, side_gap, 0.5, "same gap above as beside")
		assert_almost_eq(pill.end.y - r.end.y, side_gap, 0.5, "same gap below as beside")
