extends GutTest
## A friend nearby in the game (issue #159): New game opens the friend list,
## Play next to a name asks the friend, their answer starts the board, moves
## go both ways, a friend asking shows a banner over any screen, and a friend
## walking away mid-game leaves it saved with a way out.

const R = preload("res://core/rules.gd")
const MAIN := preload("res://game/main.tscn")
const SETTINGS := "user://test_nearby_play.cfg"
const GAMES := ["user://test_nearby_play_a.json", "user://test_nearby_play_b.json"]
const ALEX := "aaaa0001aaaa0001"
const SAM := "ffff0002ffff0002"

var main: Node
var air: XoriaFakeTransport.Air
var sam_link: XoriaFakeTransport
var sam: XoriaNearbyLobby


func _clean() -> void:
	for p in GAMES + [SETTINGS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func before_each() -> void:
	_clean()
	var s := XoriaSettings.load_from(SETTINGS)
	s.player_id = ALEX
	s.set_value("player_name", "Alex")
	air = XoriaFakeTransport.Air.new()
	main = MAIN.instantiate()
	main.settings_path = SETTINGS
	main.nearby_games_path = GAMES[0]
	main.transport = XoriaFakeTransport.new(air)
	add_child_autofree(main)
	sam_link = XoriaFakeTransport.new(air)
	sam = XoriaNearbyLobby.new(sam_link, XoriaNearbyGames.load_from(GAMES[1]), SAM, "Sam")
	sam.open()
	pump()


func after_each() -> void:
	_clean()


func pump() -> void:
	for i in 4:
		main.lobby.poll()
		sam.poll()


func open_friend_list() -> void:
	var ng: XoriaNewGameScreen = main.screens.new_game
	main.screens.show_screen(ng)
	ng.who_segments[1].pressed.emit()
	ng.how_cards[1].pressed.emit()
	ng.how_cards[1].button_pressed = true
	ng.start_button.pressed.emit()


func friend_row(scr: XoriaNearbyScreen, index: int) -> HBoxContainer:
	return scr.friend_rows.get_child(index).get_meta("row")


## Alex taps Play next to Sam, and Sam says yes.
func start_with_sam() -> void:
	open_friend_list()
	(friend_row(main.screens.nearby, 0).get_meta("play") as Button).pressed.emit()
	pump()
	assert_eq(sam.pending.size(), 1, "Sam is asked")
	assert_true(sam.accept(sam.pending.keys()[0]))
	pump()


func any_legal(b: XoriaBoard) -> int:
	return b.legal_moves()[0]


func test_new_game_opens_the_friend_list() -> void:
	open_friend_list()
	assert_eq(main.screens.current, main.screens.nearby)
	var scr: XoriaNearbyScreen = main.screens.nearby
	assert_eq(scr.friend_rows.get_child_count(), 1)
	assert_eq((friend_row(scr, 0).get_meta("name") as Label).text, "Sam")
	assert_false(main.screens.new_game.vs_computer, "the choice on New game stays as it was")
	scr.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.new_game)


func test_nobody_close_by_says_so() -> void:
	sam_link.reachable = false
	sam.close()
	for i in 4:
		main.lobby.poll()
	open_friend_list()
	var scr: XoriaNearbyScreen = main.screens.nearby
	assert_eq(scr.friend_rows.get_child_count(), 0)
	assert_true(scr.note_label.visible)
	assert_string_starts_with(scr.note_label.text, "Friends close by show up here")


func test_play_asks_the_friend_and_their_yes_starts_the_board() -> void:
	open_friend_list()
	var play: Button = friend_row(main.screens.nearby, 0).get_meta("play")
	play.pressed.emit()
	pump()
	assert_true((friend_row(main.screens.nearby, 0).get_meta("play") as Button).disabled,
		"waiting on the answer")
	assert_true(sam.accept(sam.pending.keys()[0]))
	pump()
	assert_true(main.in_game)
	assert_null(main.screens.current, "the board shows")
	assert_true(main.session.is_nearby())
	assert_eq(XoriaHud.seat_name(main.session, 1), "Sam")
	assert_eq(XoriaHud.seat_name(main.session, 0), "You")
	assert_eq(main.session.seat_marks[0], main.nearby_match.my_mark)
	assert_false(main.session.can_undo(), "no undo with a friend")
	assert_false(main.session.can_swap())


func test_their_later_shows_a_short_line() -> void:
	open_friend_list()
	(friend_row(main.screens.nearby, 0).get_meta("play") as Button).pressed.emit()
	pump()
	sam.later(sam.pending.keys()[0])
	pump()
	assert_false(main.in_game)
	assert_eq(main.screens.nearby.note_label.text, "Sam can't play right now.")
	assert_false((friend_row(main.screens.nearby, 0).get_meta("play") as Button).disabled)


