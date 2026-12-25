extends GutTest
## A phone held sideways gets the wide layouts on a short base (about 480
## tall), so text keeps its size. Every menu fits it without scrolling; the
## narrowest is an iPhone SE sideways, 854 by 480.

const SIDE := Vector2(854, 480)
## A desktop window, for going back to the wide layout.
const WIDE := Vector2(1280, 720)


func _host(screen: Control) -> Control:
	var host := Control.new()
	host.size = SIDE
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(screen)
	return host


## The furthest bottom and right edge of anything showing.
func _reach(c: Node) -> Vector2:
	var r := Vector2.ZERO
	if c is Control and (c as Control).is_visible_in_tree():
		var end := (c as Control).get_global_rect().end
		r = Vector2(maxf(r.x, end.x), maxf(r.y, end.y))
	for ch in c.get_children():
		var e := _reach(ch)
		r = Vector2(maxf(r.x, e.x), maxf(r.y, e.y))
	return r


func _fits(screen: Control, what: String) -> void:
	var r := _reach(screen)
	assert_lte(r.y, SIDE.y + 1.0, what + " fits the height")
	assert_lte(r.x, SIDE.x + 1.0, what + " fits across")


func test_new_game_fits_for_two_players_and_against_the_computer() -> void:
	var ng := XoriaNewGameScreen.new()
	_host(ng)
	ng.settings = XoriaSettings.new()
	ng.set_portrait(false)
	ng.set_short(true)
	ng.set_vs_computer(false)
	await wait_process_frames(3)
	_fits(ng, "two players")
	ng.set_vs_computer(true)
	await wait_process_frames(3)
	_fits(ng, "against the computer")
	assert_true(ng.rules_row.visible, "the rules fold into a row")
	assert_true(ng.back_button.is_visible_in_tree() and ng.start_button.is_visible_in_tree())
	assert_false(ng._back_icon.visible, "one Back, beside Start")
	assert_eq(ng.who_segments[0].text, "The computer", "room for the full words")
	ng.open_rules_sheet()
	await wait_process_frames(3)
	_fits(ng, "the rules sheet")


func test_new_game_goes_back_to_the_wide_layout() -> void:
	var ng := XoriaNewGameScreen.new()
	var host := _host(ng)
	ng.set_short(true)
	host.size = WIDE
	ng.set_short(false)
	assert_false(ng.rules_row.visible)
	assert_true(ng._back_icon.visible)
	assert_eq(ng._buttons.get_parent(), ng._col, "Back and Start under the panel again")


func test_settings_is_a_list_of_sections_two_across() -> void:
	var scr := XoriaSettingsScreen.new()
	_host(scr)
	scr.show_settings(XoriaSettings.new())
	scr.set_short(true)
	await wait_process_frames(3)
	assert_true(scr.section_list.visible)
	assert_eq(scr._list_grid.columns, 2)
	_fits(scr, "the list")
	for heading in scr.section_buttons:
		scr.open(heading)
		await wait_process_frames(3)
		_fits(scr, heading)
	scr.go_back()
	assert_eq(scr.open_section, "", "Back returns to the list")
	(scr.get_parent() as Control).size = WIDE
	scr.set_short(false)
	assert_false(scr.section_list.visible, "wide screens show every card")


func test_how_to_play_puts_the_picture_beside_the_words() -> void:
	var r := XoriaRulesScreen.new()
	_host(r)
	r.set_portrait(false)
	r.set_short(true)
	await wait_process_frames(3)
	_fits(r, "How to play")
	assert_eq(r.diagram().get_parent(), r._body)
	assert_lt(r.diagram().get_global_rect().end.x, r._text.get_global_rect().position.x, "picture on the left")
	r.set_short(false)
	assert_eq(r.diagram().get_parent(), r._col, "stacked again on wide screens")


func test_paused_fits() -> void:
	var m := XoriaMenuScreen.new()
	_host(m)
	m.set_short(true)
	await wait_process_frames(3)
	var bar := m.scroll.get_v_scroll_bar()
	assert_lte(bar.max_value, bar.page + 1.0, "nothing to scroll")


func test_screens_pass_the_short_layout_on() -> void:
	var screens := XoriaScreens.new()
	add_child_autofree(screens)
	await wait_process_frames(1)
	screens.set_portrait(false, true)
	assert_true(screens.short)
	assert_true(screens.settings._short)
	assert_true(screens.new_game._short)
	screens.set_portrait(true, true)
	assert_false(screens.short, "upright is never short")
	assert_false(screens.new_game._short)
