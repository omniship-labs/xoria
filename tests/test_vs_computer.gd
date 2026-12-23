extends GutTest
## Playing the computer (issue #41, feature 8): the choice on New game, the
## computer's turns, undo taking back both moves, and thinking that carries on
## after the app was in the background.

const R = preload("res://core/rules.gd")
const L = XoriaComputerLevels.Level
const MAIN := preload("res://game/main.tscn")
const PROFILE := "user://test_mirrow_profile.json"
const SETTINGS := "user://test_vs_computer_settings.cfg"


func before_each() -> void:
	DirAccess.remove_absolute(PROFILE)
	DirAccess.remove_absolute(SETTINGS)


func after_all() -> void:
	DirAccess.remove_absolute(PROFILE)
	DirAccess.remove_absolute(SETTINGS)


# --- The session -----------------------------------------------------------------

func _vs_computer(first_seat: int) -> XoriaGameSession:
	var s := XoriaGameSession.new()
	s.set_computer(L.BEGINNER)
	s.start(first_seat)
	return s


func test_computer_turn_follows_the_seats() -> void:
	var s := _vs_computer(0)
	assert_false(s.is_computer_turn(), "you start")
	s.play(R.move_of(4, 4))
	assert_true(s.is_computer_turn())
	s = _vs_computer(1)
	assert_true(s.is_computer_turn(), "the computer starts")


func test_undo_takes_back_your_move_and_the_answer() -> void:
	var s := _vs_computer(0)
	assert_false(s.can_undo(), "nothing to undo yet")
	s.play(R.move_of(4, 4))
	s.play(R.move_of(4, 0))
	assert_eq(s.undo_steps(), 2)
	assert_true(s.undo())
	assert_eq(s.record.move_count(), 0)
	assert_false(s.is_computer_turn())


func test_undo_while_the_computer_thinks_takes_back_your_move() -> void:
	var s := _vs_computer(0)
	s.play(R.move_of(4, 4))
	assert_eq(s.undo_steps(), 1)
	s.undo()
	assert_eq(s.record.move_count(), 0)


func test_undo_never_takes_back_the_computers_opening() -> void:
	var s := _vs_computer(1)
	s.play(R.move_of(4, 4)) # the computer
	assert_false(s.can_undo(), "you haven't moved yet")
	s.play(R.move_of(4, 0)) # you
	s.play(R.move_of(0, 4)) # the computer
	s.undo()
	assert_eq(s.record.move_count(), 1, "back to your move, the opening stays")
	assert_false(s.is_computer_turn())


func test_local_undo_is_still_one_move() -> void:
	var s := XoriaGameSession.new()
	s.start(0)
	s.play(R.move_of(4, 4))
	s.play(R.move_of(4, 0))
	s.undo()
	assert_eq(s.record.move_count(), 1)


func _vs_computer_swap(first_seat: int) -> XoriaGameSession:
	var s := XoriaGameSession.new()
	s.set_computer(L.BEGINNER)
	s.start(first_seat, {"swap_rule": true})
	return s


func test_you_may_swap_when_the_computer_opens() -> void:
	var s := _vs_computer_swap(1)
	assert_false(s.can_swap(), "not before the first cross")
	s.play(R.move_of(4, 4)) # the computer
	assert_true(s.can_swap(), "your turn, right after the first cross")
	assert_true(s.swap())
	assert_eq(s.seat_marks, [R.CROSS, R.RING] as Array[int], "you take the cross")
	assert_true(s.is_computer_turn(), "the computer, now ring, moves next")
	assert_eq(s.undo_steps(), 1, "Undo takes back your swap")
	s.play(R.move_of(4, 0)) # the computer, as ring
	assert_eq(s.undo_steps(), 2, "your swap and its answer")
	s.undo()
	assert_eq(s.record.move_count(), 1)
	assert_false(s.board().swapped)
	assert_eq(s.seat_marks, [R.RING, R.CROSS] as Array[int])
	assert_true(s.can_swap(), "you may choose again")


