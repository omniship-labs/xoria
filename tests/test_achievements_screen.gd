extends GutTest
## The Achievements screen (issue #331): opened from the title, a badge per
## achievement with the hidden one kept secret, win rates, and on a phone three
## tabs that fit a small screen with no scrolling.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")
const PATH := "user://test_achievements_screen.json"
const BOARD := "user://test_achievements_screen_scores.json"
const SETTINGS := "user://test_achievements_screen.cfg"


func before_each() -> void:
	_clean()


func after_all() -> void:
	_clean()


func _clean() -> void:
	for p in [PATH, BOARD, SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _over(winner: int, cross_lands: Array = [], ring_lands: Array = []) -> XoriaBoard:
	var b := XoriaBoard.new_game()
	for land in cross_lands:
		b.land_owner[land] = R.CROSS
	for land in ring_lands:
		b.land_owner[land] = R.RING
	b.winner = winner
	b.moves.resize(40)
	return b


## Some achievements earned: First win, Beat Casual, three lands, two friends.
func _some() -> XoriaAchievements:
	var a := XoriaAchievements.load_from(PATH)
	a.record_game(XoriaScoreboard.computer_key(XoriaComputerLevels.Level.CASUAL), _over(R.CROSS, [0, 1, 2], [3]), R.CROSS)
	a.record_game(XoriaScoreboard.friend_key("aaaa0000aaaa0000"), _over(R.RING, [], [0]), R.CROSS, true)
	a.record_game(XoriaScoreboard.friend_key("bbbb1111bbbb1111"), _over(R.TIED), R.CROSS)
	return a


func _screen(size: Vector2, portrait: bool) -> XoriaAchievementsScreen:
	var host := Control.new()
	host.size = size
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var s := XoriaAchievementsScreen.new()
	host.add_child(s)
	s.set_portrait(portrait)
	return s


func test_the_title_opens_it_and_back_returns() -> void:
	var main: Node = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	main.scoreboard_path = BOARD
	main.achievements_path = PATH
	add_child_autofree(main)
	main.rig.flights_enabled = false
	main.screens.title.achievements_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.achievements)
	assert_eq(main.screens.achievements.achievements, main.achievements)
	main.screens.achievements.back_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.title)


func test_leaderboards_button_only_where_there_are_boards_to_open() -> void:
	for portrait: bool in [false, true]:
		var s := _screen(Vector2(320, 568) if portrait else Vector2(1280, 720), portrait)
		assert_false(s.leaderboards_button.visible, "no store, no button")
		s.show_leaderboards_button(true)
		watch_signals(s)
		s.leaderboards_button.pressed.emit()
		assert_signal_emitted(s, "leaderboards_pressed")
		var r := s.leaderboards_button.get_rect()
		assert_eq(r.end.x, s.size.x - s.back_button.position.x, "opposite Back")
		assert_eq(r.position.y, s.back_button.position.y)
		if portrait:
			assert_false(r.intersects(s._title.get_rect()), "clear of the title")


func test_a_badge_per_achievement_with_earned_ones_marked() -> void:
	var s := _screen(Vector2(1280, 720), false)
	s.show_achievements(_some())
	assert_eq(s.tiles.size(), XoriaAchievements.LIST.size())
	var first: XoriaAchievementBadge = s.tiles["first_win"].get_meta("badge")
	assert_true(first.earned)
	assert_false((s.tiles["beat_expert"].get_meta("badge") as XoriaAchievementBadge).earned)
	assert_eq(s.count_label.text, "4 of 21 earned", "First win, Through the mist, Empty-handed, Nobody's land")
	assert_eq(s.tiles["every_land"].get_meta("progress").text, "3 of 9")
	assert_eq(s.tiles["ten_friends"].get_meta("progress").text, "2 of 10")
	assert_eq(s.tiles["first_win"].accessibility_name, "First win, earned")
	assert_eq(s.tiles["every_land"].accessibility_name, "All nine lands, not yet, 3 of 9")


func test_games_and_exploring_take_turns() -> void:
	for portrait: bool in [false, true]:
		var s := _screen(Vector2(390, 700) if portrait else Vector2(1280, 720), portrait)
		var a := _some()
		a.earn("first_steps")
		a.add_walk("lands", 4)
		s.show_achievements(a)
		s.on_shown()
		var switch: Array[Button] = s.tabs if portrait else s.group_tabs
		assert_true(switch[0].is_visible_in_tree())
		assert_true(s.tiles["first_win"].is_visible_in_tree())
		assert_false(s.tiles["first_steps"].is_visible_in_tree())
		switch[1].button_pressed = true
		switch[1].pressed.emit()
		assert_false(s.tiles["first_win"].is_visible_in_tree())
		assert_true(s.tiles["first_steps"].is_visible_in_tree())
		assert_eq(s.detail_title.text, "First steps", "what is described is on show")
		assert_eq(s.tiles["wanderer"].get_meta("progress").text, "1 of 9")
		switch[0].button_pressed = true
		switch[0].pressed.emit()
		assert_eq(s.detail_title.text, "First win")


