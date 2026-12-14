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


func test_choosing_a_move_shows_the_confirm_bar() -> void:
	main.start_game(0)
	assert_false(hud.confirm_bar.visible)
	var mv := R.move_of(4, 4)
	main.play_view.choose(mv, true) # the first move picks a land first
	assert_false(hud.confirm_bar.visible, "picking a land isn't a move")
	main.play_view.choose(mv, true)
	assert_eq(main.session.record.move_count(), 0, "a first click only chooses")
	assert_true(hud.confirm_bar.visible)
	assert_eq(hud.confirm_label.text, "Sends Player 2 to the middle")
	hud.cancel_pressed.emit()
	assert_false(hud.confirm_bar.visible)
	main.play_view.choose(mv, true)
	hud.place_pressed.emit()
	assert_eq(main.session.record.move_count(), 1)
	assert_false(hud.confirm_bar.visible)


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
	assert_eq(hud.move_list.item_count, 2)
	assert_eq(hud.move_list.get_item_text(0), "1.  Player 1  land 5, field 3")
	assert_eq(hud.move_list.get_item_text(1), "2.  Player 2  land 3, field 1")


func test_full_game_from_title_to_rematch() -> void:
	# Title -> Play -> New game -> Play view, through the real buttons.
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_button.pressed.emit()
	assert_true(main.in_game)
	# Play a whole game through the play view's two-step choice.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var guard := 0
	while not main.session.board().is_over() and guard < 81:
		main.play_view.release_hold()
		var legal: PackedInt32Array = main.session.board().legal_moves()
		var mv := legal[rng.randi_range(0, legal.size() - 1)]
		if main.play_view.picking_land():
			main.play_view.choose(mv, true) # first tap picks the land
		main.play_view.choose(mv, true) # preview
		assert_eq(main.session.board().moves.size(), guard, "a first tap never places")
		main.play_view.choose(mv, true) # confirm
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
