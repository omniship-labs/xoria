extends GutTest
## Game over (issue #19): each ending reaches the screen, and Rematch starts a
## clean game with the other player first.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")

var main: Node


func before_each() -> void:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	add_child_autofree(main)
	main.rig.flights_enabled = false
	main.start_game(0)


## Plays seeded random moves until the game ends with the wanted result.
func play_to_end(want: int) -> bool:
	for s in 400:
		main.start_game(0)
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		while not main.session.board().is_over():
			main.play_view.release_hold()
			var legal: PackedInt32Array = main.session.board().legal_moves()
			main.session.play(legal[rng.randi_range(0, legal.size() - 1)])
		if main.session.board().winner == want:
			return true
	return false


func reaches_game_over(want: int) -> void:
	assert_true(play_to_end(want), "found a game ending in %d" % want)
	assert_true(main.play_view.locked, "no moves after the game ends")
	assert_ne(main.screens.current, main.screens.game_over, "the ending plays first")
	await wait_seconds(XoriaPlayView.GAME_WIN_SECONDS + 0.3)
	assert_eq(main.screens.current, main.screens.game_over)


func test_cross_win_reaches_game_over() -> void:
	await reaches_game_over(R.CROSS)
	assert_eq(main.screens.game_over.result_label.get_parsed_text(), "Player 1 wins")


func test_ring_win_reaches_game_over() -> void:
	await reaches_game_over(R.RING)
	assert_eq(main.screens.game_over.result_label.get_parsed_text(), "Player 2 wins")


func test_draw_reaches_game_over() -> void:
	await reaches_game_over(R.TIED)
	assert_eq(main.screens.game_over.result_label.get_parsed_text(), "A draw")


func test_rematch_is_clean_with_the_other_player_first() -> void:
	assert_true(play_to_end(R.CROSS))
	main.play_view.finish_now()
	assert_eq(main.screens.current, main.screens.game_over)
	main.screens.game_over.rematch_pressed.emit()
	assert_null(main.screens.current)
	assert_eq(main.session.record.move_count(), 0)
	assert_eq(main.session.seat_to_move(), 1, "Player 2 starts")
	assert_eq(main.play_view.marks.count(), 0)
	assert_false(main.play_view.locked)
	for land in 9:
		assert_null(main.play_view.land_results.great_mark(land))
		assert_eq(main.world.get_land_state(land).z, 0.0)


func test_no_replay_button_yet() -> void:
	var names := []
	for b in main.screens.game_over.find_children("*", "Button", true, false):
		names.append(b.text)
	assert_false(names.has("Replay"))
	assert_true(names.has("Rematch"))
	assert_true(names.has("Menu"))


## The headline's halo stands out from its letters in both looks: a light
## halo round dark letters in the morning, a dark one round cream at night.
func test_headline_halo_contrasts_with_its_letters_in_both_themes() -> void:
	var was_dark := XoriaPalette.dark
	for dark in [false, true]:
		XoriaUI.apply_theme(dark)
		var go := XoriaGameOverScreen.new()
		add_child_autofree(go)
		go.show_result(XoriaRules.CROSS, 0, [3, 0] as Array[int])
		var text: Color = go.result_label.get_theme_color("default_color")
		var halo: Color = go.result_label.get_theme_color("font_shadow_color")
		assert_gt(absf(text.get_luminance() - halo.get_luminance()), 0.5, "dark=%s" % dark)
		var dtext: Color = go.detail_label.get_theme_color("font_color")
		var dhalo: Color = go.detail_label.get_theme_color("font_shadow_color")
		assert_gt(absf(dtext.get_luminance() - dhalo.get_luminance()), 0.5, "detail, dark=%s" % dark)
		var pill := go.detail_label.get_theme_stylebox("normal") as StyleBoxFlat
		assert_not_null(pill, "detail sits on a pill, dark=%s" % dark)
		if pill:
			assert_gt(absf(dtext.get_luminance() - pill.bg_color.get_luminance()), 0.5, "pill, dark=%s" % dark)
	XoriaUI.apply_theme(was_dark)


## The line under a win names the row in a few words and fits one line on
## a phone; a draw gives the lands on a second line.
func test_detail_lines_are_short() -> void:
	var go := XoriaGameOverScreen.new()
	add_child_autofree(go)
	var board := XoriaBoard.new()
	board.winning_lands = 0b111000000
	go.show_result(XoriaRules.CROSS, 0, [3, 0] as Array[int], board)
	assert_eq(go.detail_label.text, "Three lands in a row, across the bottom")
	go.show_result(XoriaRules.TIED, -1, [4, 4] as Array[int])
	assert_eq(go.detail_label.text, "Every land is full, no three in a row\nLands won: 4 to 4")


