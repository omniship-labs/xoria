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


func test_new_game_fits_a_small_phone_against_the_computer() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.set_portrait(true)
	ng.set_vs_computer(true)
	await wait_process_frames(3)
	assert_false(_scrolls(ng._scroll), "nothing to scroll, level cards included")
	assert_true(_fits_across(ng), "five level cards fit across")
	assert_true(ng.level_line.visible, "the chosen level's line shows under the cards")
	ng.level_cards[0].button_pressed = true
	assert_eq(ng.level_line.text, "Beginner: Learning the rules")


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
	assert_eq(ng.who_segments[0].text, "Two players")
	assert_eq(ng.who_segments[0].accessibility_name, "Two players on this device")
	ng.set_portrait(false)
	assert_eq(ng.who_segments[0].text, "Two players on this device")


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
	assert_eq(scr.section_buttons.size(), 6)
	assert_false(_scrolls(_page_scroll(scr)), "the list fits without scrolling")
	assert_true(_fits_across(scr))


func test_each_settings_section_fits_on_its_own_page() -> void:
	var scr := _settings_screen()
	for heading in scr.section_buttons:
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
