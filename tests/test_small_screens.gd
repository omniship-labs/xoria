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