func test_humble_pie_is_a_secret_until_earned() -> void:
	var s := _screen(Vector2(1280, 720), false)
	var a := _some()
	s.show_achievements(a)
	var tile: Button = s.tiles["humble_pie"]
	assert_eq(tile.get_meta("title").text, "Secret")
	assert_eq((tile.get_meta("badge") as XoriaAchievementBadge).id, XoriaAchievementsScreen.SECRET)
	tile.button_pressed = true
	assert_eq(s.detail_title.text, "Secret")
	assert_false("Beginner" in s.detail_text.text or "Wisp" in s.detail_text.text,
		"the description gives nothing away")
	a.record_game(XoriaScoreboard.computer_key(XoriaComputerLevels.Level.BEGINNER), _over(R.RING), R.CROSS)
	s.show_achievements(a)
	assert_eq(tile.get_meta("title").text, "Humble pie")
	assert_eq(s.detail_title.text, "Humble pie")
	assert_eq(s.count_label.text, "5 of 22 earned", "once found it counts")


func test_tapping_a_badge_describes_it() -> void:
	var s := _screen(Vector2(1280, 720), false)
	s.show_achievements(_some())
	assert_eq(s.detail_title.text, "First win", "the first one is described to start")
	s.tiles["every_land"].button_pressed = true
	assert_eq(s.detail_title.text, "All nine lands")
	assert_eq(s.detail_text.text, "Win each of the nine lands at least once. 3 of 9 so far.")
	s.tiles["beat_casual"].button_pressed = true
	assert_true(s.detail_text.text.ends_with("Earned."))


func test_win_rates_for_friends_and_each_level() -> void:
	var s := _screen(Vector2(1280, 720), false)
	s.show_achievements(_some())
	assert_eq(s.rate_rows["friends"].of.text, "0 of 2 won")
	assert_eq(s.rate_rows["friends"].pct.text, "0%")
	assert_eq(s.rate_rows["casual"].pct.text, "100%")
	assert_eq(s.rate_rows["casual"].of.text, "1 of 1 won")
	assert_eq(s.rate_rows["expert"].of.text, "No games yet")
	assert_eq(s.rate_rows["expert"].pct.text, "")
	s.show_achievements(null)
	assert_eq(s.count_label.text, "0 of 21 earned", "a fresh device")


func test_wide_screens_show_both_cards_phones_show_tabs() -> void:
	var wide := _screen(Vector2(1280, 720), false)
	wide.show_achievements(_some())
	assert_false(wide.tabs[0].get_parent().get_parent().visible, "no tabs on a wide screen")
	assert_true(wide.tiles["first_win"].is_visible_in_tree())
	assert_true(wide.rate_rows["casual"].bar.is_visible_in_tree())
	var phone := _screen(Vector2(390, 700), true)
	phone.show_achievements(_some())
	phone.on_shown()
	assert_true(phone.tiles["first_win"].is_visible_in_tree())
	assert_false(phone.rate_rows["casual"].bar.is_visible_in_tree())
	phone.tabs[2].pressed.emit()
	phone.tabs[2].button_pressed = true
	phone.show_tab(2)
	assert_false(phone.tiles["first_win"].is_visible_in_tree())
	assert_true(phone.rate_rows["casual"].bar.is_visible_in_tree())


func test_each_phone_tab_fits_a_small_phone_without_scrolling() -> void:
	var phone := _screen(Vector2(390, 694), true)
	phone.show_achievements(_some())
	for tab in [0, 1, 2]:
		phone.show_tab(tab)
		await wait_process_frames(3)
		var lowest := 0.0
		for c in [phone.detail_text, phone.rate_rows["mirrow"].bar]:
			if c.is_visible_in_tree():
				lowest = maxf(lowest, c.get_global_rect().end.y)
		assert_gt(lowest, 0.0)
		assert_lte(lowest, 694.0, "tab %d ends inside the screen" % tab)
		for id in phone.tiles:
			var t: Control = phone.tiles[id]
			if t.is_visible_in_tree():
				assert_gte(t.size.y, 44.0, "touch targets stay 44 px")
				assert_gte(t.size.x, 44.0)


## A finger dragged over a tile or over a card scrolls a screen too short for
## the cards (the web build on a phone).
func test_dragging_a_finger_over_the_cards_scrolls_them() -> void:
	var s := _screen(Vector2(393, 480), true)
	# In a viewport of its own, where nothing of the test runner is in the way.
	var view := SubViewport.new()
	view.size = Vector2i(393, 480)
	add_child_autofree(view)
	s.get_parent().reparent(view, false)
	await wait_physics_frames(4)
	var scroll: ScrollContainer = s._scroll
	assert_gt(scroll.get_v_scroll_bar().max_value, scroll.size.y, "too tall for this screen")
	for from: Control in [s.tiles[s.tiles.keys()[4]], s.count_label]:
		scroll.scroll_vertical = 0
		await wait_physics_frames(2)
		var at := from.get_global_rect().get_center()
		_drag(view, at, at - Vector2(0, 120))
		await wait_physics_frames(2)
		assert_gt(scroll.scroll_vertical, 0, "dragging on %s" % from.get_class())
	assert_eq(s.selected, s.tiles.keys()[0], "a drag is not a tap")


func _drag(view: Viewport, from: Vector2, to: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.pressed = true
	down.position = from
	view.push_input(down)
	var last := from
	for i in 6:
		var move := InputEventScreenDrag.new()
		move.position = from.lerp(to, (i + 1) / 6.0)
		move.relative = move.position - last
		last = move.position
		view.push_input(move)
	var up := InputEventScreenTouch.new()
	up.position = to
	view.push_input(up)