func test_moves_go_both_ways() -> void:
	start_with_sam()
	for i in 6:
		var mine: bool = main.nearby_match.is_my_turn()
		main._process(0.0)
		assert_eq(main.play_view.picks_blocked, not mine, "picks wait on the friend's turn")
		if mine:
			assert_true(main.session.play(any_legal(main.session.board())))
		else:
			assert_true(sam.current.play(any_legal(sam.current.board())))
		pump()
		assert_eq(sam.current.record.move_count(), i + 1)
		assert_eq(main.session.record.move_count(), i + 1)
		assert_eq(main.nearby_match.record.move_count(), i + 1)


func test_hidden_until_a_friend_nearby_opens() -> void:
	assert_false(sam.is_near(ALEX), "not visible on the title")
	open_friend_list()
	pump()
	assert_true(sam.is_near(ALEX))
	main.screens.nearby.back_pressed.emit()
	pump()
	assert_false(sam.is_near(ALEX), "hidden again after Back")


func test_a_friend_asking_shows_a_banner_and_play_starts() -> void:
	open_friend_list()
	pump()
	assert_true(sam.play_with(ALEX))
	pump()
	var banner: XoriaInviteBanner = main.screens.invite
	assert_true(banner.visible)
	assert_eq(banner.name_label.text, "Sam")
	assert_eq(banner.line_label.text, "Wants to play")
	banner.play_button.pressed.emit()
	pump()
	assert_false(banner.visible)
	assert_true(main.in_game)
	assert_eq(main.session.friend_name, "Sam")
	assert_not_null(sam.current, "Sam's board is on too")


func test_later_on_the_banner_tells_the_friend() -> void:
	var said_later := []
	sam.declined.connect(func(n: String) -> void: said_later.append(n))
	open_friend_list()
	pump()
	assert_true(sam.play_with(ALEX))
	pump()
	main.screens.invite.later_button.pressed.emit()
	pump()
	assert_false(main.screens.invite.visible)
	assert_eq(said_later.size(), 1)
	assert_false(main.in_game)


func test_a_friend_walking_away_saves_the_game_with_a_way_out() -> void:
	start_with_sam()
	var game_id: String = main.nearby_match.game_id
	if main.nearby_match.is_my_turn():
		main.session.play(any_legal(main.session.board()))
	else:
		sam.current.play(any_legal(sam.current.board()))
	pump()
	sam_link.reachable = false
	for i in 4:
		main.lobby.poll()
	assert_true(main.screens.reconnecting.visible, "a quiet line first")
	assert_null(main.screens.current)
	main._process(main.RECONNECT_SECONDS + 0.1)
	assert_false(main.screens.reconnecting.visible)
	assert_eq(main.screens.current, main.screens.friend_away)
	main._process(0.0)
	assert_true(main.play_view.picks_blocked, "nothing to play while they're away")
	main.screens.friend_away.wait_pressed.emit()
	assert_null(main.screens.current, "waiting on the board")
	main.screens.show_screen(main.screens.friend_away)
	main.screens.friend_away.play_else_pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_false(main.in_game)
	assert_false(main.session.is_nearby())
	assert_true(main.lobby.games.has(game_id), "the game is saved")
	assert_eq(main.lobby.games.record(game_id).move_count(), 1)


func test_saved_games_show_with_continue_when_the_friend_is_close() -> void:
	start_with_sam()
	var game_id: String = main.nearby_match.game_id
	main.show_title()
	sam.leave_current()
	open_friend_list()
	var scr: XoriaNearbyScreen = main.screens.nearby
	assert_true(scr.games_card.visible)
	assert_eq(scr.games_rows.get_child_count(), 1)
	var row: HBoxContainer = scr.games_rows.get_child(0).get_meta("row")
	assert_eq(row.get_meta("game"), game_id)
	(row.get_meta("continue") as Button).pressed.emit()
	pump()
	assert_true(sam.pending.has(game_id), "Sam is asked to pick it up")
	assert_true(sam.accept(game_id))
	pump()
	assert_true(main.in_game)
	assert_eq(main.nearby_match.game_id, game_id)


func test_a_game_with_a_friend_who_is_away_says_when_and_can_be_removed() -> void:
	start_with_sam()
	var game_id: String = main.nearby_match.game_id
	main.show_title()
	sam.leave_current()
	sam_link.reachable = false
	sam.close()
	for i in 4:
		main.lobby.poll()
	open_friend_list()
	var scr: XoriaNearbyScreen = main.screens.nearby
	var row: HBoxContainer = scr.games_rows.get_child(0).get_meta("row")
	assert_eq(row.get_meta("game"), game_id)
	assert_false(row.has_meta("continue"), "nothing to continue while they're away")
	assert_true(row.has_meta("remove"), "but the game can go")
	var texts: Array[String] = []
	_texts(row, texts)
	assert_has(texts, "Away · played today", "when it was last played tells games apart")
	(row.get_meta("remove") as Button).pressed.emit()
	assert_false(main.lobby.games.has(game_id), "removed")
	assert_false(scr.games_card.visible, "and gone from Your games")


