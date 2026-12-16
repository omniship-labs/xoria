extends GutTest
## Title, New game, Menu and How to play (issue #20): the flow between screens.

const MAIN := preload("res://game/main.tscn")

var main: Node


func before_each() -> void:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	add_child_autofree(main)


func test_opens_on_the_title() -> void:
	assert_eq(main.screens.current, main.screens.title)
	assert_false(main.in_game)


func test_title_to_new_game_to_play() -> void:
	main.screens.title.play_button.pressed.emit()
	assert_eq(main.screens.current, main.screens.new_game)
	main.screens.new_game.start_button.pressed.emit()
	assert_true(main.in_game)
	assert_null(main.screens.current)
	assert_eq(main.session.seat_to_move(), 0)


func test_player_two_can_start() -> void:
	main.screens.title.play_button.pressed.emit()
	main.screens.new_game.start_pressed.emit(1)
	assert_eq(main.session.seat_to_move(), 1)


func _seat_icon(ng: Node, seat: int) -> XoriaIcon:
	for child in ng._seat_buttons[seat].get_children():
		if child is XoriaIcon:
			return child
	return null


func test_who_starts_icons_follow_who_starts() -> void:
	var ng: Node = main.screens.new_game
	assert_eq(_seat_icon(ng, 0).kind, XoriaIcon.CROSS, "Player 1 starts: X")
	assert_eq(_seat_icon(ng, 1).kind, XoriaIcon.RING)
	var segs: Array = ng._seat_buttons
	segs[1].pressed.emit()
	assert_eq(_seat_icon(ng, 0).kind, XoriaIcon.RING)
	assert_eq(_seat_icon(ng, 1).kind, XoriaIcon.CROSS, "Player 2 starts: X")
	ng._first_seat = -1
	ng._show_seat_marks()
	assert_eq(_seat_icon(ng, 0).kind, XoriaIcon.UNKNOWN, "a coin toss: not known yet")
	assert_eq(_seat_icon(ng, 1).kind, XoriaIcon.UNKNOWN)


func test_menu_resume_restart_leave() -> void:
	main.start_game(0)
	main.session.play(40)
	main.open_menu()
	assert_eq(main.screens.current, main.screens.menu)
	main.screens.menu.resume_pressed.emit()
	assert_null(main.screens.current)
	main.open_menu()
	main.screens.menu.restart_pressed.emit()
	assert_eq(main.session.record.move_count(), 0, "restart is a clean game")
	main.open_menu()
	main.screens.menu.leave_pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_eq(main.play_view.marks.count(), 0)


func test_rules_has_five_steps_and_returns() -> void:
	main.start_game(0)
	main.open_menu()
	main.screens.menu.rules_pressed.emit()
	var rules: XoriaRulesScreen = main.screens.rules
	assert_eq(main.screens.current, rules)
	assert_eq(XoriaRulesScreen.STEPS.size(), 5)
	for i in 4:
		rules.show_step(rules.step + 1)
	assert_eq(rules.step, 4)
	rules.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.menu)
