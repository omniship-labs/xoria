extends GutTest
## Local two players (issue #22): whose turn, undo, the move list, and a full
## game from the title to a rematch.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")

var main: Node
var hud: XoriaHud


func before_each() -> void:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	add_child_autofree(main)
	main.rig.flights_enabled = false
	hud = main.screens.hud


func test_hud_shows_only_in_a_game() -> void:
	assert_false(hud.visible, "not on the title")
	main.start_game(0)
	assert_true(hud.visible)
	main.open_menu()
	assert_false(hud.visible, "not under the menu")
	main.close_menu()
	assert_true(hud.visible)


func test_whose_turn() -> void:
	main.start_game(0)
	assert_eq(hud.turn_text(), "Player 1")
	main.session.play(R.move_of(4, 4))
	assert_eq(hud.turn_text(), "Player 2")


func test_undo_button_takes_back_one_move() -> void:
	main.start_game(0)
	assert_true(hud.undo_button.disabled, "nothing to undo yet")
	main.session.play(R.move_of(4, 4))
	main.play_view.release_hold()
	assert_false(hud.undo_button.disabled)
	hud.undo_pressed.emit()
	assert_eq(main.session.record.move_count(), 0)
	assert_eq(main.play_view.marks.count(), 0)
	assert_eq(hud.turn_text(), "Player 1")


func test_undo_waits_while_a_mark_rises() -> void:
	main.start_game(0)
	main.session.play(R.move_of(4, 4))
	assert_true(main.play_view.locked)
	assert_true(hud.undo_button.disabled)
	main.undo()
	assert_eq(main.session.record.move_count(), 1)


func test_the_view_holds_on_a_new_mark_before_the_next_turn() -> void:
	main.start_game(0)
	main.session.play(R.move_of(4, 4))
	assert_true(main.play_view.locked)
	main.play_view._process(XoriaPlayView.PLACED_HOLD_SECONDS - 0.1)
	assert_true(main.play_view.locked, "still showing where the mark went")
	main.play_view._process(0.2)
	assert_false(main.play_view.locked, "then the next turn starts")


func test_a_click_or_tap_places_at_once() -> void:
	main.start_game(0)
	var mv := R.move_of(4, 4)
	main.play_view.choose(mv) # the first move picks a land first
	assert_eq(main.session.record.move_count(), 0, "picking a land isn't a move")
	main.play_view.choose(mv)
	assert_eq(main.session.record.move_count(), 1, "the mark is placed with no confirm step")
	assert_eq(main.play_view.preview_move, -1)


func test_hover_previews_without_placing() -> void:
	main.start_game(0)
	main.play_view.choose(R.move_of(4, 4))
	main.play_view.choose(R.move_of(4, 4))
	main.play_view.release_hold()
	var mv: int = main.session.board().legal_moves()[0]
	main.play_view.set_preview(mv)
	assert_eq(main.play_view.preview_move, mv)
	assert_eq(main.session.record.move_count(), 1, "a hover only shows the see-through mark")


func test_chips_show_whose_move() -> void:
	main.start_game(0)
	assert_eq(hud.chips[0].status_label.text, "Your move")
	assert_eq(hud.chips[1].status_label.text, "Waiting")
	main.session.play(R.move_of(4, 4))
	assert_eq(hud.chips[0].status_label.text, "Waiting")
	assert_eq(hud.chips[1].status_label.text, "Your move")


func test_move_list() -> void:
	main.start_game(0)
	main.session.play(R.move_of(4, 2))
	main.session.play(R.move_of(2, 0))
	var panel := hud.moves_panel
	hud.moves_button.button_pressed = true
	assert_true(panel.visible)
	assert_eq(panel.step, 2, "it opens on the latest move")
	assert_eq(panel.board_view.moves.size(), 2)
	assert_eq(panel.headline_label.text, "Move 2 · Player 2")
	assert_eq(panel.detail_label.text, "Top right land, top left. Player 1 goes to the top left land.")
	panel.bar.scrubbed.emit(1)
	assert_eq(panel.board_view.moves.size(), 1, "the board goes back with the bar")
	assert_eq(panel.board_view.board.field_owner(2, 0), R.NONE)
	main.refresh_hud()
	assert_eq(panel.step, 1, "a refresh leaves the move being looked at")
	main.play_view.release_hold()
	main.undo()
	assert_eq(panel.step, 1, "an undo shows the latest")
	panel.close_button.pressed.emit()
	assert_false(panel.visible)
	assert_false(hud.moves_button.button_pressed)