func test_the_computer_swaps_only_on_its_turn() -> void:
	var s := _vs_computer_swap(0)
	s.play(R.move_of(4, 4)) # you
	assert_false(s.can_swap(), "the swap is the computer's choice now")
	assert_false(s.swap())
	assert_true(s.computer_swap())
	assert_eq(s.seat_marks, [R.RING, R.CROSS] as Array[int], "it took the cross")
	assert_false(s.is_computer_turn(), "you, now ring, move next")
	assert_false(s.computer_swap(), "once only")
	assert_eq(s.undo_steps(), 2, "Undo takes back its swap and your opening")
	s.undo()
	assert_eq(s.record.move_count(), 0)
	assert_eq(s.seat_marks, [R.CROSS, R.RING] as Array[int])
	assert_false(s.is_computer_turn())


func test_after_its_swap_undo_goes_back_to_your_last_move() -> void:
	var s := _vs_computer_swap(0)
	s.play(R.move_of(4, 4)) # you
	s.computer_swap()
	s.play(R.move_of(4, 0)) # you, now ring
	s.play(R.move_of(0, 4)) # the computer, now cross
	assert_eq(s.undo_steps(), 2)
	s.undo()
	assert_eq(s.record.move_count(), 1)
	assert_true(s.board().swapped, "its swap stays")


func test_two_people_still_swap() -> void:
	var s := XoriaGameSession.new()
	s.start(0, {"swap_rule": true})
	s.play(40)
	assert_true(s.can_swap())
	assert_false(s.computer_swap(), "no computer here")
	assert_true(s.swap())


# --- The computer's turns ----------------------------------------------------------

func _turn(level: int, first_seat: int, budget: int = 0, threads: Variant = false) -> XoriaComputerTurn:
	var s := XoriaGameSession.new()
	s.set_computer(level)
	var t := XoriaComputerTurn.new(s)
	t.min_think_ms = 0
	t.budget_override_ms = budget
	t.use_thread = threads
	t.profile_path = PROFILE
	t.new_game(7)
	s.start(first_seat)
	return t


func _run(t: XoriaComputerTurn, frames: int = 2000) -> int:
	for i in frames:
		var mv := t.update(true)
		if mv >= 0:
			return mv
	return -1


func test_waits_on_your_turn() -> void:
	var t := _turn(L.BEGINNER, 0)
	assert_eq(t.update(true), -1)
	assert_false(t.is_thinking())
	assert_eq(t.session.record.move_count(), 0)


func test_plays_a_legal_move_on_its_turn() -> void:
	var t := _turn(L.BEGINNER, 1)
	var mv := _run(t)
	assert_true(mv >= 0)
	assert_eq(t.session.record.move_count(), 1)
	assert_false(t.is_thinking())
	assert_false(t.session.is_computer_turn())


func test_thinks_but_waits_to_place() -> void:
	var t := _turn(L.BEGINNER, 1)
	assert_eq(t.update(false), -1, "a flight or a rising mark holds the move")
	assert_true(t.is_thinking())
	assert_eq(t.session.record.move_count(), 0)
	assert_true(t.update(true) >= 0)


func test_thinks_for_a_moment_at_least() -> void:
	var t := _turn(L.BEGINNER, 1)
	t.min_think_ms = 150
	assert_eq(t.update(true), -1, "Beginner knows at once but still looks like it thinks")
	OS.delay_msec(170)
	assert_true(t.update(true) >= 0)


func test_every_level_answers_in_slices() -> void:
	for level in [L.BEGINNER, L.CASUAL, L.STRONG, L.EXPERT, L.MIRROW]:
		var t := _turn(level, 1, 30)
		assert_true(_run(t) >= 0, "level %d" % level)


func test_answers_on_a_thread() -> void:
	var t := _turn(L.STRONG, 1, 60, true)
	var mv := -1
	for i in 400:
		mv = t.update(true)
		if mv >= 0:
			break
		OS.delay_msec(5)
	assert_true(mv >= 0)


func test_cancel_drops_the_search() -> void:
	var t := _turn(L.EXPERT, 1, 5000)
	t.update(true)
	assert_true(t.is_thinking())
	t.cancel()
	assert_false(t.is_thinking())
	assert_null(t.task)
	assert_eq(t.session.record.move_count(), 0)


func test_thinking_resumes_after_the_background() -> void:
	var t := _turn(L.STRONG, 1, 40)
	t.update(true)
	var task := t.task
	var spent := t.player.time_spent_usec
	# In the background no frames come: nothing polls for a while.
	OS.delay_msec(120)
	assert_eq(t.player.time_spent_usec, spent, "a sliced search pauses with the frames")
	t.update(true)
	assert_same(t.task, task, "the same search carries on, it doesn't start over")
	assert_true(_run(t) >= 0)