const COMPUTERS := ["Wisp", "Mist", "Nimbus", "Thunderhead", "Mirrow"]


## A Game over screen of its own on a phone screen of this size.
func _on_phone(screen: Vector2) -> XoriaGameOverScreen:
	var host := Control.new()
	host.size = screen
	host.theme = XoriaUI.theme()
	add_child_autofree(host)
	var go := XoriaGameOverScreen.new()
	host.add_child(go)
	go.set_portrait(true)
	return go


## Nothing in the headline or the panel is wider than the screen, or off
## centre.
func _assert_fits(go: XoriaGameOverScreen, screen: Vector2, what: String) -> void:
	assert_lt(float(go.result_label.get_content_width()), screen.x - 31.0, "%s: headline" % what)
	assert_almost_eq(go._top.size.x, screen.x, 0.5, "%s: the top keeps the screen's width" % what)
	assert_almost_eq(go._dock.size.x, screen.x, 0.5, "%s: so does the panel" % what)
	var pill := go.detail_label.get_global_rect()
	assert_almost_eq(pill.get_center().x, screen.x * 0.5, 1.0, "%s: the line is centred" % what)
	assert_true(pill.position.x >= 15.0 and pill.end.x <= screen.x - 15.0, "%s: the line fits" % what)
	var taken := go.header_px() + go.panel_px()
	assert_lt(taken, screen.y * (0.75 if screen.x > 350.0 else 0.78), "%s: room left for the world" % what)


## Every headline fits, from an ordinary phone down to an iPhone SE's width
## with the largest text, and with the longest names a friend can have.
func test_every_headline_fits_a_phone() -> void:
	var board := XoriaBoard.new()
	board.winning_lands = 0b001010100
	var names: Array = COMPUTERS + ["Player 2", "W".repeat(XoriaPlayerNames.MAX_LENGTH), "A [b] name"]
	for screen: Vector2 in [Vector2(390, 700), Vector2(390, 844), Vector2(300, 538)]:
		var go := _on_phone(screen)
		for who: String in names:
			go.seat_names = ["You", who]
			go.show_result(R.RING, 1, [2, 3] as Array[int], board, 1)
			go.show_tally({"wins": 12, "losses": 10, "ties": 3, "streak": 0}, "You", who)
			await wait_process_frames(3)
			_assert_fits(go, screen, "%s at %s" % [who, screen])
			var said := go.result_label.get_parsed_text().replace("\n", " ")
			if "…" in said:
				assert_eq(who, names[-2], "only the widest name possible is cut short")
			else:
				assert_eq(said, "%s wins" % who)
		go.show_result(R.TIED, -1, [4, 4] as Array[int])
		await wait_process_frames(3)
		_assert_fits(go, screen, "a draw at %s" % screen)


## A computer's name takes the computers' colour whichever mark it plays; a
## person's keeps their mark's.
func test_a_computers_name_has_its_own_colour() -> void:
	var go := _on_phone(Vector2(390, 844))
	go.seat_names = ["You", "Wisp"]
	go.computer_seat = 1
	go.show_tally({"wins": 1, "losses": 1, "ties": 0, "streak": 0}, "You", "Wisp")
	var bot := XoriaPalette.COMPUTER.to_html(false)
	for mark in [R.CROSS, R.RING]:
		go.show_result(mark, 1, [2, 3] as Array[int])
		assert_string_contains(go.result_label.text, "[color=#%s]Wisp" % bot)
		go.show_result(mark, 0, [3, 2] as Array[int])
		assert_string_contains(go.result_label.text,
			"[color=#%s]You" % XoriaPalette.colour_of(mark).to_html(false))
	assert_string_contains(go.tally_label.text, "[color=#%s]Wisp" % bot)
	go.computer_seat = -1
	go.show_result(R.RING, 1, [2, 3] as Array[int])
	assert_false(bot in go.result_label.text, "a friend called Wisp is still a person")


## The world is framed between the headline and the panel as they really are.
func test_the_world_gets_the_room_between() -> void:
	await reaches_game_over(R.CROSS)
	await wait_process_frames(3)
	var go: XoriaGameOverScreen = main.screens.game_over
	assert_almost_eq(main.rig.extra_top_px, go.header_px() + main.GAME_OVER_GAP_PX, 0.5)
	assert_almost_eq(main.rig.extra_bottom_px, go.panel_px() + main.GAME_OVER_GAP_PX, 0.5)
	assert_almost_eq(main.rig.top_share() * main.rig.get_viewport().get_visible_rect().size.y,
		minf(main.rig.extra_top_px, main.rig.get_viewport().get_visible_rect().size.y * 0.4), 0.5,
		"the headline's own height, not the play view's chips")