func test_move_list_says_what_a_move_won() -> void:
	main.start_game(0)
	# Cross takes the top left land with its top row.
	for mv in [[0, 0], [0, 4], [4, 1], [1, 0], [0, 1], [1, 3], [3, 2], [2, 0], [0, 2]]:
		assert_true(main.session.play(R.move_of(mv[0], mv[1])))
	hud.moves_button.button_pressed = true
	assert_eq(hud.moves_panel.headline_label.text, "Move 9 · Player 1 won a land!")
	assert_eq(hud.moves_panel.board_view.board.land_owner[0], R.CROSS)
	hud.moves_panel.show_step(8)
	assert_eq(hud.moves_panel.board_view.board.land_owner[0], R.NONE)


func test_the_game_plays_back() -> void:
	main.start_game(0)
	for mv in [[0, 0], [0, 4], [4, 1]]:
		main.session.play(R.move_of(mv[0], mv[1]))
	var panel := hud.moves_panel
	hud.moves_button.button_pressed = true
	panel.play_button.pressed.emit()
	assert_true(panel.is_playing())
	assert_eq(panel.step, 1, "from the latest it starts over")
	panel.advance()
	assert_eq(panel.step, 2)
	panel.advance()
	assert_eq(panel.step, 3)
	assert_false(panel.is_playing(), "it stops on the latest")
	panel.bar.size = Vector2(300, 44) # not laid out yet
	assert_eq(panel.bar.step_at(0.0), 1)
	assert_eq(panel.bar.step_at(panel.bar.size.x), 3)


func test_a_land_on_the_board_flies_there() -> void:
	main.start_game(0)
	main.session.play(R.move_of(4, 2))
	main.play_view.release_hold()
	hud.moves_button.button_pressed = true
	hud.moves_panel.board_view.land_tapped.emit(4)
	assert_true(main.play_view.away)
	assert_eq(main.play_view.looking, 4)
	assert_true(hud.moves_panel.visible, "it stays open on a wide screen")
	hud.set_portrait(true)
	hud.moves_panel.board_view.land_tapped.emit(4)
	assert_false(hud.moves_panel.visible, "it makes room for the land on a phone")


func test_full_game_from_title_to_rematch() -> void:
	# Title -> Play -> New game -> Play view, through the real buttons.
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_button.pressed.emit()
	assert_true(main.in_game)
	# Play a whole game through the play view, one click or tap per move.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var guard := 0
	while not main.session.board().is_over() and guard < 81:
		main.play_view.release_hold()
		var legal: PackedInt32Array = main.session.board().legal_moves()
		var mv := legal[rng.randi_range(0, legal.size() - 1)]
		if main.play_view.picking_land():
			main.play_view.choose(mv) # first tap picks the land
		main.play_view.choose(mv) # places
		guard += 1
		assert_eq(main.session.board().moves.size(), guard)
	assert_true(main.session.board().is_over())
	var b: XoriaBoard = main.session.board()
	var expected := "Draw" if b.winner == R.TIED \
		else "Player %d wins" % (main.session.seat_of(b.winner) + 1)
	assert_eq(hud.turn_text(), expected, "the bar shows the result, not a next turn")
	main.play_view.finish_now()
	assert_eq(main.screens.current, main.screens.game_over)
	assert_gt(main.rig.extra_bottom_px, 0.0, "the world sits above the Game over panel")
	assert_gt(main.rig.extra_top_px, 0.0, "and below its headline")
	assert_true(hud.visible == false, "Game over shows on its own")
	main.screens.game_over.rematch_pressed.emit()
	assert_eq(main.session.record.move_count(), 0)
	assert_eq(main.session.seat_to_move(), 1)
	assert_eq(hud.turn_text(), "Player 2")
	assert_eq(main.rig.extra_bottom_px, 0.0)
	assert_eq(main.rig.extra_top_px, 0.0)