func test_a_new_position_restarts_the_search() -> void:
	var t := _turn(L.EXPERT, 0, 5000)
	t.session.play(R.move_of(4, 4))
	t.update(true)
	var first := t.task
	t.session.undo()
	t.session.play(R.move_of(0, 0))
	t.update(true)
	assert_ne(t.task, first)
	t.cancel()


func test_the_computer_swaps_after_a_middle_opening() -> void:
	var s := XoriaGameSession.new()
	s.set_computer(L.STRONG)
	var t := XoriaComputerTurn.new(s)
	t.min_think_ms = 0
	t.budget_override_ms = 20
	t.use_thread = false
	t.profile_path = PROFILE
	t.new_game(7)
	s.start(0, {"swap_rule": true})
	s.play(R.move_of(4, 0))
	assert_eq(t.update(false), -1, "it waits for the view to settle")
	assert_false(s.board().swapped)
	assert_eq(t.update(true), -1, "a swap is not a move")
	assert_true(s.board().swapped)
	assert_false(s.is_computer_turn(), "your turn, as ring")
	assert_null(t.task, "nothing to think about")


func test_the_computer_answers_any_other_opening() -> void:
	var t := _turn(L.STRONG, 0, 20)
	t.session.start(0, {"swap_rule": true})
	t.session.play(R.move_of(0, 4))
	var mv := _run(t)
	assert_true(mv >= 0, "it answers instead of swapping")
	assert_false(t.session.board().swapped)


func test_the_computer_plays_with_every_toggle_on() -> void:
	var t := _turn(L.CASUAL, 0, 5)
	t.session.start(0, {"open_won_boards": true, "most_boards_wins": true, "swap_rule": true})
	var rng := RandomNumberGenerator.new()
	rng.seed = 151
	var s := t.session
	var guard := 0
	while not s.board().is_over() and guard < 200:
		guard += 1
		if s.is_computer_turn():
			var before := s.record.move_count()
			for f in 2000:
				t.update(true)
				if not s.is_computer_turn() or s.record.move_count() != before:
					break
			assert_false(s.is_computer_turn() and s.record.move_count() == before,
				"the computer moved or swapped")
		else:
			var legal := s.board().legal_moves()
			s.play(legal[rng.randi_range(0, legal.size() - 1)])
	assert_true(s.board().is_over(), "the game ends")


# --- In the game -------------------------------------------------------------------

var main: Node


func _start_main(level: int, first_seat: int, toggles: Dictionary = {}) -> void:
	main = MAIN.instantiate()
	main.ask_name = false # first-open name screen has its own tests
	main.ask_rules = false # How to play before a first game has its own tests
	main.settings_path = SETTINGS
	add_child_autofree(main)
	for key in toggles:
		main.settings.set_value(key, toggles[key])
	main.rig.flights_enabled = false
	main.computer.min_think_ms = 0
	main.computer.budget_override_ms = 20
	main.computer.use_thread = false
	main.computer.profile_path = PROFILE
	var ng: XoriaNewGameScreen = main.screens.new_game
	ng.set_vs_computer(true)
	ng.set_level(level)
	main.screens.show_screen(ng)
	ng.start_pressed.emit(first_seat)


func test_swap_sides_against_the_computer() -> void:
	_start_main(L.BEGINNER, 1, {"swap_rule": true})
	var hud: XoriaHud = main.screens.hud
	assert_true(main.session.board().swap_rule, "the toggle reaches computer games")
	_frames(50)
	assert_eq(main.session.record.move_count(), 1, "the computer opened")
	main.play_view.release_hold()
	main.refresh_hud()
	assert_true(hud.swap_button.visible, "you may swap after its first cross")
	hud.swap_button.pressed.emit()
	assert_eq(main.session.seat_marks, [R.CROSS, R.RING] as Array[int], "you took the cross")
	assert_false(hud.swap_button.visible, "once only")
	_frames(50)
	assert_eq(main.session.record.move_count(), 2, "the computer answered as ring")


func _frames(n: int) -> void:
	for i in n:
		main.play_view.release_hold()
		main._process(0.016)