func test_the_away_line_says_when_the_game_was_played() -> void:
	assert_eq(XoriaNearbyScreen.away_line(60.0), "Away · played today")
	assert_eq(XoriaNearbyScreen.away_line(86400.0 * 1.5), "Away · played yesterday")
	assert_eq(XoriaNearbyScreen.away_line(86400.0 * 5), "Away · played 5 days ago")
	assert_eq(XoriaNearbyScreen.away_line(86400.0 * 21), "Away · played 3 weeks ago")
	assert_eq(XoriaNearbyScreen.away_line(86400.0 * 90), "Away · played 3 months ago")
	assert_eq(XoriaNearbyScreen.away_line(-5.0), "Away", "a clock that went back says no more")


func _texts(c: Node, out: Array[String]) -> void:
	if c is Label and not (c as Label).text.is_empty():
		out.append((c as Label).text)
	for ch in c.get_children():
		_texts(ch, out)


func test_menu_has_no_restart_with_a_friend() -> void:
	start_with_sam()
	main.open_menu()
	assert_false(main.screens.menu.restart_button.visible)
	assert_string_contains(main.screens.menu.subtitle.text, "Sam")
	main.screens.menu.leave_pressed.emit()
	assert_eq(main.screens.current, main.screens.title)
	assert_eq(main.lobby.games.size(), 1, "leaving keeps the game saved")


func test_friend_giving_up_shows_game_over() -> void:
	start_with_sam()
	sam.resign_current()
	pump()
	assert_eq(main.screens.current, main.screens.game_over)
	assert_string_contains(main.screens.game_over.result_label.text, "You")


func test_session_resume_picks_up_a_record() -> void:
	var rec := XoriaRecord.new_game()
	rec.play(R.move_of(4, 4))
	var s := XoriaGameSession.new()
	s.set_nearby("Sam")
	s.resume(rec, R.RING)
	assert_eq(s.record.move_count(), 1)
	assert_eq(s.seat_marks, [R.RING, R.CROSS] as Array[int])
	assert_false(s.is_friend_turn(), "ring to move, and that's you")
	rec.play(R.move_of(4, 0))
	assert_eq(s.record.move_count(), 1, "the session keeps its own copy")


func test_have_a_code_shows_this_devices_code_without_internet() -> void:
	open_friend_list()
	main.screens.nearby.have_code_pressed.emit()
	var scr: XoriaCantFindScreen = main.screens.cant_find
	assert_eq(main.screens.current, scr)
	assert_eq(scr.code_label.text, "–", "the test link has no code")
	assert_true(scr.play_button.disabled, "Join waits for a whole code")
	scr.their_code.text = "k7rm"
	scr.their_code.text_changed.emit("k7rm")
	assert_false(scr.play_button.disabled, "four characters reach a device")
	scr.play_button.pressed.emit()
	assert_string_contains(scr.note_label.text, "didn't work")
	scr.their_code.text = "k7rm2"
	scr.their_code.text_changed.emit("k7rm2")
	assert_true(scr.play_button.disabled, "five is neither kind")
	scr.back_pressed.emit()
	assert_eq(main.screens.current, main.screens.nearby)


func test_a_short_drop_picks_up_by_itself() -> void:
	start_with_sam()
	var game_id: String = main.nearby_match.game_id
	sam_link.reachable = false
	for i in 4:
		main.lobby.poll()
	assert_true(main.screens.reconnecting.visible)
	sam_link.reachable = true
	pump()
	pump()
	assert_false(main.screens.reconnecting.visible, "back before the wait ran out")
	assert_null(main.screens.current, "still on the board")
	assert_true(main.in_game)
	assert_eq(main.nearby_match.game_id, game_id)
	main._process(main.RECONNECT_SECONDS + 0.1)
	assert_null(main.screens.current, "no away screen afterwards")


func test_a_friend_on_another_version_is_asked_to_update() -> void:
	sam.close()
	sam_link.advertise(SAM, {"name": "Sam", "protocol": XoriaNetMessages.PROTOCOL + 1})
	pump()
	open_friend_list()
	var row := friend_row(main.screens.nearby, 0)
	assert_false(row.has_meta("play"), "no Play until the versions match")
	assert_false(main.lobby.play_with(SAM))
	var texts := []
	for l in row.find_children("*", "Label", true, false):
		texts.append((l as Label).text)
	assert_has(texts, "Update Xoria to play together")


func test_cant_find_them_shows_a_qr_code_when_there_is_a_link() -> void:
	var scr: XoriaCantFindScreen = main.screens.cant_find
	scr.show_code("K7RM", "http://192.168.1.23:47865/#K7RM")
	assert_true(scr.qr.visible)
	assert_string_contains(scr.code_note.text, "scan")
	assert_eq(scr.code_label.text, "K 7 R M")
	scr.show_code("K7RM", "")
	assert_false(scr.qr.visible, "no web build to serve: the code alone")
