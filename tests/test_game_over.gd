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