func test_new_game_offers_the_computer() -> void:
	var ng := XoriaNewGameScreen.new()
	add_child_autofree(ng)
	assert_false(ng.who_segments[0].disabled)
	assert_false(ng.level_cards[0].visible and ng._level_row.visible, "levels hide for two players")
	ng.set_vs_computer(true)
	assert_true(ng._level_row.visible)
	assert_eq(ng.level, L.STRONG, "Strong is chosen at first, as on the mockup")
	assert_false(ng.level_cards[4].disabled, "Mirrow can be played")
	ng.level_cards[4].button_pressed = true
	assert_eq(ng.level, L.MIRROW)
	ng.level_cards[2].button_pressed = true
	assert_string_contains(ng._seat_buttons[0].text, "You")
	assert_string_contains(ng._seat_buttons[1].text,
		XoriaComputerLevels.character_name(ng.level), "the chosen character by name")
	ng.set_level(L.EXPERT)
	assert_string_contains(ng._seat_buttons[1].text, "Thunderhead", "and it follows the choice")
	ng.level_cards[0].button_pressed = true
	assert_eq(ng.level, L.BEGINNER)
	ng.set_vs_computer(false)
	assert_string_contains(ng._seat_buttons[0].text, "Player 1")


func test_a_game_against_the_computer() -> void:
	_start_main(L.CASUAL, 0)
	var hud: XoriaHud = main.screens.hud
	assert_true(main.session.is_vs_computer())
	assert_eq(main.session.computer_level, L.CASUAL)
	assert_eq(hud.turn_text(), "You")
	assert_eq(hud.chips[1].name_label.text, "Mist", "the character's name")
	assert_eq(hud.chips[1].name_label.get_theme_color("font_color"), XoriaPalette.COMPUTER,
		"in the computers' colour")
	assert_eq(hud.chips[0].name_label.get_theme_color("font_color"), XoriaPalette.CREAM)
	main.computer.min_think_ms = 60000 # hold its move while we look
	main.session.play(R.move_of(4, 4))
	main.play_view.release_hold()
	main._process(0.016)
	assert_true(main.play_view.picks_blocked, "you can't pick a field on its turn")
	assert_eq(hud.chips[1].status_label.text, "Thinking")
	assert_true(hud.chips[1].thinking)
	main.play_view.place(R.move_of(4, 0))
	assert_eq(main.session.record.move_count(), 1, "your taps wait")
	main.computer.min_think_ms = 0
	_frames(200)
	assert_eq(main.session.record.move_count(), 2, "the computer answered")
	assert_false(main.play_view.picks_blocked)
	assert_eq(hud.turn_text(), "You")
	assert_false(hud.chips[1].thinking)


func test_the_computer_waits_while_the_menu_is_open() -> void:
	_start_main(L.BEGINNER, 1)
	main.open_menu()
	_frames(20)
	assert_eq(main.session.record.move_count(), 0)
	main.close_menu()
	_frames(20)
	assert_eq(main.session.record.move_count(), 1)


func test_undo_in_the_game_stops_the_computer() -> void:
	_start_main(L.EXPERT, 0)
	main.computer.budget_override_ms = 5000
	main.computer.min_think_ms = 60000
	main.session.play(R.move_of(4, 4))
	main.play_view.release_hold()
	main._process(0.016)
	assert_true(main.computer.is_thinking())
	main.screens.hud.undo_pressed.emit()
	assert_false(main.computer.is_thinking())
	assert_eq(main.session.record.move_count(), 0)
	assert_false(main.play_view.picks_blocked or main.session.is_computer_turn())


