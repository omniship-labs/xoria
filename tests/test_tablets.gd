extends GutTest
## Tablets (iPad and Android), upright and in resized windows: the screens
## keep their wide layouts, and the in-game controls stay clear of each other.

const UPRIGHT := Vector2(758, 1100)


func _host(screen: Control, size: Vector2) -> Control:
	var host := Control.new()
	host.size = size
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	host.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return host


func test_screens_keep_the_wide_layouts_on_an_upright_tablet() -> void:
	var screens := XoriaScreens.new()
	add_child_autofree(screens)
	await wait_process_frames(1)
	screens.set_portrait(true, false, true)
	assert_true(screens.portrait)
	assert_true(screens.big)
	assert_false(screens.new_game._portrait, "New game in a panel, not edge to edge")
	assert_false(screens.hud._portrait)
	screens.set_portrait(true)
	assert_false(screens.big)
	assert_true(screens.new_game._portrait, "a phone keeps its own layouts")


func test_the_play_controls_never_overlap() -> void:
	# Upright tablets, a square window, and both with the largest text.
	for size: Vector2 in [UPRIGHT, Vector2(938, 1251), Vector2(764, 720), UPRIGHT / 1.3, Vector2(764, 720) / 1.3]:
		var hud := XoriaHud.new()
		_host(hud, size)
		hud.set_portrait(false)
		var session := XoriaGameSession.new()
		session.set_computer(XoriaComputerLevels.Level.EXPERT)
		session.start(0)
		hud.refresh(session, false)
		hud.swap_button.visible = true
		await wait_process_frames(3)
		var parts: Array[Control] = [hud.chips[0], hud.chips[1], hud.map_box, hud.left_row, hud.view_button, hud.swap_button]
		for i in parts.size():
			for j in range(i + 1, parts.size()):
				assert_false(parts[i].get_global_rect().intersects(parts[j].get_global_rect()),
					"%s: %d and %d apart" % [size, i, j])


func test_a_line_of_help_clears_the_buttons() -> void:
	var speech := XoriaSpeech.new()
	_host(speech, UPRIGHT)
	speech.allowed = true
	speech.say("", "Player 2 played the top field, so Player 1 plays in the top land.")
	await wait_process_frames(3)
	assert_lt(speech._panel.get_global_rect().end.y, UPRIGHT.y - 24.0 - 44.0, "above the corner buttons")


func test_settings_lists_its_sections_on_a_narrow_tablet() -> void:
	var s := XoriaSettingsScreen.new()
	var host := _host(s, UPRIGHT)
	s.show_settings(XoriaSettings.new())
	await wait_process_frames(3)
	assert_true(s.section_list.visible, "the list, as the two columns don't fit")
	s.open("Look")
	assert_false(s.section_list.visible)
	host.size = Vector2(1210, 834)
	await wait_process_frames(3)
	assert_false(s.section_list.visible, "turned: every card at once")
	assert_eq(s._grid.columns, 2)


func test_settings_stays_on_the_section_in_use_when_turned() -> void:
	var s := XoriaSettingsScreen.new()
	var host := _host(s, Vector2(1133, 744))
	s.show_settings(XoriaSettings.new())
	await wait_process_frames(3)
	s.text_size_segments[2].grab_focus()
	host.size = Vector2(1133, 744) / 1.3
	await wait_process_frames(3)
	assert_eq(s.open_section, "Accessibility", "larger text keeps the page it was chosen on")


func test_the_camera_follows_the_controls_not_the_shape() -> void:
	var rig: XoriaCameraRig = load("res://game/camera/camera_rig.tscn").instantiate()
	add_child_autofree(rig)
	await wait_process_frames(1)
	rig.stacked_controls = 1
	var stacked := rig.top_share()
	rig.stacked_controls = 0
	assert_lt(rig.top_share(), stacked, "side by side controls leave the world more room")


func test_level_names_stay_inside_their_cards() -> void:
	for scale: float in [1.0, 1.15, 1.3]:
		var ng := XoriaNewGameScreen.new()
		_host(ng, UPRIGHT / scale)
		ng.settings = XoriaSettings.new()
		ng.set_vs_computer(true)
		await wait_process_frames(3)
		for card in ng.level_cards:
			var head: Label = card.get_meta("head")
			assert_lte(head.get_minimum_size().x, card.size.x, "%s at text x%s" % [head.text, scale])


func test_explore_hints_clear_the_sticks() -> void:
	for size: Vector2 in [UPRIGHT, UPRIGHT / 1.3]:
		var ex := XoriaExploreScreen.new()
		_host(ex, size)
		ex.set_touch(true)
		await wait_process_frames(3)
		var stick := Rect2(ex.sticks.global_position + Vector2(0, ex.sticks.size.y - XoriaFlySticks.STICK),
			Vector2.ONE * XoriaFlySticks.STICK)
		assert_false(ex.hints.get_global_rect().intersects(stick), "%s" % size)


func test_game_over_leaves_the_island_half_of_a_low_screen() -> void:
	# An opened foldable and a small tablet held sideways.
	for room: Vector2 in [Vector2(1023, 720), Vector2(1133, 744), Vector2(1180, 820)]:
		var over := XoriaGameOverScreen.new()
		_host(over, room)
		over.set_portrait(false)
		over.seat_names = ["Player 1", "Player 2"]
		over.show_result(1, 0, [3, 2] as Array[int])
		over.show_tally({"wins": 1, "losses": 0, "ties": 0, "streak": 0})
		over.play_far_button.visible = true
		await wait_process_frames(3)
		assert_lt(over.header_px() + over.panel_px(), room.y * 0.55, "%s" % room)