func test_a_whole_game_to_game_over() -> void:
	_start_main(L.BEGINNER, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 100:
		if main.session.board().is_over():
			break
		if main.session.is_computer_turn():
			_frames(5)
		else:
			var legal: PackedInt32Array = main.session.board().legal_moves()
			main.session.play(legal[rng.randi() % legal.size()])
	assert_true(main.session.board().is_over())
	assert_true(main.screens.hud.turn_text() in ["You win", "Wisp wins", "Draw"])


func test_leaving_drops_the_search() -> void:
	_start_main(L.EXPERT, 1)
	main.computer.budget_override_ms = 5000
	main._process(0.016)
	assert_true(main.computer.is_thinking())
	main.show_title()
	assert_false(main.computer.is_thinking())


# --- Mirrow ------------------------------------------------------------------------

func _play_out(t: XoriaComputerTurn, rng_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in 200:
		if t.session.board().is_over():
			return
		if t.session.is_computer_turn():
			_run(t)
		else:
			var legal := t.session.board().legal_moves()
			t.session.play(legal[rng.randi() % legal.size()])


func test_mirrow_learns_from_finished_games_and_keeps_it() -> void:
	var t := _turn(L.BEGINNER, 0, 0)
	_play_out(t, 1)
	assert_true(t.session.board().is_over())
	assert_eq(t.profile.games_learned, 1, "a game against any level teaches Mirrow")
	assert_true(FileAccess.file_exists(PROFILE), "saved on the device")
	assert_false(t.learn(), "each game counts once")
	assert_eq(XoriaMirrowProfile.load_from(PROFILE).games_learned, 1)


func test_an_unfinished_game_teaches_nothing() -> void:
	var t := _turn(L.BEGINNER, 0, 0)
	t.session.play(R.move_of(4, 4))
	_run(t)
	assert_false(t.learn())
	assert_false(FileAccess.file_exists(PROFILE))


func test_two_people_teach_mirrow_nothing() -> void:
	var s := XoriaGameSession.new()
	s.set_local()
	var t := XoriaComputerTurn.new(s)
	t.profile_path = PROFILE
	s.start(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	while not s.board().is_over():
		var legal := s.board().legal_moves()
		s.play(legal[rng.randi() % legal.size()])
	assert_false(FileAccess.file_exists(PROFILE))


func test_mirrow_plays_with_its_profile() -> void:
	var t := _turn(L.MIRROW, 1, -1)
	assert_true(t.player is XoriaMirrow)
	assert_eq(t.budget_ms(), XoriaComputerLevels.budget_ms(L.MIRROW, t.on_phone, t.profile),
		"its thinking time follows what it has learned")
	t.budget_override_ms = 20
	assert_true(_run(t) >= 0)


# --- Player pictures ---------------------------------------------------------------

func _with_pictures() -> void:
	DirAccess.make_dir_recursive_absolute("user://test_portraits")
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	img.save_png("user://test_portraits/strong.png")
	XoriaPortraits.folder = "user://test_portraits/"
	XoriaPortraits.clear_cache()


func _no_pictures() -> void:
	DirAccess.remove_absolute("user://test_portraits/strong.png")
	XoriaPortraits.folder = "res://assets/art/players/"
	XoriaPortraits.clear_cache()


func test_no_picture_yet_shows_nothing() -> void:
	XoriaPortraits.folder = "user://nowhere/"
	XoriaPortraits.clear_cache()
	assert_null(XoriaPortraits.for_level(L.STRONG))
	_no_pictures()


func test_the_computers_picture_shows_on_its_chip_and_card() -> void:
	_with_pictures()
	assert_not_null(XoriaPortraits.for_level(L.STRONG))
	assert_null(XoriaPortraits.for_level(L.CASUAL), "only levels with a picture")
	var ng := XoriaNewGameScreen.new()
	add_child_autofree(ng)
	assert_eq(ng.level_cards[2].get_child(0).get_child(0).get_class(), "TextureRect")
	_start_main(L.STRONG, 0)
	var hud: XoriaHud = main.screens.hud
	assert_true(hud.chips[1].portrait.visible, "the computer shows its picture")
	assert_false(hud.chips[0].portrait.visible, "you don't")
	_no_pictures()


func test_new_game_a_friend_offline_or_online() -> void:
	var ng := XoriaNewGameScreen.new()
	add_child_autofree(ng)
	ng.set_vs_computer(false)
	assert_true(ng._how_row.visible, "Offline and Online show for a friend")
	assert_true(ng.how_cards[0].button_pressed, "Offline at first")
	assert_eq(ng.start_button.text, "Start")
	assert_eq(ng.how_cards[1].accessibility_name, "Online, Each on your own device")
	ng.how_cards[1].button_pressed = true
	assert_true(ng.is_online())
	assert_eq(ng.start_button.text, "Find a friend")
	assert_true(ng._seats.visible, "who starts shows online too")
	assert_eq(ng._seat_buttons[1].accessibility_name, "Your friend")
	var hits := []
	ng.online_pressed.connect(func() -> void: hits.append("online"))
	ng.start_pressed.connect(func(_s: int) -> void: hits.append("start"))
	ng.start_button.pressed.emit()
	assert_eq(hits, ["online"], "Find a friend opens Play online")
	ng.set_vs_computer(true)
	assert_false(ng._how_row.visible, "no Offline or Online against the computer")
	assert_eq(ng.start_button.text, "Start")
	assert_true(ng._seats.visible)
